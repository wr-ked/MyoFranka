# Calibración y cocontracción MyoFranka

Este directorio contiene el flujo MATLAB utilizado para adquirir la señal EMG
del sistema Noraxon MR3, clasificarla y publicar estados y órdenes ROS 2.
Permite calibrar el bíceps y el tríceps, comprobar la clasificación sin mover el
robot y activar, posteriormente, la puerta de control MyoFranka.

El código MATLAB **no controla articulaciones ni motores**. Solo clasifica EMG
y publica mensajes ROS 2. El movimiento real lo decide una instancia independiente
del receptor y del sistema pick-and-place.

## Archivos

- `MyoFranka_1_Estados.m`: adquiere datos del MR3 por HTTP, carga la
  calibración, filtra y rectifica las señales y ejecuta la máquina de estados.
- `MyoFranka_3_Completo.m`: crea los publicadores ROS 2 y ejecuta el flujo completo
  desde la adquisición hasta los topics de estado y órdenes.
- `MyoFranka_2_Prueba_ROS.m`: genera estados, modos y órdenes de prueba para
  comprobar la integración ROS 2.
- `MyoFranka_2_Prueba_ROS_SIM.m`: variante orientada a probar selección y
  cocontracción junto a la simulación.
- `prueba_MATLAB_ordenes.m`: utilidad sencilla para publicar una orden
  `INICIAR_CICLO` manualmente.
- `calibracion_MyoFranka.mat`: parámetros cargados por el flujo de estados.
- `myofranka_receptor_fr3.py`: punto de entrada compatible que delega en
  `myofranka_receptor_fr3.py` del paquete `fr3_pick_and_place`.

## Estados EMG

La clasificación usa estos valores:

| Valor | Estado |
|---:|---|
| `-1` | Error o señal inválida |
| `0` | Reposo |
| `1` | Bíceps |
| `2` | Tríceps |
| `3` | Cocontracción |

El flujo requiere volver a un reposo estable antes de aceptar otro gesto. Los
tiempos principales se toman de `MyoFranka_1_Estados.m`:

- Bíceps sostenido: aproximadamente `0.30 s`, para publicar una selección de ida.
- Tríceps sostenido: aproximadamente `0.30 s`, para publicar una selección de vuelta.
- Cocontracción sostenida: aproximadamente `0.40 s`, para publicar
  `INICIAR_CICLO`.
- Reposo: aproximadamente `0.35 s`, para armar la detección del siguiente gesto.

Los tiempos exactos se pueden ajustar en la configuración del archivo de estados
después de validar su comportamiento con las señales reales.

## Flujo de ROS 2

`MyoFranka_3_Completo.m` comienza por defecto en modo de prueba:

```matlab
soloPruebas = true;
```

En ese modo publica:

- Estado: `/emg/state_test`
- Órdenes: `/myofranka_test/orden`

Cuando `soloPruebas` cambia a `false`, publica los topics reales:

- Estado: `/emg/state`
- Órdenes: `/myofranka/orden`

Solo debe cambiarse a `false` después de verificar la adquisición y disponer de
la configuración segura descrita en
[la guía de hardware](../fr3_pick_and_place/GUIA_PUESTA_EN_MARCHA_ROBOT.md).

Las órdenes reconocidas por el flujo MATLAB son:

- `SELECCIONAR_IDA`
- `SELECCIONAR_VUELTA`
- `INICIAR_CICLO`

Sin embargo, el receptor incluido en `fr3_pick_and_place` actualmente rechaza
las órdenes de selección y solo acepta `INICIAR_CICLO`. No existe todavía una
variante de vuelta implementada en el nodo C++: una orden de cocontracción inicia
el único ciclo actual definido en `pick_and_place.yaml`.

## Requisitos

- MATLAB con soporte ROS 2 habilitado.
- Acceso de red al Noraxon MR3.
- ROS 2 Jazzy en el PC de adquisición o una distribución compatible validada.
- RMW/DDS con el mismo `ROS_DOMAIN_ID` que el PC que ejecuta la puerta y el
  robot o simulación.
- El archivo `calibracion_MyoFranka.mat` cargado desde esta carpeta.

Antes de ejecutar el flujo real, revise en `MyoFranka_1_Estados.m`:

- Dirección IP y puerto del MR3.
- Índices de los canales de bíceps y tríceps.
- Modo de señal RAW o ENV.
- Frecuencia de adquisición.
- Umbrales de clasificación.
- Ruta y contenido de `calibracion_MyoFranka.mat`.

No modifique ni sustituya el archivo de calibración sin documentar los valores,
ejecutar primero los programas de prueba y revisar los estados publicados.

## Uso básico de prueba

1. Cambie al directorio del proyecto en MATLAB.
2. Mantenga `soloPruebas = true` en `MyoFranka_3_Completo.m`.
3. Compruebe que la dirección del MR3 coincide con el equipo disponible.
4. Ejecute `MyoFranka_3_Completo.m`.
5. Desde otra terminal, observe los datos simulados de prueba:

```bash
source /opt/ros/jazzy/setup.bash
ros2 topic echo /emg/state_test
```

También puede observar las órdenes de prueba:

```bash
ros2 topic echo /myofranka_test/orden
```

Sin electrodos o con la adquisición desconectada no se debe interpretar una
clasificación como válida. Compruebe primero que el MR3 entrega muestras,
reposo estable, bíceps, tríceps y cocontracción sin activar ningún movimiento.

## Conectar con la simulación

Para integrar MATLAB con la simulación FR3:

1. Inicie la simulación con:

```bash
source /opt/ros/jazzy/setup.bash
cd ~/UA/MyoFranka
source install/setup.bash
ros2 launch fr3_pick_and_place simulation.launch.py \
  use_rviz:=false run_sequence:=true
```

2. Inicie la puerta EMG con permisos habilitados únicamente para la simulación:

```bash
source /opt/ros/jazzy/setup.bash
source ~/UA/MyoFranka/install/setup.bash
ros2 run fr3_pick_and_place myofranka_receptor_fr3.py --ros-args \
  -p permitir_movimiento:=true \
  -p mapa_verificado:=true \
  -p habilitar_pinza:=true
```

3. Configure el mismo `ROS_DOMAIN_ID` en MATLAB y en ambos PC si se usa una
   adquisición remota.
4. Cambie `soloPruebas = false` en `MyoFranka_3_Completo.m`.
5. Espere muestras recientes de `/emg/state`.
6. Arme explícitamente la puerta:

```bash
ros2 service call /myofranka/armar std_srvs/srv/Trigger "{}"
```

Una cocontracción sostenida debe publicar `INICIAR_CICLO` y iniciar el único
ciclo disponible. Una vez finalizado, la puerta queda desarmada y requiere volver
a llamar al servicio `/myofranka/armar`.

El procedimiento completo de red entre dos PC está documentado en
[la guía de EMG y simulación](../fr3_pick_and_place/GUIA_EMG_RED_SIMULACION.md).

## Uso con hardware real

No active los topics reales ni habilite los parámetros físicos hasta completar:

- Calibración y validación de reposo, bíceps, tríceps y cocontracción.
- Comprobación de límites, colisiones y trayectoria del FR3.
- Validación de la pinza, el objeto y la escena real.
- Comprobación de parada de emergencia y autorización del responsable del puesto.

Para el lanzamiento integrado y los procedimientos de seguridad, consulte
[la guía de puesta en marcha del FR3](../fr3_pick_and_place/GUIA_PUESTA_EN_MARCHA_ROBOT.md).

La pérdida de EMG bloquea nuevas solicitudes, pero no interrumpe un ciclo ya
iniciado. La puerta de software no sustituye el paro físico ni los procedimientos
de seguridad del puesto.
