# MATLAB: calibración existente y control por EMG

Esta carpeta contiene el flujo MATLAB de MyoFranka: lectura de canales del
Noraxon MR3, clasificación de actividad muscular y publicación opcional de
estados/órdenes ROS 2. También incluye programas de prueba con botones que no
requieren electrodos.

> **Importante:** en esta carpeta no hay un programa que realice una
> calibración nueva. `MyoFranka_1_Estados.m` carga
> `calibracion_MyoFranka.mat` y detiene la ejecución si falta, si su estructura
> no es válida o si sus parámetros no coinciden con la adquisición.

## Archivos

| Archivo | Uso |
|---|---|
| `MyoFranka_1_Estados.m` | Lee el endpoint HTTP `/samples` del MR3, procesa los canales calibrados, clasifica estados y opcionalmente llama una función callback. Por sí solo no publica en ROS 2. |
| `MyoFranka_2_Prueba_ROS.m` | Interfaz manual para probar ROS 2 en topics aislados `/emg/state_test` y `/myofranka_test/...`. No controla el robot ni se conecta a Noraxon. |
| `MyoFranka_2_Prueba_ROS_SIM.m` | Interfaz manual para la simulación integrada. Publica `/emg/state` y `/myofranka/orden` en `ROS_DOMAIN_ID=10`. |
| `MyoFranka_3_Completo.m` | Une la lectura EMG de `MyoFranka_1_Estados.m` con publicadores ROS 2. Empieza en modo de prueba aislado (`soloPruebas=true`). |
| `myofranka_receptor_fr3.py` | Lanzador de compatibilidad que delega en el ejecutable del paquete ROS 2; la puerta de ciclo mantenida está en `fr3_pick_and_place/scripts/`. |
| `prueba_MATLAB_ordenes.m` | Publicador interactivo aislado de `/myofranka_test/orden`; sirve para comprobar envío, no para iniciar el ciclo integrado. |
| `calibracion_MyoFranka.mat` | Archivo de calibración que carga el paso 1. No se modifica automáticamente. |

## Requisitos

- MATLAB con **ROS Toolbox** para los scripts que usan `ros2node`,
  `ros2publisher` y `ros2message`.
- Para adquisición real, Noraxon MR3 con HTTP Streaming y `/samples`
  accesible desde el equipo donde se ejecuta MATLAB.
- Canales, índice de cada músculo, formato de señal, frecuencia y ventana
  compatibles con el archivo `.mat`.
- Para integración ROS 2: workspace compilado y cargado, conectividad DDS y
  el mismo `ROS_DOMAIN_ID` en MATLAB y los nodos ROS 2.

Los valores de adquisición configurados en `MyoFranka_1_Estados.m` son MR3
`192.168.1.127:9220`, señal `RAW`, frecuencia `1500 Hz`, ventana `0.10 s`,
timeout HTTP de `0.6 s` y límite de ausencia de muestras de `0.8 s`. Deben
coincidir con el equipo y la calibración local; cámbialos solo después de
verificar ambos extremos.

La estructura `calibracion` debe incluir `modoSenal`, `Fs`, `ventanaSeg`,
`indiceFlexor`, `indiceExtensor`, `offsetF`, `offsetE`, `baseF`, `baseE`,
`umbralF`, `umbralE`, `umbralF_off` y `umbralE_off`. El script valida estos
campos y que los umbrales OFF sean inferiores a los ON.

## Estados y órdenes

| Valor EMG | Significado |
|---:|---|
| `-1` | Señal ausente, inválida o fallo bloqueante. |
| `0` | Reposo. |
| `1` | Biceps (flexor en la calibración). |
| `2` | Triceps (extensor en la calibración). |
| `3` | Cocontracción. |

El paso 1 usa filtros de envolvente y umbrales con histéresis; requiere reposo
estable antes de aceptar otro gesto. Los tiempos configurados son `0.30 s`
para una selección individual, `0.40 s` para cocontracción y `0.35 s` para
reposo. Una falta prolongada de datos bloquea la sesión hasta reiniciar el
paso 1.

El flujo MATLAB puede producir:

- `SELECCIONAR_IDA` para biceps sostenido.
- `SELECCIONAR_VUELTA` para triceps sostenido.
- `INICIAR_CICLO` para cocontracción sostenida.

La puerta integrada acepta ambas órdenes de selección y conserva el sentido
hasta la siguiente selección o reinicio. Antes de iniciar el ciclo, configura
el nodo MoveIt mediante `/pick_and_place/set_direction` (`std_srvs/srv/SetBool`:
`true` = IDA, `false` = VUELTA). `INICIAR_CICLO` ejecuta las mismas posturas
articulares en el sentido seleccionado.

## Probar sin Noraxon

### Prueba aislada de topics

Con el workspace ROS 2 cargado en el entorno de MATLAB, ejecuta:

```matlab
MyoFranka_2_Prueba_ROS
```

Los botones publican en `/emg/state_test` y `/myofranka_test/...`, no en los
topics consumidos por la puerta integrada. `prueba_MATLAB_ordenes.m` también
usa `/myofranka_test/orden`. Estas opciones son para inspeccionar la
comunicación sin activar el flujo integrado.

### Prueba de la integración con simulación

1. Compila el workspace y carga el entorno:

   ```bash
   source /opt/ros/jazzy/setup.bash
   source install/setup.bash
   ```
2. En la terminal de ROS, elige el dominio `10` e inicia la simulación:

   ```bash
   export ROS_DOMAIN_ID=10
   ros2 launch fr3_pick_and_place simulation.launch.py \
     use_rviz:=true run_sequence:=true
   ```
3. En una segunda terminal, usa el mismo dominio e inicia la puerta:

   ```bash
   source /opt/ros/jazzy/setup.bash
   source install/setup.bash
   export ROS_DOMAIN_ID=10
   ros2 run fr3_pick_and_place myofranka_receptor_fr3.py
   ```
4. En MATLAB, inicia el simulador de botones:

   ```matlab
   MyoFranka_2_Prueba_ROS_SIM
   ```

   El script configura el dominio ROS 2 `10` antes de crear su nodo.
5. Deja el estado en reposo y, desde una terminal con el mismo dominio, arma
   la puerta:

   ```bash
   ros2 service call /myofranka/armar std_srvs/srv/Trigger "{}"
   ```
6. El modo inicial es IDA. Deja reposar la señal, arma la puerta y pulsa
   **AMBOS (3)**. El ciclo deja el cubo en el extremo de destino y la puerta se
   desarma al terminar.
7. Para probar VUELTA, después del ciclo vuelve a reposo, pulsa
   **TRICEPS (2)** para seleccionar VUELTA y vuelve a reposo. Arma otra vez y
   pulsa **AMBOS (3)**. La simulación devuelve el cubo al extremo inicial.

La simulación no inicia automáticamente la puerta EMG. Una ejecución VUELTA
requiere que el objeto esté en el punto `place`; la prueba anterior lo deja allí
al terminar IDA. Esta prueba solo comprueba la ruta de órdenes y la secuencia
cinemática; no demuestra que la señal, el agarre o el movimiento sean seguros
para hardware real.

## Adquisición Noraxon y MATLAB completo

`MyoFranka_3_Completo` crea publicadores ROS 2 y llama al paso 1 mediante un
callback. Por seguridad, `soloPruebas` comienza en `true`, por lo que publica
en `/emg/state_test` y `/myofranka_test/orden`. En ese modo **no** se conecta a
la puerta integrada, que escucha `/emg/state` y `/myofranka/orden`.

El modo de prueba debe permanecer habilitado para desarrollo aislado. No
cambies `soloPruebas` a `false` ni conectes el flujo a los topics integrados
hasta verificar dominio, suscriptores, calibración, configuración de
movimiento, escena y procedimiento de parada con el responsable del puesto.
Publicar una intención EMG no sustituye una parada de emergencia.

Al comenzar, `MyoFranka_1_Estados`:

1. Carga y valida el archivo `calibracion_MyoFranka.mat` de esta misma carpeta.
2. Comprueba que el MR3 entrega ambos canales y que la configuración de señal
   coincide con la calibración.
3. Filtra la señal y publica al callback los estados y las órdenes reconocidas.
4. Emite estado `-1` si se detecta ausencia prolongada de datos.

No se garantiza la frescura de muestras HTTP mediante marcas de tiempo MR3:
el código descarta lotes RAW idénticos repetidos como protección conservadora,
pero esto no reemplaza una verificación del transporte y del equipo.

## Interfaces ROS 2 del flujo integrado

El nodo de puerta `myofranka_receptor_fr3.py`, que pertenece al paquete
`fr3_pick_and_place`, usa:

| Tipo | Nombre | Contenido/función |
|---|---|---|
| Topic | `/emg/state` (`std_msgs/Int32`) | Estado EMG reciente. |
| Topic | `/myofranka/orden` (`std_msgs/String`) | Selección `SELECCIONAR_IDA`/`SELECCIONAR_VUELTA` o `INICIAR_CICLO`. |
| Topic | `/myofranka/estado_control` (`std_msgs/String`) | Estado legible de la puerta. |
| Servicio | `/myofranka/armar` (`std_srvs/Trigger`) | Arma para un ciclo tras validar reposo, señal y banderas. |
| Servicio | `/myofranka/desarmar` (`std_srvs/Trigger`) | Impide nuevas órdenes; no detiene un ciclo ya iniciado. |

La puerta se inicia desarmada y con sentido IDA. `SELECCIONAR_IDA` y
`SELECCIONAR_VUELTA` actualizan el sentido sin iniciar movimiento. Al recibir
`INICIAR_CICLO`, la puerta envía el sentido seleccionado al servicio
`/pick_and_place/set_direction` y solo después llama a
`/pick_and_place/start_cycle`. Además de reposo reciente, requiere
`permitir_movimiento`, `mapa_verificado` y `habilitar_pinza`; estos parámetros
son falsos por defecto en el lanzamiento de hardware. Un timeout de EMG bloquea
nuevas órdenes. Una pérdida de señal después de comenzar el movimiento no
cancela el ciclo.

IDA usa `approach_pick`/`pick` como origen y `approach_place`/`place` como
destino; VUELTA invierte esos pares. La dirección no puede cambiarse durante
un ciclo. Para ejecutar VUELTA, el objeto debe estar en el punto `place`; en
simulación, ejecuta primero un ciclo IDA.

## Solución de problemas

- **Falta calibración o campos:** comprueba que el `.mat` contiene la variable
  `calibracion` con los campos requeridos; no se genera en estos scripts.
- **Sin canales MR3:** verifica HTTP Streaming, IP/puerto, índices y que llegan
  muestras de ambos músculos.
- **Aviso de configuración incompatible:** compara `RAW`/`ENV`, `Fs`, ventana e
  índices con la adquisición usada para obtener el `.mat`.
- **MATLAB no ve ROS 2:** revisa ROS Toolbox, el entorno ROS cargado en MATLAB,
  el dominio DDS y la conectividad de red.
- **La puerta no recibe el estado:** confirma que el publicador usa
  `/emg/state` (no `/emg/state_test`) y el mismo `ROS_DOMAIN_ID`.
- **Orden rechazada:** revisa `/myofranka/estado_control`, la señal EMG, el
  estado armado y que el valor publicado sea exactamente `INICIAR_CICLO`.
