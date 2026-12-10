# MyoFranka

Workspace ROS 2 para controlar un Franka Research 3 (FR3) mediante señales EMG
de bíceps y tríceps. Una cocontracción muscular sostenida solicita una secuencia
de pick-and-place; el movimiento del robot no se controla directamente desde
MATLAB, sino a través de una puerta de seguridad ROS 2 y de MoveIt 2.

> **Advertencia:** la secuencia para el robot físico no está validada para
> ejecución real. Antes de habilitar movimiento deben comprobarse el robot, las
> posturas, la pinza, la escena de colisión, las versiones de ROS/Franka y el
> procedimiento de parada de emergencia.

## Arquitectura y propiedad del código

El repositorio combina dos proyectos independientes:

```text
MyoFranka
├── src/                    # submódulo oficial franka_ros2
├── fr3_pick_and_place/     # paquete propio de esta aplicación
└── MyoFranka_calibracion_y_cocontraccion/
                             # MATLAB y calibración EMG propios
```

### Pila oficial de Franka y ROS 2

El directorio [`src/`](src/) es el submódulo de
[Franka Robotics `franka_ros2`](.gitmodules), fijado a la rama `jazzy`.
Incluye:

- [`libfranka`](src/libfranka/): biblioteca oficial de comunicación FCI con el
  robot; la versión declarada es `0.20.5`.
- [`franka_hardware`](src/franka_hardware/): interfaz del hardware Franka con
  `ros2_control`.
- [`franka_gripper`](src/franka_gripper/): acciones ROS 2 para la pinza
  (`Move` y `Grasp`).
- [`franka_description`](src/franka_description/): URDF/Xacro y descripción
  del FR3.
- [`franka_fr3_moveit_config`](src/franka_fr3_moveit_config/): configuración de
  MoveIt 2 para planificar el brazo.
- [`franka_msgs`](src/franka_msgs/): mensajes y acciones específicos de Franka.
- Paquetes adicionales de bringup, Gazebo, controladores y autocolisión.

Estos componentes proporcionan la comunicación con el robot, el hardware, la
descripción, la planificación y las interfaces de la pinza. El código de
MyoFranka no envía comandos FCI ni controla motores directamente.

### Código propio de MyoFranka

El paquete [`fr3_pick_and_place/`](fr3_pick_and_place/) añade:

- [`pick_and_place_node.cpp`](fr3_pick_and_place/src/pick_and_place_node.cpp):
  secuencia de cuatro waypoints usando MoveIt y las acciones oficiales de la
  pinza.
- [`myofranka_receptor_fr3.py`](fr3_pick_and_place/scripts/myofranka_receptor_fr3.py):
  puerta EMG que valida la señal, el armado del operador y los permisos antes
  de solicitar un ciclo.
- [`simulation_setup.py`](fr3_pick_and_place/scripts/simulation_setup.py) y
  [`simulated_gripper.py`](fr3_pick_and_place/scripts/simulated_gripper.py):
  preparación de la escena de MoveIt y sustituto de la pinza.
- [`pick_and_place.yaml`](fr3_pick_and_place/config/pick_and_place.yaml):
  posturas articulares, límites de planificación y parámetros de la pinza.

El archivo
[`MyoFranka_calibracion_y_cocontraccion/myofranka_receptor_fr3.py`](MyoFranka_calibracion_y_cocontraccion/myofranka_receptor_fr3.py)
es únicamente un punto de entrada compatible. Redirige a la implementación
instalada del paquete `fr3_pick_and_place`.

## Flujo completo

```text
Noraxon MR3
    │ HTTP
    ▼
MyoFranka_1_Estados.m
    │ estados EMG y eventos de modo/ciclo
    ▼
/emg/state                 /myofranka/orden
    │                               │
    └──────────────┬────────────────┘
                   ▼
myofranka_cycle_gate (Python)
                   │ /pick_and_place/start_cycle
                   ▼
pick_and_place_node (C++)
             ┌─────┴─────┐
             ▼           ▼
          MoveIt      Franka Gripper
             │           │
             └─────┬─────┘
                   ▼
                FR3 real
```

### 1. Adquisición y clasificación EMG

[`MyoFranka_1_Estados.m`](MyoFranka_calibracion_y_cocontraccion/MyoFranka_1_Estados.m)
lee el Noraxon MR3 por HTTP, rectifica y filtra los canales calibrados, y
clasifica la señal como:

| Estado | Significado |
|---:|---|
| `-1` | Error o señal inválida |
| `0` | Reposo |
| `1` | Bíceps |
| `2` | Tríceps |
| `3` | Cocontracción |

La calibración se carga desde
[`calibracion_MyoFranka.mat`](MyoFranka_calibracion_y_cocontraccion/calibracion_MyoFranka.mat).
El bíceps mantenido aproximadamente `0.30 s` selecciona ida; el tríceps durante
el mismo tiempo selecciona vuelta. La cocontracción mantenida aproximadamente
`0.40 s` solicita la secuencia seleccionada. Cada gesto requiere volver a reposo
estable aproximadamente `0.35 s` antes de reconocer el siguiente.

[`MyoFranka_3_Completo.m`](MyoFranka_calibracion_y_cocontraccion/MyoFranka_3_Completo.m)
publica estos datos mediante ROS 2. Por seguridad, empieza con
`soloPruebas = true`, usando `/emg/state_test` y `/myofranka_test/orden`.
El flujo real utiliza `/emg/state` y `/myofranka/orden` cuando
`soloPruebas = false`.

Para probar el protocolo sin electrodos se puede usar
[`MyoFranka_2_Prueba_ROS.m`](MyoFranka_calibracion_y_cocontraccion/MyoFranka_2_Prueba_ROS.m).

### 2. Puerta de seguridad EMG

El nodo Python escucha `/emg/state` y `/myofranka/orden`, pero no acepta una
orden automáticamente. El operador debe armarlo mediante:

```bash
ros2 service call /myofranka/armar std_srvs/srv/Trigger "{}"
```

Antes de armar, exige:

- `permitir_movimiento=true`.
- `mapa_verificado=true`.
- `habilitar_pinza=true`.
- Servicios `/pick_and_place/start_cycle` y
  `/pick_and_place/start_return_cycle` disponibles.
- EMG válida y reciente.
- Reposo EMG estable.

Tras armar para un ciclo, el bíceps selecciona ida y el tríceps vuelta; después
de volver a reposo, una cocontracción inicia el modo seleccionado. Al aceptar la
cocontracción, el sistema queda ocupado y desarmado; hay que armarlo de nuevo
para el siguiente ciclo. La pérdida de EMG bloquea nuevas órdenes, pero no
cancela un ciclo que ya haya comenzado: para eso se debe usar el procedimiento
físico de parada de emergencia.

### 3. Secuencia robótica

El nodo C++ expone `/pick_and_place/start_cycle` para ida y
`/pick_and_place/start_return_cycle` para vuelta. Ambos comienzan en `home`;
vuelta invierte origen y destino, usando los mismos waypoints:

1. Ir a `home`.
2. Ir a `approach_pick`.
3. Abrir la pinza.
4. Ir a `pick`.
5. Cerrar mediante la acción oficial `Grasp`.
6. Ir a `approach_place` y después a `place`.
7. Abrir la pinza.
8. Retirarse de `place` pasando de nuevo por `approach_place`.
9. Volver a `home` y cerrar la pinza.

Para la vuelta, el robot recoge en `place` y devuelve el objeto a `pick`.
La puerta no comprueba dónde está el objeto antes de solicitar el recorrido.

Cada tramo se planifica de forma independiente con MoveIt a partir de objetivos
articulares. No se garantiza una trayectoria cartesiana recta entre waypoints.
Las posiciones están en radianes y se validan antes de iniciar la secuencia.

## Lanzadores y modos de ejecución

### Robot real

[`myofranka_control.launch.py`](fr3_pick_and_place/launch/myofranka_control.launch.py)
inicia MoveIt con la descripción oficial del FR3, el nodo de secuencia propio y
la puerta EMG. Los permisos están desactivados por defecto:

```bash
ros2 launch fr3_pick_and_place myofranka_control.launch.py \
  robot_ip:=ROBOT_IP \
  cycle_enabled:=true \
  permitir_movimiento:=true \
  mapa_verificado:=true \
  habilitar_pinza:=true
```

El lanzamiento no arma el sistema ni inicia un ciclo automáticamente.

### Simulación con MoveIt

[`simulation.launch.py`](fr3_pick_and_place/launch/simulation.launch.py) usa
únicamente MoveIt con hardware falso, una escena de colisiones virtual y los
nodos propios de simulación. No inicia Gazebo ni simula física:

```bash
ros2 launch fr3_pick_and_place simulation.launch.py
```

Para habilitar la secuencia, inspeccionar primero el robot y solicitar después
el ciclo explícitamente:

```bash
ros2 launch fr3_pick_and_place simulation.launch.py run_sequence:=true
ros2 service call /pick_and_place/start_cycle std_srvs/srv/Trigger "{}"
```

La pinza simulada realiza un *attach* cinemático del objeto dentro de la escena
de MoveIt. Esta modalidad valida la planificación y el flujo pick-and-place,
pero no demuestra contacto, física, fuerza de agarre ni fiabilidad mecánica reales.

## Instalación y compilación

Clonar el repositorio junto con ambos submódulos:

```bash
git clone --recurse-submodules https://github.com/wr-ked/MyoFranka.git
cd MyoFranka
```

Si el entorno ya tiene instalados y disponibles los paquetes ROS 2 de Franka y
MoveIt necesarios, compilar únicamente el paquete de esta aplicación:

```bash
source /opt/ros/jazzy/setup.bash
colcon build --base-paths fr3_pick_and_place \
  --packages-select fr3_pick_and_place --symlink-install
source install/setup.bash
```

El comando presupone que también se ha cargado el *overlay* donde están
instalados los paquetes ROS 2 de Franka, si no pertenecen a
`/opt/ros/jazzy` (cargarlo después de Jazzy y antes de compilar). Deben estar
disponibles `franka_msgs`, MoveIt y las dependencias ROS 2 de compilación. La
opción `--packages-select` evita compilar paquetes del submódulo: solo compila
`fr3_pick_and_place` y resuelve sus dependencias desde el entorno ya instalado.

Para usar los lanzadores, el entorno debe tener disponibles los paquetes
oficiales de Franka y MoveIt, por ejemplo `franka_bringup`,
`franka_description` y `franka_fr3_moveit_config`.
Este comando no los instala ni compila; si faltan, primero hay que preparar el
entorno de Franka para que esos paquetes ROS 2 estén disponibles.

Si las dependencias de Franka están en el submódulo `src/` y no en un
*overlay* instalado, compilar el paquete junto con las dependencias que colcon
detecte en los árboles de fuentes:

```bash
source /opt/ros/jazzy/setup.bash
colcon build --base-paths src fr3_pick_and_place \
  --packages-up-to fr3_pick_and_place --symlink-install
source install/setup.bash
```

`--packages-up-to` compila el paquete y su cierre de dependencias encontrado en
`src/`, sin compilar los paquetes independientes del submódulo. Puede incluir
varios paquetes transitivos, también dependencias de ejecución requeridas por
los lanzadores. Si Conda está activo, desactivarlo antes de cargar ROS Jazzy;
si CMake ya había cacheado otro Python, añadir `--cmake-clean-cache
--cmake-args -DPython3_EXECUTABLE=/usr/bin/python3` a la compilación.

### Preparar cada terminal nueva

Cada pestaña nueva de la terminal empieza con un entorno limpio. Ejecuta estos
comandos en cada una, ajustando la ruta del repositorio si es distinta:

```bash
source /opt/ros/jazzy/setup.bash
source ~/UA/MyoFranka/install/setup.bash
```

Si los paquetes ROS 2 de Franka están instalados en otro workspace, carga
también su entorno después de ROS Jazzy y antes del de MyoFranka:

```bash
source /opt/ros/jazzy/setup.bash
source /ruta/al/workspace_franka/install/setup.bash
source ~/UA/MyoFranka/install/setup.bash
```

La versión usada para la documentación y las comprobaciones parciales es ROS 2
Jazzy. La compatibilidad con Humble no está verificada; antes de usarla en otro
entorno deben comprobarse las versiones de ROS 2, Franka, MoveIt y Gazebo.

Para instrucciones operativas más detalladas del robot físico, consultar
[`fr3_pick_and_place/README.md`](fr3_pick_and_place/README.md) y
[`GUIA_PUESTA_EN_MARCHA_ROBOT.md`](fr3_pick_and_place/GUIA_PUESTA_EN_MARCHA_ROBOT.md).
Para conectar por ROS 2/DDS un PC de adquisición EMG a la simulación, consultar
[`GUIA_EMG_RED_SIMULACION.md`](fr3_pick_and_place/GUIA_EMG_RED_SIMULACION.md).