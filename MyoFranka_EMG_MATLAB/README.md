# MyoFranka EMG - MATLAB

Esta carpeta contiene la última versión MATLAB desarrollada para adquirir EMG
mediante Noraxon MR3, reconocer gestos musculares y publicar estados y órdenes
por ROS 2.

Los programas mantienen el flujo de tres partes:

1. leer y clasificar EMG;
2. probar el flujo con una interfaz de botones;
3. conectar MR3 con ROS 2.

Ninguno de estos scripts genera una orden articular directa ni mueve el robot.
La publicación ROS 2 activa únicamente las intenciones observadas por el nodo
de recepción del workspace.

## Contenido

| Archivo | Función |
|---|---|
| `Calibrar_MyoFranka_MR3.m` | Interfaz MATLAB de calibración por HTTP. Recoge reposo y contracciones de flexor/extensor y guarda una estructura `calibracion`. |
| `calibracion_MyoFranka.mat` | Archivo de calibración incluido y usado por los pasos 1 y 3. |
| `MyoFranka_1_Estados.m` | Adquiere `/samples` del MR3, calcula envolventes, reconoce estados y devuelve órdenes al callback opcional. |
| `MyoFranka_2_Prueba_ROS_SIM.m` | Interfaz con botones para probar el flujo completo sin Noraxon. Publica en el dominio ROS 2 10. |
| `MyoFranka_3_Completo.m` | Conecta el paso 1 con los publicadores ROS 2 `/emg/state` y `/myofranka/orden`. |

## Requisitos

- MATLAB con acceso a Web y a los resultados JSON de Noraxon MR3.
- MATLAB con **ROS Toolbox** para `MyoFranka_2_Prueba_ROS_SIM` y
  `MyoFranka_3_Completo`.
- Noraxon MR3 con HTTP Streaming activo y `/samples` disponible por red.
- ROS 2 Jazzy, el workspace MyoFranka compilado y la puerta
  `fr3_pick_and_place` iniciada para integración real o simulada.
- Conectividad DDS y el mismo `ROS_DOMAIN_ID` en MATLAB y Ubuntu.

La configuración predeterminada es:

- MR3: `192.168.1.127:9220`.
- Endpoint: `http://192.168.1.127:9220/samples`.
- Señal: `RAW`.
- Frecuencia: `1500 Hz`.
- Ventana móvil causal: `0.10 s`.
- Timeout HTTP: `0.6 s`.
- Timeout de datos: `0.8 s`.
- Dominio ROS 2: `10`.

La IP HTTP incluida está comentada con una alternativa
(`172.27.202.202`), pero está desactivada. Confirma y cambia la IP activa
según el puesto antes de ejecutar adquisición real.

## Calibración

El programa de calibración recoge cinco segundos de reposo y tres repeticiones
de contracción para cada músculo. Identifica el flexor y el extensor por índice
y calcula:

- offsets y niveles base;
- actividad de referencia;
- umbrales ON individual;
- umbrales OFF con histéresis;
- señales cruzadas entre canales.

El script guarda `calibracion_MyoFranka.mat` en la carpeta actual.

### Nombre normalizado

La discrepancia entre `calibracion_MYOFranka.mat` y
`calibracion_MyoFranka.mat` ya fue corregida. El archivo existente usa ahora
exactamente el nombre que esperan el paso 1 y el paso 3:
`calibracion_MyoFranka.mat`.

El programa de calibración se renombró a `Calibrar_MyoFranka_MR3.m`, igual que
la función que declara. Guarda el `.mat` junto al archivo `.m`, sin depender de
la carpeta actual de MATLAB.

La última versión sobrescribe en memoria los umbrales individuales de biceps y
triceps al ejecutar `MyoFranka_1_Estados.m`:

- biceps/flexor ON: `55`.
- triceps/extensor ON: `65`.

Este ajuste no sobrescribe el archivo `.mat`. Los umbrales OFF guardados no se
sustituyen y pueden requerir revisión si aparecen activaciones falsas.

La función conserva los umbrales personalizados ON `55` y `65` para esta versión,
en lugar de los valores calculados por la última calibración incluida. Los
valores OFF originales continúan procediendo del archivo `.mat`. Esta versión
no modifica ni guarda automáticamente el archivo de calibración al ejecutar el
paso 1.

## Estados EMG reconocidos

| Valor | Estado |
|---:|---|
| `-1` | Señal ausente, inválida o con fallo. |
| `0` | Reposo. |
| `1` | Biceps/flexor sostenido. |
| `2` | Triceps/extensor sostenido. |
| `3` | Cocontracción sostenida. |

El protocolo exige reposo estable antes de cada gesto confirmado:

- reposo: `0.35 s`;
- biceps o triceps: `0.30 s`;
- cocontracción: `0.40 s`.

No se acepta un gesto hasta completar la primera ventana móvil de la señal.
Si faltan muestras válidas durante `0.8 s`, el estado pasa a `-1` y queda
bloqueado hasta reiniciar el programa.

## Órdenes publicadas

La máquina de estados conserva una selección independiente:

| Gesto | Orden ROS 2 | Selección interna |
|---|---|---|
| Biceps sostenido | `SELECCIONAR_IDA` | IDA |
| Triceps sostenido | `SELECCIONAR_VUELTA` | VUELTA |
| Cocontracción sostenida | `INICIAR_CICLO` | Conserva la selección anterior |

El modo inicial es `SIN SELECCION`, aunque la puerta del workspace comienza
por defecto en IDA. Para comportamiento determinista, selecciona IDA o VUELTA
antes de cocontracción.

Las cadenas son intenciones; no contienen posiciones, velocidades ni comandos
de articulaciones. El receptor ROS 2 debe validar la selección y aplicar las
banderas de seguridad antes de solicitar movimiento.

## Uso sin Noraxon

Desde MATLAB, cambia a esta carpeta y ejecuta:

```matlab
MyoFranka_2_Prueba_ROS_SIM
```

El script configura `ROS_DOMAIN_ID=10` y abre botones para reposo, biceps,
triceps, ambos músculos y fallo. Publica:

- `/emg/state`, tipo `std_msgs/Int32`;
- `/myofranka/orden`, tipo `std_msgs/String`.

La pulsación genera una sola orden confirmada por gesto. Al cerrar la ventana,
publica el estado `-1` como aviso de fallo.

Para probar con ROS 2 en Ubuntu:

1. Compila y carga el workspace.

   ```bash
   source /opt/ros/jazzy/setup.bash
   source install/setup.bash
   ```

2. Inicia la simulación y la puerta en el dominio 10.

   ```bash
   export ROS_DOMAIN_ID=10
   ros2 launch fr3_pick_and_place simulation.launch.py \
     use_rviz:=true run_sequence:=true
   ```

   En una segunda terminal:

   ```bash
   export ROS_DOMAIN_ID=10
   ros2 run fr3_pick_and_place myofranka_receptor_fr3.py
   ```

3. Ejecuta `MyoFranka_2_Prueba_ROS_SIM` en MATLAB.
4. Mantén reposo y arma la puerta:

   ```bash
   ros2 service call /myofranka/armar std_srvs/srv/Trigger "{}"
   ```

5. Después de reposo estable, pulsa biceps/triceps para seleccionar el sentido
   y ambos para solicitar el ciclo.

En el modo de simulación, la ruta IDA deja el objeto en el punto de colocación.
Para probar VUELTA, selecciona triceps, vuelve a reposo estable y arma de nuevo
antes de cocontracción.

## Uso con Noraxon real

Ejecuta primero la calibración si todavía no tienes un `.mat` validado:

```matlab
Calibrar_MyoFranka_MR3
```

Nota: el nombre de la función es `Calibrar_MyoFranka_MR3` y coincide exactamente
con el nombre de su archivo. La función guarda el `.mat` junto a la implementación.

Para observar estados y órdenes sin publicar ROS 2:

```matlab
MyoFranka_1_Estados
```

Este programa necesita los dos canales calibrados y el endpoint HTTP activo.
No hace una calibración nueva y no escribe el archivo `.mat`.

Para publicar simultáneamente estado y órdenes:

```matlab
MyoFranka_3_Completo
```

El paso 3 fija `ROS_DOMAIN_ID=10`, crea los publicadores y llama al paso 1.
Publica el estado como máximo nominalmente a 50 Hz y cada orden confirmada una
sola vez.

El paso 3 está configurado para publicar directamente en los topics integrados
`/emg/state` y `/myofranka/orden`. Antes de usarlo con hardware:

- confirma los índices flexor/extensor;
- confirma RAW/ENV, frecuencia y ventana;
- verifica que el `.mat` corresponde a los electrodos actuales;
- prueba primero con la simulación;
- arma la puerta desde el puesto;
- valida la escena y las banderas de movimiento;
- conserva acceso a la parada de emergencia.

## Interfaces ROS 2

| Tipo | Nombre | Contenido |
|---|---|---|
| Topic | `/emg/state` | Estado `Int32`: `-1`, `0`, `1`, `2`, `3`. |
| Topic | `/myofranka/orden` | `String`: selección IDA, selección VUELTA o inicio de ciclo. |
| Servicio | `/myofranka/armar` | Arma la puerta para un ciclo. |
| Servicio | `/myofranka/desarmar` | Desarma nuevas órdenes. |
| Servicio | `/pick_and_place/set_direction` | Configura IDA o VUELTA en el nodo MoveIt. |
| Servicio | `/pick_and_place/start_cycle` | Solicita el ciclo después de seleccionar el sentido. |

## Solución de problemas

- **Falta `calibracion_MyoFranka.mat`:** verifica el nombre exacto y la carpeta
  actual. En Linux, `MYO` y `Myo` son nombres distintos.
- **No se encuentran canales:** confirma HTTP Streaming, índices, medida activa
  y que ambos canales pertenecen al mismo flujo de muestras.
- **El estado queda en `-1`:** comprueba red HTTP, respuesta JSON, valores
  finitos y ausencia de lotes RAW repetidos.
- **Gestos falsos o no reconocidos:** revisa canales, electrodos, OFF/ON,
  reposo estable y activación cruzada.
- **MATLAB no comunica con ROS 2:** verifica ROS Toolbox, `ROS_DOMAIN_ID=10`,
  conectividad DDS y que se cargó el entorno del workspace.
- **Orden rechazada:** consulta `/myofranka/estado_control`, confirma que la
  puerta esté armada y que el EMG esté publicado como cocontracción.
- **VUELTA no recoge el objeto:** ejecuta primero IDA o coloca físicamente el
  objeto en el punto de origen de VUELTA. La simulación no valida agarre real.

## Limitaciones

El código no garantiza frescura de las muestras HTTP; no existen marcas de
tiempo propias del MR3 en la ruta de adquisición. Los umbrales y tiempos
son provisionales hasta una validación local.

La simulación no reproduce fuerza, contacto, dinámica, deslizamiento ni
incertidumbre física. Esta carpeta no certifica seguridad para el FR3 real ni
sustituye las protecciones y la parada de emergencia del puesto.
