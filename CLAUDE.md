# CLAUDE.md

## What this is

`superquadric-grasping`: the YARP/iCub module behind "A grasping approach based on superquadric
models" (G. Vezzani, U. Pattacini, L. Natale, ICRA 2017). The object is modelled as a superquadric
(11 parameters: 3 semi-axes, 2 exponents, position, ZYZ Euler angles). The volume that the iCub hand
can grasp is modelled as an ellipsoid. An Ipopt NLP finds the hand pose (6 variables: position and
ZYZ Euler) that brings L points sampled on the hand ellipsoid onto the object surface. It is subject
to 6 constraints:
- hand orientation (4 constraints),
- distance of the lowest hand point from the table plane,
- the palm must not penetrate the object.

This repository (jontromanab) is a non-fork copy of `giuliavezzani/superquadric-grasping` at 2017-04-12.
The original account now returns 404. Development moved to `robotology/superquadric-grasping`, which
has a rewritten history and a different layout.

## Layout

- `src/computePose.cpp`: class `grasping_NLP` (Ipopt TNLP). Holds the cost `F`, the finite-difference
  gradient and Jacobian, and the constraints `eval_g`. `main.cpp` `#include`s it.
- `src/main.cpp`: `GraspingModule` (yarp RFModule). It does the following:
  - reads `config.ini` (context `superquadric-grasping`);
  - gets the object from the config (`online no`) or from the superquadric-model RPC;
  - runs `computePose()` for the right, left or both hands;
  - optionally shows the poses on the camera image (`viewer`), calibrates them (`calib_cam`), and
    reaches, grasps and lifts with actionPrimitives (`move`).
- `src/idl.thrift`: the RPC interface (`yarp_add_idl`).
- `app/conf/*.ini`: module configuration and actionPrimitives grasp models.
- `output/`: solution files logged by the authors. There are 40 right-hand trials on 4 objects
  (cat, ladybug, lettuce, turtle), plus `test_left.txt`/`test_right.txt`. Each file holds the object
  superquadric, the stretched hand ellipsoid, the constraint bounds, the plane, the final pose and
  the Ipopt time.

## Build (native)

Dependencies: YARP 2.3.x with LIB_MATH, icub-main (iKin, ctrlLib, perceptiveModels,
actionPrimitives; built with IPOPT), icub-contrib-common, IPOPT 3.11, OpenCV 2.4.
```
mkdir build && cd build && cmake .. && make install
```

## Run

A `yarpserver` must be running, because `main()` exits if `checkNetwork()` fails. Then:
```
superquadric-grasping --from config.ini --context superquadric-grasping --which_hand both \
   --move no --viewer no --calib_cam no --online no
```
The module writes the solution files `nameFileSolution_right/left`. After that it keeps looping
until you send SIGINT.

## Docker (replication)

- `Dockerfile`: Ubuntu 16.04. Builds YARP v2.3.68, icub-main v1.6.0 and icub-contrib-common 1fb939d
  from source, then builds the unmodified module, then builds `docker/bench`.
- `docker/run_demo.sh` (the default CMD) does two things:
  1. starts a yarpserver and runs the module offline on the config object;
  2. runs `docker/bench/sqgrasp_bench` on the logged trials (`docker/parse_trials.py`) and
     summarises them with `docker/summarize.py`. The output ends with `[demo] RESULT: PASS|FAIL`.
- `docker/bench/bench.cpp` `#include`s `src/computePose.cpp` unchanged and uses the same Ipopt
  options as `GraspingModule::computePose()`. For each trial it compares the time, cost,
  constraint satisfaction and pose difference with the logged solution. Set `NO_DERIV_TEST=1` to
  drop Ipopt's first-order derivative test, which the module always enables.

```
docker build --progress=plain -t osrr/jontromanab__superquadric-grasping:demo .
docker run --rm --cpus=3 -v <out>:/out osrr/jontromanab__superquadric-grasping:demo
```
