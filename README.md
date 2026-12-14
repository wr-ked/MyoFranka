# MyoFranka

Workspace ROS 2 para experimentar con control por electromiografía (EMG) y una
secuencia de *pick-and-place* del Franka Research 3 (FR3). El flujo combina
adquisición/procesamiento de EMG en MATLAB, una puerta de órdenes ROS 2 y
planificación de movimiento con MoveIt 2.

> **Estado y seguridad:** la simulación disponible es cinemática y usa hardware
> falso. No modela fuerzas, contacto real, deslizamiento ni sensores físicos.
> Las posiciones articulares y la configuración de agarre son de prueba. Este
> repositorio no acredita una puesta en marcha segura en un FR3 real y no
> sustituye las protecciones ni la parada de emergencia del puesto.

## Componentes

El repositorio es un workspace de ROS 2 con dos submódulos:

| Ruta | Función |
|---|---|
| `src/` | Código de Franka ROS 2 y dependencias del workspace; submódulo upstream en la rama `jazzy`. |
| `fr3_pick_and_place/` | Paquete propio `fr3_pick_and_place`: secuencia MoveIt, simulación de pinza y puerta de control EMG. |
| `MyoFranka_EMG_MATLAB/` | Última versión MATLAB: calibración, lectura Noraxon MR3, estados EMG y publicación de órdenes ROS 2. |
| `build/`, `install/`, `log/` | Salidas locales de colcon; no son código fuente ni se deben versionar. |

Documentación específica:

- [Scripts MATLAB y conexión EMG](MyoFranka_EMG_MATLAB/README.md)
- [Paquete ROS 2 de pick-and-place](fr3_pick_and_place/README.md)

## Requisitos

- Ubuntu con ROS 2 Jazzy.
- `colcon`, `rosdep` y las dependencias de ROS declaradas por los paquetes.
- MoveIt 2 y la configuración FR3 suministrada por `src/`.
- Para EMG real: Noraxon MR3 accesible por HTTP, MATLAB con ROS Toolbox y
  configuración de red/DDS compatible con ROS 2.

El código no configura la red del laboratorio ni descarga o calibra datos EMG.
La carpeta MATLAB incluye un archivo de calibración existente; comprueba en su
ejecución que coincida con la adquisición actual.

## Obtener el workspace

Clona el repositorio junto con sus submódulos:

```bash
git clone --recurse-submodules https://github.com/wr-ked/MyoFranka.git
cd MyoFranka
```

Si ya se clonó sin submódulos:

```bash
git submodule update --init --recursive
```

El submódulo `src/` sigue la rama Jazzy de Franka ROS 2; `fr3_pick_and_place/`
es el paquete del proyecto. Los submódulos tienen sus propios historiales y
licencias.

## Instalar dependencias y compilar

Desde la raíz del workspace, en una terminal con ROS 2 Jazzy instalado:

```bash
source /opt/ros/jazzy/setup.bash
rosdep install --from-paths src fr3_pick_and_place --ignore-src -r -y
colcon build --packages-up-to fr3_pick_and_place --symlink-install
source install/setup.bash
```

Ejecuta `source install/setup.bash` en cada terminal nueva antes de utilizar
los paquetes compilados. Si la terminal tiene Conda activo y las herramientas
de ROS fallan al importar Python, usa una terminal sin ese entorno.

Para descubrir los paquetes que colcon ve en el workspace:

```bash
colcon list
```

## Probar la simulación de FR3

La simulación integra MoveIt, hardware falso, un cubo en la escena de
planificación y acciones simuladas para la pinza. No necesita un robot físico.
Consulta [el README del paquete](fr3_pick_and_place/README.md) para el detalle
de los argumentos, parámetros, servicios y limitaciones.

Terminal 1:

```bash
source /opt/ros/jazzy/setup.bash
source install/setup.bash
ros2 launch fr3_pick_and_place simulation.launch.py \
  use_rviz:=true run_sequence:=true
```

Terminal 2, para solicitar un ciclo directamente (sin pasar por la puerta EMG):

```bash
source /opt/ros/jazzy/setup.bash
source install/setup.bash
ros2 service call /pick_and_place/start_cycle std_srvs/srv/Trigger "{}"
```

La secuencia usa objetivos articulares preconfigurados. Antes de cambiar
parámetros, inspecciona el robot y las colisiones en RViz. Reinicia la
simulación para restaurar el objeto a su pose inicial.

## Prueba de órdenes EMG simuladas

El script MATLAB `MyoFranka_2_Prueba_ROS_SIM.m` de `MyoFranka_EMG_MATLAB/`
simula los estados mediante
botones y se conecta al dominio ROS 2 `10`. La simulación del paquete no inicia
por sí sola la puerta EMG; para probar la integración:

1. Inicia la simulación con `run_sequence:=true`, como en el ejemplo anterior,
   usando `ROS_DOMAIN_ID=10`.
2. En otra terminal, inicia la puerta:

   ```bash
   source /opt/ros/jazzy/setup.bash
   source install/setup.bash
   export ROS_DOMAIN_ID=10
   ros2 run fr3_pick_and_place myofranka_receptor_fr3.py
   ```
3. En MATLAB, ejecuta `MyoFranka_2_Prueba_ROS_SIM` y deja el estado en reposo.
4. Arma la puerta desde una terminal ROS 2 del mismo dominio:

   ```bash
   ros2 service call /myofranka/armar std_srvs/srv/Trigger "{}"
   ```
5. Pulsa **AMBOS (3)** para solicitar un ciclo.

La puerta queda desarmada después de cada ciclo y requiere armado manual para
el siguiente. El README de MATLAB explica las diferencias entre este simulador,
los publicadores aislados de prueba y la adquisición real.

## Hardware físico

`myofranka_control.launch.py` conecta la descripción FR3 con el hardware real y
lanza la puerta EMG. El movimiento, la verificación de la escena y la pinza
están deshabilitados por defecto mediante argumentos separados. Su presencia
no constituye una validación de seguridad: las poses de ejemplo no deben
usarse en un robot real sin revisión, prueba supervisada y autorización del
responsable del puesto. Consulta [las limitaciones y parámetros del paquete](fr3_pick_and_place/README.md#integracion-con-hardware).

## Estado funcional observado en el código

- La secuencia MoveIt usa cinco posturas articulares configuradas: `home`,
  `approach_pick`, `pick`, `approach_place` y `place`.
- La puerta EMG exige señal reciente, reposo estable y armado explícito;
  `SELECCIONAR_IDA`/`SELECCIONAR_VUELTA` eligen el sentido y
  `INICIAR_CICLO` ejecuta la ruta seleccionada.
- La ruta VUELTA invierte los puntos de recogida y colocación de IDA. Para
  probarla en simulación, ejecuta primero IDA para dejar el objeto en el extremo
  opuesto.
- La pérdida de EMG bloquea nuevas solicitudes, pero no detiene un movimiento
  que ya haya comenzado.
- La simulación mueve el cubo como objeto de la escena de MoveIt; no simula
  dinámica ni confirma que el agarre funcionaría en el mundo físico.
- El paso 1 carga `calibracion_MyoFranka.mat`, nombre normalizado del archivo
  incluido en `MyoFranka_EMG_MATLAB/`. El calibrador guarda el mismo nombre
  junto a su carpeta.

## Licencias

Este workspace reúne submódulos con licencias y mantenedores propios. Revisa
la licencia de cada componente antes de redistribuirlo; el paquete
`fr3_pick_and_place` declara Apache-2.0 en su manifiesto.
