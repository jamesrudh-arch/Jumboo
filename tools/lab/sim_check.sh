#!/usr/bin/env bash
# Milestone 1: entity architecture, population director, budget governor.
# Runs the sim suite plus the scaling bench. Both must pass.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "SIM CHECK: no engine at $GODOT"; exit 2; }
FAIL=0

OUT=$(timeout 300 "$GODOT" --headless --path "$(pwd)/game" --script tests/sim_main.gd 2>&1)
echo "$OUT" | grep -E '^SIMTEST (FAIL|part1|stage|SUMMARY|RESULT|POP|SIM PERF)'
if ! echo "$OUT" | grep -q 'SIMTEST RESULT ALL_PASS'; then
  echo "SIM SUITE FAIL"; echo "$OUT" | grep -E 'FAIL|SCRIPT ERROR' | head -12; FAIL=1
fi
# The only permitted ERROR is the config guard firing on purpose in the limit-refusal test.
ERRS=$(echo "$OUT" | grep -E 'SCRIPT ERROR' | wc -l)
if [ "$ERRS" -ne 0 ]; then
  echo "SIM SUITE ENGINE ERRORS ($ERRS)"; echo "$OUT" | grep 'SCRIPT ERROR' -A2 | head -12; FAIL=1
fi

SCALE=$(timeout 400 "$GODOT" --headless --path "$(pwd)/game" --script tests/scale_main.gd 2>&1)
echo "$SCALE" | grep -E '^SCALEBENCH (STEP|CHECK|PEAK|RESULT)'
if ! echo "$SCALE" | grep -q 'SCALEBENCH RESULT OK'; then
  echo "SCALE BENCH FAIL"; echo "$SCALE" | grep -E 'FAIL|SCRIPT ERROR' | head -12; FAIL=1
fi
if echo "$SCALE" | grep -q 'CHECK .*: FAIL'; then
  echo "SCALE BENCH CHECK FAILED"; FAIL=1
fi
echo "SIM CHECK: $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit $FAIL
