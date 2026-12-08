#!/usr/bin/env bash
# LEVERAGE — verification gate.
#
# Three stages, all of which must pass. Run it before every commit that touches game/.
#
#   1. parse   — every .gd file parses (gdtoolkit gdparse)
#   2. lint    — every .gd file passes gdlint
#   3. engine  — the game boots in the real Godot runtime with zero engine errors, and an automated
#                playthrough drives the actual input map through the actual mission and passes
#
# Stage 3 is the only one that proves anything about gameplay. Stages 1–2 are fast syntactic checks;
# they cannot catch the type-inference and runtime errors that stage 3 does.
#
# Usage:  tools/verify.sh [--fast]     (--fast skips the engine run)
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

GDTOOL=/tmp/gdvenv/bin
FAIL=0

echo "== 1. parse =="
if [ -x "$GDTOOL/gdparse" ]; then
  while IFS= read -r f; do
    if ! "$GDTOOL/gdparse" "$f" >/dev/null 2>&1; then
      echo "PARSE FAIL $f"; "$GDTOOL/gdparse" "$f" 2>&1 | head -5; FAIL=1
    fi
  done < <(find game -name '*.gd' | sort)
  echo "   $(find game -name '*.gd' | wc -l) files checked"
else
  echo "SKIP gdtoolkit not installed (python3 -m venv /tmp/gdvenv && /tmp/gdvenv/bin/pip install gdtoolkit)"
  FAIL=1
fi

echo "== 2. lint =="
if [ -x "$GDTOOL/gdlint" ]; then
  while IFS= read -r f; do
    out=$("$GDTOOL/gdlint" "$f" 2>&1)
    if [ $? -ne 0 ]; then echo "LINT FAIL $f"; echo "$out" | head -6; FAIL=1; fi
  done < <(find game -name '*.gd' | sort)
  echo "   lint done"
fi

if [ "${1:-}" = "--fast" ]; then
  echo "== 3. engine run SKIPPED (--fast) =="
  exit $FAIL
fi

echo "== 3. engine boot + automated playthrough (native Godot) =="
# Stage 3 used to drive the project through a WebGPU-only wasm build in a browser, which cannot
# present a frame here and needed a 130 s timeout to boot. A native engine compiled from the
# 4.7-stable source tree (docs/BLOCKER_REGISTER.md B-01) runs the same project in ~9 s and reports
# engine stdout directly, so that is the gate now.
GODOT_BIN="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
OUT=""
if [ ! -x "$GODOT_BIN" ]; then
  echo "SKIP no native engine at $GODOT_BIN"
  echo "  build: cd /tmp/godot-src-probe && PATH=/tmp/shimbin:\$PATH /tmp/audenv/bin/scons \\"
  echo "         platform=linuxbsd target=editor vulkan=no x11=no pulseaudio=no dbus=no \\"
  echo "         speechd=no fontconfig=no alsa=no udev=no -j1"
  FAIL=1
else
  OUT=$(timeout 400 "$GODOT_BIN" --headless --path "$(pwd)/game" --quit-after 1200 -- --autotest 2>&1)
fi

echo "$OUT" | grep -E '^TEST (PASS|FAIL|SUMMARY|RESULT)'
echo "$OUT" | grep -E '^PERF' | head -6

if ! echo "$OUT" | grep -q 'TEST RESULT ALL_PASS'; then
  echo "ENGINE/TEST FAIL"
  echo "$OUT" | grep -E 'SCRIPT ERROR|TEST FAIL' | head -20
  FAIL=1
fi
# Direct check of what the engine itself printed. The old gate parsed a JSON summary emitted by the
# browser harness; with the native engine the script's own output is the evidence, so any script
# error or push_error is a failure.
ERRS=$(echo "$OUT" | grep -cE 'SCRIPT ERROR|ERROR: |push_error')
if [ "$ERRS" -ne 0 ]; then
  echo "ENGINE ERRORS PRESENT ($ERRS lines)"
  echo "$OUT" | grep -E 'SCRIPT ERROR|ERROR: ' -A3 | head -24
  FAIL=1
else
  echo "engine errors: 0"
fi

echo "== 4. district layout (six canon districts) =="
CITY=$("$(dirname "$0")/lab/city_check.sh" 2>&1)
echo "$CITY" | grep -E '^CITY |lamp_geometry|light_budget|ground_continuous|SUMMARY|RESULT'
if ! echo "$CITY" | grep -q 'CITYTEST RESULT ALL_PASS'; then
  echo "DISTRICT LAYOUT FAIL"
  echo "$CITY" | grep -E 'FAIL|SCRIPT ERROR' | head -10
  FAIL=1
fi

echo "== 5. animation binding (combat verbs -> real clips) =="
CLIP=$("$(dirname "$0")/lab/clipmap_check.sh" 2>&1)
echo "$CLIP" | grep -E '^CLIPTEST (combat_coverage|mapped_clips_animate|SUMMARY|RESULT)'
if ! echo "$CLIP" | grep -q 'CLIPTEST RESULT ALL_PASS'; then
  echo "ANIMATION BINDING FAIL"
  echo "$CLIP" | grep -E 'FAIL|SCRIPT ERROR' | head -10
  FAIL=1
fi

echo "== 6. integrated world (districts + warehouse + pedestrians) =="
WRLD=$("$(dirname "$0")/lab/world_check.sh" 2>&1)
echo "$WRLD" | grep -E '^WORLDTEST (FAIL|PERF|SUMMARY|RESULT)'
echo "$WRLD" | grep -E 'PASS (six_districts_in_integrated_scene|player_can_reach_all_districts|world|warehouse_is_exitable|buildings_solid|npcs_present|light_budget)' | head -8
if ! echo "$WRLD" | grep -q 'WORLDTEST RESULT ALL_PASS'; then
  echo "INTEGRATION FAIL"
  echo "$WRLD" | grep -E 'FAIL|SCRIPT ERROR' | head -12
  FAIL=1
fi

echo "== 7. population architecture (entities, governor, scaling) =="
SIMR=$("$(dirname "$0")/lab/sim_check.sh" 2>&1)
echo "$SIMR" | grep -E '^SIMTEST (SUMMARY|RESULT|part1|stage)|^SCALEBENCH (PEAK|CHECK|RESULT)|^SIM CHECK'
if ! echo "$SIMR" | grep -q 'SIM CHECK: PASS'; then
  echo "POPULATION ARCHITECTURE FAIL"
  echo "$SIMR" | grep -E 'FAIL|SCRIPT ERROR' | head -12
  FAIL=1
fi

echo "== 8. skinning cost reproduction (advisory measurement) =="
"$(dirname "$0")/lab/skin_check.sh" 2>&1 | grep -E '^SKINBENCH (SUMMARY|VERDICT|RESULT)'

echo "== 9. GPU-skinned characters, retargeted clips, animation LOD =="
SKR=$("$(dirname "$0")/lab/skin_gpu_check.sh" 2>&1)
echo "$SKR" | grep -E '^SKINGPU (LOD|CLIP|SUMMARY|RESULT)'
if ! echo "$SKR" | grep -q 'SKINGPU RESULT ALL_PASS'; then
  echo "GPU SKINNING FAIL"
  echo "$SKR" | grep -E 'FAIL|SCRIPT ERROR' | head -12
  FAIL=1
fi

echo "== 10. animation benchmark (1/8/16/24/32/48 characters) =="
AB=$("$(dirname "$0")/lab/anim_bench.sh" 2>&1)
echo "$AB" | grep -E '^ANIMBENCH (DENSE|CHECK|NOTE|RESULT)'
if ! echo "$AB" | grep -q '^ANIMBENCH RESULT OK'; then
  echo "ANIMATION BENCHMARK FAIL"
  echo "$AB" | grep -E 'FAIL|SCRIPT ERROR' | head -12
  FAIL=1
fi

echo "== 11. crowd acceptance (>=24 animated within 45 m, every district) =="
# One sweep, gated directly. This used to run up to three sweeps and gate the best one, because a
# sweep could measure a district at zero. That was a real defect in the population balance (a
# district could be emptied while the player was elsewhere and never refilled - see B-18), not
# measurement noise, and it is fixed. Running three sweeps to hide it would have hidden it. If this
# stage starts failing again, the crowd has a problem; do not restore the retry.
CR=$("$(dirname "$0")/lab/crowd_check.sh" 2>&1)
echo "$CR" | grep -E '^CROWDTEST (PASS|FAIL|RESULT)' | sed 's/^/   /'
if ! echo "$CR" | grep -q '^CROWDTEST RESULT ALL_PASS'; then
  echo "CROWD ACCEPTANCE FAIL"
  FAIL=1
fi

echo
if [ "$FAIL" -eq 0 ]; then
  echo "VERIFY: PASS"
else
  echo "VERIFY: FAIL"
fi
exit $FAIL
