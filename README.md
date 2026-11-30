# MyoFranka

ROS 2 workspace for EMG-triggered pick-and-place with a Franka Research 3.

The official Franka ROS 2 stack and the MyoFranka control package are separate
Git repositories, included here as sibling submodules. The package is maintained
in [`fr3_pick_and_place`](fr3_pick_and_place/README.md); the Franka repository
under `src` remains pinned to an upstream Franka commit.

## Clone and build

Clone this repository together with both submodules:

```bash
git clone --recurse-submodules https://github.com/wr-ked/MyoFranka.git
cd MyoFranka
```

Build the Franka stack and the MyoFranka package in the same ROS 2 workspace:

```bash
source /opt/ros/jazzy/setup.bash
colcon build --base-paths src fr3_pick_and_place --symlink-install
source install/setup.bash
```

The MATLAB EMG/calibration scripts are in
[`MyoFranka_calibracion_y_cocontraccion`](MyoFranka_calibracion_y_cocontraccion/).
See the package README and its robot startup guide before running on hardware.