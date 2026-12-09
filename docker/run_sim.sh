#!/bin/bash
# Attempt of the full pipeline (compute pose -> reach -> grasp -> lift -> come back) on iCub_SIM,
# headless under Xvfb. Started by run_demo.sh when SIM=1, or on its own:
#   docker run --rm --cpus=3 -v <out>:/out osrr/jontromanab__superquadric-grasping:demo bash /opt/docker/run_sim.sh
# A static table and a dynamic box matching the config.ini object superquadric (semi-axes
# 0.027 x 0.021 x 0.016 m at (-0.365,-0.031,-0.056) m in the robot root frame) are added to the
# simulated world; the object's height is read before and after the lift.
# iCub_SIM has no hand analog/tactile ports, so the grasp model is disabled (--grasp_model_type none).
set -u
OUT=${OUT:-/out}; mkdir -p "$OUT"
export DISPLAY=:99
Xvfb :99 -screen 0 800x600x24 > "$OUT/xvfb.log" 2>&1 &
yarpserver --write > "$OUT/sim_yarpserver.log" 2>&1 &
for i in $(seq 1 30); do yarp detect >/dev/null 2>&1 && break; sleep 1; done

wait_port() { for i in $(seq 1 ${2:-60}); do yarp exists "$1" >/dev/null 2>&1 && return 0; sleep 1; done; return 1; }

echo "[sim] starting iCub_SIM"
iCub_SIM > "$OUT/sim_icubsim.log" 2>&1 &
wait_port /icubSim/world 90 || { echo "[sim] iCub_SIM did not start"; exit 1; }
wait_port /icubSim/right_arm/rpc:i 60
echo "[sim] starting cartesian controller (yarprobotinterface + iKinCartesianSolver)"
yarprobotinterface --context simCartesianControl --config no_legs.xml > "$OUT/sim_robotinterface.log" 2>&1 &
sleep 5
iKinCartesianSolver --context simCartesianControl --part right_arm > "$OUT/sim_solver.log" 2>&1 &
wait_port /icubSim/cartesianController/right_arm/rpc:i 90 || { echo "[sim] cartesian controller not available"; tail -5 "$OUT/sim_solver.log"; }

# robot root (x,y,z) -> simulator world (x_s,y_s,z_s) = (-y, z+0.5976, -x-0.026)
r2s() { python3 -c "x,y,z=$1,$2,$3; print('%.4f %.4f %.4f'%(-y, z+0.5976, -x-0.026))"; }
read TX TY TZ < <(r2s -0.365 -0.031 -0.0715-0.02)
read OX OY OZ < <(r2s -0.365 -0.031 -0.056)
echo "world mk sbox 0.3 0.04 0.2 $TX $TY $TZ 0.5 0.5 0.5" | yarp rpc /icubSim/world
echo "world mk box 0.053 0.031 0.043 $OX $OY $OZ 1 0 0" | yarp rpc /icubSim/world
sleep 2
echo "world get box 1" | yarp rpc /icubSim/world | tee "$OUT/sim_box_before.txt"

echo "[sim] starting superquadric-grasping (move=yes, right hand)"
superquadric-grasping --from config.ini --context superquadric-grasping --which_hand right \
    --move yes --viewer no --calib_cam no --online no --grasp_model_type none \
    --nameFileSolution_right "$OUT/sim_right.txt" --nameFileOut_right "$OUT/sim_right" \
    > "$OUT/sim_module.log" 2>&1 &
MP=$!
wait_port /superquadric-grasping/rpc 120 || { echo "[sim] module rpc port not up"; tail -20 "$OUT/sim_module.log"; }
for i in $(seq 1 60); do [ -f "$OUT/sim_right.txt" ] && break; sleep 1; done
grep "optimal robot pose" "$OUT/sim_module.log"
echo "choose_hand right" | yarp rpc /superquadric-grasping/rpc
MAXT=${SIM_TIMEOUT:-300}
for i in $(seq 1 $MAXT); do
    grep -q "Come back home\|waypoint 1-back" "$OUT/sim_module.log" && break
    kill -0 $MP 2>/dev/null || break
    sleep 1
done
sleep 5
echo "world get box 1" | yarp rpc /icubSim/world | tee "$OUT/sim_box_after.txt"
grep -E "Go waypoint|reached|Object grasped|Come back|waypoint 1-back|ERROR|Error" "$OUT/sim_module.log" | head -40
kill -INT $MP 2>/dev/null; sleep 3; kill -9 $MP 2>/dev/null
pkill -f iKinCartesianSolver; pkill -f yarprobotinterface; pkill -f iCub_SIM; pkill yarpserver; pkill Xvfb
echo "[sim] done"
