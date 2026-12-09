#!/bin/bash
# Headless demo for superquadric-grasping (runs inside the image).
#  1. starts a yarpserver and runs the UNMODIFIED module offline (online=no, move=no, viewer=no)
#     with the repository's config.ini: it computes the grasping poses for both hands from the
#     object superquadric in the config and writes the solution files.
#  2. runs the offline benchmark (docker/bench, which includes src/computePose.cpp unchanged)
#     on the 42 trials logged by the authors in output/ (object superquadrics of the cat,
#     ladybug, lettuce, turtle experiments), with the Ipopt options of the module, and compares
#     time / cost / constraints / pose with the logged values and with Table III of the paper.
set -u
OUT=${OUT:-/out}
mkdir -p "$OUT"
SRC=/opt/superquadric-grasping
pass=1

echo "[demo] starting yarpserver"
yarpserver --write > "$OUT/yarpserver.log" 2>&1 &
YS=$!
for i in $(seq 1 30); do yarp detect >/dev/null 2>&1 && break; sleep 1; done
yarp detect 2>&1 | tail -1

echo "[demo] 1/2: superquadric-grasping module, offline, which_hand=both (config.ini object)"
rm -f "$OUT"/module_right.txt "$OUT"/module_left.txt
cd "$OUT"
superquadric-grasping --from config.ini --context superquadric-grasping \
    --which_hand both --move no --viewer no --calib_cam no --online no \
    --nameFileSolution_right "$OUT/module_right.txt" --nameFileSolution_left "$OUT/module_left.txt" \
    --nameFileOut_right "$OUT/module_right" --nameFileOut_left "$OUT/module_left" \
    > "$OUT/module.log" 2>&1 &
MP=$!
for i in $(seq 1 120); do
    { [ -f "$OUT/module_right.txt" ] && [ -f "$OUT/module_left.txt" ]; } && break
    kill -0 $MP 2>/dev/null || break
    sleep 1
done
sleep 2
kill -INT $MP 2>/dev/null; sleep 2; kill -9 $MP 2>/dev/null
grep -E "optimal robot pose|Problem not solved|config_ok" "$OUT/module.log"
for s in right left; do
    if [ -f "$OUT/module_$s.txt" ]; then
        echo "[demo] module $s: $(grep -E '^Final '"$s"' hand pose' "$OUT/module_$s.txt") ; $(grep 't for ipopt' "$OUT/module_$s.txt")"
    else
        echo "[demo] module $s: NO SOLUTION FILE"; pass=0
    fi
done

echo "[demo] 2/2: offline benchmark on the trials logged in output/ (computePose.cpp unchanged)"
python3 /opt/docker/parse_trials.py $SRC/output > "$OUT/trials.txt"
echo "[demo] $(wc -l < "$OUT/trials.txt") logged trials parsed"
/opt/docker/bench/build/sqgrasp_bench "$OUT/trials.txt" $SRC/app/conf/config.ini 2>"$OUT/bench.err" \
  | grep -v "^\[\|^robot pose" > "$OUT/bench.txt"
grep -v "^$\|^\*\|Ipopt\|EPL\|coin-or" "$OUT/bench.txt"
python3 /opt/docker/summarize.py "$OUT/bench.txt" | tee "$OUT/summary.txt"
grep -q "BENCH: PASS" "$OUT/summary.txt" || pass=0

# 2b. The shipped config.ini bounds the hand centre to z >= -0.1 m, but the objects of the logged
# experiments lie at z ~ -0.18 m (table plane z = -0.22 m), so the hand cannot reach them. Rerun
# with the lower z bound relaxed to -0.3 m (all other settings unchanged).
echo "[demo] 2b: same benchmark, variable bounds (-0.5..0, -0.2..0.2, -0.3..0.2) for both hands"
BOUNDS_L="-0.5 -0.2 -0.3 -3.14 -3.14 -3.14" BOUNDS_U="0.0 0.2 0.2 3.14 3.14 3.14" \
  /opt/docker/bench/build/sqgrasp_bench "$OUT/trials.txt" $SRC/app/conf/config.ini 2>"$OUT/bench_wide.err" \
  | grep -v "^\[\|^robot pose" > "$OUT/bench_wide.txt"
grep -v "^$\|^\*\|Ipopt\|EPL\|coin-or" "$OUT/bench_wide.txt"
python3 /opt/docker/summarize.py "$OUT/bench_wide.txt" | tee "$OUT/summary_wide.txt"
grep -q "BENCH: PASS" "$OUT/summary_wide.txt" || pass=0

kill $YS 2>/dev/null; sleep 1

# Optional: full pipeline in iCub_SIM (reach, grasp, lift); informative only, not part of PASS.
if [ "${SIM:-0}" = 1 ]; then OUT="$OUT/sim" bash /opt/docker/run_sim.sh; fi

if [ $pass = 1 ]; then echo "[demo] RESULT: PASS"; else echo "[demo] RESULT: FAIL"; fi
