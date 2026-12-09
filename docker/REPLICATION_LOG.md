---
venue: ICRA
year: 2017
repo: jontromanab__superquadric-grasping
url: https://github.com/jontromanab/superquadric-grasping
commit: 356ee62
paper: A grasping approach based on superquadric models
languages: C++
ros: none (YARP 2.3.68 / iCub)
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/run_demo.sh, docker/run_sim.sh, docker/parse_trials.py, docker/summarize.py, docker/bench/ (CMakeLists.txt, bench.cpp)
base_image: ubuntu:16.04
gpu_required: "no"
data: bundled (42 pose-computation trials logged by the authors in output/, incl. 40 on 4 of the paper's 6 objects)
demo: "unmodified module computes both-hand grasp poses offline from config.ini (yarpserver running); computePose.cpp re-run on the 42 logged object superquadrics, compared with logged poses/times and Table III; optional SIM=1: reach/grasp/lift in headless iCub_SIM"
run_command: docker build -t osrr/jontromanab__superquadric-grasping:demo . && docker run --rm --cpus=3 -v <out>:/out osrr/jontromanab__superquadric-grasping:demo
result: partial
result_detail: "module builds (after a -DHAVE_CSTDDEF fix) and computes both poses offline (0.38/1.03 s). On the 42 logged trials: 42/42 solved with shipped config bounds but poses 4-10 cm off (config z bound excludes the objects); with relaxed z bound 40/42 solved, 42/42 feasible, cost equal to logged, median pose diff 1 mm / 1 deg (26/42 within 5 mm and 5 deg). Mean time 0.61 s vs logged 1.83 s and paper 1.15-1.89 s. iCub_SIM: reach to the pose within 6 mm, hand closes, lift stalls and the box is not lifted; real-robot grasp success (Table III) not reproducible"
fixes: "pass -DHAVE_CSTDDEF (CMakeLists concatenates ${YARP_DEFINES}${IPOPT_DEFINITIONS}, the Table V main.cpp.o failure of 2018); libblas-dev/liblapack-dev/gfortran for icub-main FindIPOPT; build YARP 2.3.68 / icub-main 1.6.0 / icub-contrib-common 1fb939d from source; bench config overrides placed before [sections]; iCub_SIM run with --grasp_model_type none (no hand analog/tactile ports)"
image_size: 1.2 GB
build_minutes: 9
work_minutes: 110
date: "2026-12-09"
---

## Summary

`superquadric-grasping` is the YARP/iCub module of Vezzani, Pattacini and Natale (ICRA 2017). It models
the object as a superquadric and the graspable volume of the hand as an ellipsoid. An Ipopt problem
computes a 6-DoF hand pose that puts L points of the hand ellipsoid on the object surface, with
constraints on hand orientation, on distance from the table and on palm penetration.

On Ubuntu 16.04, with YARP 2.3.68, icub-main 1.6.0 and icub-contrib-common built from source
(contemporary to the April 2017 snapshot):

- **The documented build fails.** The error is the same `main.cpp.o` compile failure that "Try to
  Start It!" reported in 2018: `IpSmartPtr.hpp: #error "don't have header file for stddef"`. The root
  cause is in `CMakeLists.txt`, which writes `add_definitions(${YARP_DEFINES}${IPOPT_DEFINITIONS} ...)`
  with no separator, so the IPOPT defines never reach the compiler. Passing `-DHAVE_CSTDDEF` in
  `CMAKE_CXX_FLAGS` fixes it without changing any upstream file.
- **The module runs offline as shipped.** With a yarpserver up and the repository `config.ini`
  (`online no`, `move no`), it computes poses for both hands from the configured object.
- **Optimisation core, checked against the authors' own data.** `output/` holds solution files logged
  by the authors for 40 trials on cat, ladybug, lettuce and turtle, 4 of the paper's 6 objects, plus 2
  more files. Each file records the object superquadric, the constraint bounds, the plane, the final
  pose and the Ipopt time. I re-ran the unmodified `computePose.cpp` on all 42 trials with the
  module's Ipopt options:
  - **With the variable bounds of the shipped `config.ini`:** every problem "solves", but the poses
    are 4-10 cm from the logged ones and the cost is 10-100x higher. The config bounds the hand
    centre to z >= -0.1 m, while the experiment objects sit at z ≈ -0.18 m. The shipped config does
    not match the one used in the experiments.
  - **With the lower z bound relaxed to -0.3 m:**
    - 40/42 trials solve and 42/42 end feasible.
    - The cost equals the logged cost, and the median difference from the logged pose is about 1 mm
      and 1°.
    - 26/42 trials are within 5 mm and 5°. Most of the others reach an equal cost at a symmetric
      orientation of the superquadric.
    - Mean computation time is 0.61 s (median 0.13 s), against 1.83 s in the logged files and
      1.15-1.89 s in the paper's Table III.
- **Simulation.** iCub_SIM runs headless under Xvfb, together with the cartesian controller. The
  module (`move yes`) reaches the computed pose within 6 mm and 0.06 rad and closes the hand. The lift
  then stalls, with the hand blocked about 2 cm from its target, and the box is pushed but not
  lifted.

The paper's main result is the grasp success rate on the real iCub (85-100 %, Table III), together
with the model reconstruction from stereo (superquadric-model, Table II). Neither can be reproduced
without the robot. Result: **partial**.

## Repository

- The jontromanab repository is a non-fork copy of `giuliavezzani/superquadric-grasping`. HEAD is
  356ee62 (2017-04-12, "Update README.md"), and the history spans 2016-03-23 to 2017-04-12.
- `gh api repos/giuliavezzani/superquadric-grasping` returns 404, so the original repository is gone.
- `robotology/superquadric-grasping`, where the README says development continued, has a different,
  rewritten history. Commit 356ee62 is not in it. It has a new layout (`include/`, `tutorial/`,
  `superquadric-grasp.xml`) and commits up to 2019-04 ("code compiles after yarp release 3.1.0").
  I replicated the jontromanab snapshot only.
- About 3.3k lines of C++:
  - `src/computePose.cpp`: the Ipopt TNLP, with finite-difference gradients;
  - `src/main.cpp`: the RFModule, which `#include`s `computePose.cpp`;
  - `src/idl.thrift`: the RPC interface.
- Configs are in `app/conf`. The author-logged solution files are in `output/`.
- The README lists dependencies with links only, with no versions or OS. It still says "accepted at
  IEEE ICRA 2016". The link to the online documentation points to the deleted account.

## Steps

1. Read README, CMakeLists, `computePose.cpp` and `main.cpp`. Findings:
   - The module needs a yarpserver: `main()` exits if `checkNetwork()` fails.
   - In offline mode (`online no`, `move no`, `viewer no`) it reads the object superquadric from
     `config.ini`, solves the problem, writes `nameFileSolution_*`, and then loops forever.
   - IOL and superquadric-model are only needed online, so I did not build them.
2. Fetched the paper. The PDF link on the lab page is dead. A Wayback capture of
   `lornat75.github.io/papers/2017/vezzani-icra.pdf` gives Table I (object sizes), Table II
   (reconstruction times) and Table III (success rate and pose computation time: cylinder 2.71 s,
   cat 1.15, bear 1.70, ladybug 1.89, lettuce 1.72, turtle 1.50).
3. Dockerfile: Ubuntu 16.04 with xenial packages (`coinor-libipopt-dev` 3.11.9, OpenCV 2.4.9, ACE,
   GSL, ODE, SDL). YARP v2.3.68 (Nov 2016, `CREATE_LIB_MATH=ON`) built from source.
4. icub-main v1.6.0 failed at CMake: `blas_PATH-NOTFOUND`, `lapack_PATH-NOTFOUND` and
   `gfortran_PATH`, "linked by target iKin". Its FindIPOPT resolves the libraries from `ipopt.pc`,
   which needs the `.so` dev links. Added `libblas-dev liblapack-dev gfortran`. icub-main then built
   (iKin, ctrlLib, actionPrimitives, iCub_SIM, cartesian controller devices), followed by
   icub-contrib-common 1fb939d (Jan 2017).
5. Module build as documented (kept in the image as `/opt/build_module_plain.log`):
   ```
   /usr/include/coin/IpSmartPtr.hpp:18:4: error: #error "don't have header file for stddef"
   CMakeFiles/superquadric-grasping.dir/build.make:95: recipe for target '.../src/main.cpp.o' failed
   <command-line>:0:11: warning: missing whitespace after the macro name
   ```
   `add_definitions(${YARP_DEFINES}${IPOPT_DEFINITIONS} -D_USE_MATH_DEFINES)` glues the definitions
   into a single malformed token. Fix: `cmake .. -DCMAKE_CXX_FLAGS=-DHAVE_CSTDDEF`. After that the
   module builds with no other change. `computePose.cpp` is compiled twice, as a source and through
   the include, but every method is inline, so it links.
6. Offline module run (`run_demo.sh` part 1): `config_ok 1`, and both poses are computed in 0.38 s
   and 1.03 s. Two quirks of the shipped config:
   - The last Euler angle of `object` is written `07406`, which YARP parses as octal (3846 rad).
   - `chosen_pose==true;` in `configBasics()` is a comparison, not an assignment.
7. Benchmark driver `docker/bench/bench.cpp`:
   - It `#include`s the unmodified `src/computePose.cpp` and uses exactly the Ipopt options of
     `GraspingModule::computePose()`: tol 1e-6, constr_viol_tol 1e-4, adaptive mu, L-BFGS, the
     first-order derivative test, and 48 hand points from `config.ini`.
   - `docker/parse_trials.py` turns the 42 logged files into a trials table, with the
     post-stretching hand ellipsoid, the object, the constraint bounds and the plane.
   - The driver reports status, iterations, time, cost, constraint check and the pose difference.
     For the logged pose it converts the solution back to the optimisation variable and evaluates
     its cost and constraints with the same NLP.
8. First bench run: every trial failed at iteration 1 (`Restoration_Failed`). My per-trial overrides
   had been appended after the `[general]` and `[arm_dependent]` sections of `config.ini`, so YARP
   put them inside a group. Writing them before the config text fixed it.
9. With the shipped bounds, 42/42 trials solve, but none matches the logged pose. The logged H
   centres sit at z ≈ -0.13 to -0.19 m, while `bounds_right_l` has z >= -0.1. The shipped config
   was tuned for its own object at z = -0.056. I added a second pass with bounds
   x∈[-0.5,0], y∈[-0.2,0.2], z∈[-0.3,0.2] (`BOUNDS_L/BOUNDS_U` env). With these bounds the logged
   solutions are reproduced.
10. iCub_SIM attempt (`docker/run_sim.sh`):
    - Setup: Xvfb, iCub_SIM, `yarprobotinterface --context simCartesianControl --config no_legs.xml`
      and `iKinCartesianSolver --part right_arm`. A static table and a 5.3×4.3×3.1 cm box at the
      config object position are created through `/icubSim/world`. The module is started with
      `move yes`, and the demo then sends `choose_hand right` over RPC.
    - First try: `tactile: unable to connect to /icubSim/right_hand/analog:o`. iCub_SIM has no hand
      analog or skin ports, so I used `--grasp_model_type none`.
    - Then the full sequence runs: home, approach waypoint (error 1.5 mm), grasp pose (error
      4-6 mm, 0.06-0.07 rad), close hand. The lift never finishes: the hand stays at |e| = 0.021 m
      until the 300 s timeout. The box is pushed about 1.5 cm sideways and 6.5 cm along the approach
      direction, and its height is unchanged.

## Result

Final run (`docker run --rm --cpus=3 -e SIM=1 ...`, 359 s including the 300 s simulation timeout):

```
[demo] module right: Final right hand pose  [-0.343 -0.026 -0.035 -1.046  2.882 -1.021] ; t for ipopt: 0.379029
[demo] module left: Final left hand pose  [-0.339 -0.033 -0.042 -1.129  0.229 -2.013] ; t for ipopt: 1.02702
[demo] 42 logged trials parsed
(shipped config.ini variable bounds)
object  n  solved  constr_ok(ours/logged)  t_ours_mean  t_logged_mean  t_paper  succ_paper  cost_ours_med  cost_logged_med  dpos_mm_med  drot_deg_med  same_pose
cat      10  10/10  10/10    0.10    2.08  1.15  85  2.95e-04  4.67e-05    55.2    50.3  0/10
ladybug  10  10/10  10/10    0.07    1.93  1.89  90  7.45e-04  1.45e-05    71.3    14.3  0/10
lettuce  10  10/10  10/10    0.06    1.93  1.72  90  3.28e-03  1.42e-04    88.1    46.8  0/10
turtle   10  10/10  10/10    0.07    1.51  1.5  85  2.57e-03  7.62e-06   100.3    35.7  0/10
[bench] all: 42/42 solved, 42/42 constraints satisfied; time ours mean 0.07 s ..., logged mean 1.83 s
[demo] 2b: same benchmark, variable bounds (-0.5..0, -0.2..0.2, -0.3..0.2) for both hands
cat      10  10/10  10/10    0.22    2.08  1.15  85  5.28e-05  4.67e-05     0.8     0.5  6/10
config    2   2/2   2/ 2    0.11    1.08  -  -  6.91e-05  6.93e-05     0.9     1.6  2/2
ladybug  10  10/10  10/10    0.33    1.93  1.89  90  1.44e-05  1.45e-05     0.7     0.3  9/10
lettuce  10   8/10  10/10    1.50    1.93  1.72  90  1.57e-04  1.42e-04     4.5     4.3  4/10
turtle   10  10/10  10/10    0.50    1.51  1.5  85  6.62e-06  7.62e-06     1.0     3.4  5/10
[bench] all: 40/42 solved, 42/42 constraints satisfied; time ours mean 0.61 s (median 0.13, max 9.64), logged mean 1.83 s (median 1.58, max 10.02)
BENCH: PASS
[sim] ... [Go waypoint 1]: point to be reached: -0.342858 -0.026398 -0.035191
[ERROR]Error in position : 0.00632829  Error in orientation  0.0603556
[Object grasped!]        (lift stalls; box height before/after 0.5409/0.5406 m in sim coordinates)
[demo] RESULT: PASS
```

What the comparison shows:

- **Pose quality.**
  - With matching bounds, the recomputed poses have the same cost as the logged ones (ladybug
    1.44e-5 vs 1.45e-5, cat 5.3e-5 vs 4.7e-5).
  - Many trials match the logged pose to within 1 mm and 1°.
  - Some trials differ by 20-75° at equal cost. Their position stays within a few mm, so these look
    like symmetric minima of the hand ellipsoid.
  - Two lettuce trials end with Ipopt status Infeasible/Restoration_Failed after thousands of
    iterations. Their last iterates are still feasible and within about 8 mm of the logged pose.
- **Time.**
  - The logged per-object means (cat 2.08, ladybug 1.93, lettuce 1.93, turtle 1.51 s) do not match
    Table III exactly (1.15/1.89/1.72/1.50 s). The cat logs include one 10 s outlier, so the logs are
    probably not the exact trials behind the table.
  - Here the same problems take 0.2-1.5 s per object on average with the paper's bounds (about 3x
    faster than the logs), and 0.06-0.1 s with the tighter shipped bounds. The time stays in the
    paper's "real-time compatible" range of 1-2 s.
- **Grasp success** (85-100 %, Table III) needs the real iCub and stereo vision, so it was not
  evaluated. The simulator test only shows that the reach/grasp pipeline runs.

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/jontromanab__superquadric-grasping.git
cd jontromanab__superquadric-grasping
docker build --progress=plain -t osrr/jontromanab__superquadric-grasping:demo .
docker run --rm --cpus=3 -v <out>:/out osrr/jontromanab__superquadric-grasping:demo
# optional simulator attempt (adds ~5 min): -e SIM=1   (results in <out>/sim/)
# outputs: <out>/module_{right,left}.txt (module solutions), <out>/bench.txt, <out>/bench_wide.txt,
#          <out>/summary*.txt, <out>/module.log
# single benchmark: docker run --rm ... bash -c 'python3 /opt/docker/parse_trials.py /opt/superquadric-grasping/output > /tmp/t;
#   BOUNDS_L="-0.5 -0.2 -0.3 -3.14 -3.14 -3.14" BOUNDS_U="0 0.2 0.2 3.14 3.14 3.14" \
#   /opt/docker/bench/build/sqgrasp_bench /tmp/t /opt/superquadric-grasping/app/conf/config.ini'
```

## Comparison with Try to Start It! (2018)

The 2019 RA-L paper (ref. [25]) recorded superquadric-grasping as follows:

- **Table I:** YARP / C++, no OS given, dependencies "IPOPT, OpenCV".
- **Fig. 5:** in the "partial documentation" group.
- **Table V (ongoing work):** the build failed with
  `CMakeFiles/superquadric-grasping.dir/build.make:96: recipe for target 'CMakeFiles/superquadric-grasping.dir/src/main.cpp.o' failed`.
- It got no working image.

- **Still the same:**
  - The repository has not changed since 2017-04-12.
  - The README still lists dependencies only as links, with no versions or OS. It still calls the
    paper "accepted at IEEE ICRA 2016" and says the theory "will be available soon".
  - Building as documented still fails at `main.cpp.o`. The cause now has a name: CMakeLists glues
    `${YARP_DEFINES}${IPOPT_DEFINITIONS}`, so Ipopt's `HAVE_CSTDDEF` is lost
    (`IpSmartPtr.hpp: #error "don't have header file for stddef"`).
  - There is still no description of how to run the module (yarpserver, RPC `choose_hand`), and no
    test.
- **Changed or new problems:**
  - The compile error has a one-flag fix (`-DHAVE_CSTDDEF`). The module then builds and runs offline,
    which goes beyond the 2018 result.
  - The full YARP/iCub stack had to be built from source at 2016-17 versions, and icub-main's
    FindIPOPT needs BLAS/LAPACK/gfortran dev packages that nobody documents.
  - The original `giuliavezzani` repository and its online documentation are gone (404). The
    `robotology` successor has a rewritten history and differs substantially (restructured, ported to
    YARP 3).
  - The paper PDF link on the lab page is dead; a Wayback copy exists.
  - The shipped `config.ini` does not match the logged experiments: its variable bounds make the
    experiment objects unreachable, and one Euler angle is written as an octal literal.
- **Not available then or now:**
  - the real iCub, and so the grasp success rates of Table III;
  - the stereo point clouds and the superquadric-model run behind Table II;
  - the configuration used in the experiments, which had to be inferred;
  - data for the cylinder and bear objects. The logs bundled in `output/` (40 trials on 4 objects)
    were enough to validate the optimisation core and its timing.

## Limitations / notes

- The experiment variable bounds (x∈[-0.5,0], y∈[-0.2,0.2], z∈[-0.3,0.2]) are my reconstruction. The
  logged files store the constraint bounds and the plane, but not the variable bounds. The logged
  object vectors are rounded to 3 decimals.
- The hand ellipsoid used is the one printed in the logs (already stretched to the object). The
  number of hand points is 48, from `config.ini`; the paper mentions 46.
- Timing is with `--cpus=3` on a modern CPU and includes Ipopt's first-order derivative test, which
  the module always enables. Run `NO_DERIV_TEST=1` to exclude it.
- The iCub_SIM run uses no grasp model and a box approximating the superquadric. Its object
  placement and contact physics are rough, so the failed lift says nothing about the method.
  `viewer`, `calib_cam` (depth2kin) and the online superquadric-model connection were not exercised.
- CPU only; GPU not used.
