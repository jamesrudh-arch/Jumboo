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
# Rig integrity: a rig can be perfect at bind pose and torn apart by the clip it plays. This computes
# skinned vertex positions (what the GPU does) after real gameplay clips and requires human
# proportions. It is the check that would have caught the exploded rigid bodies in the crowd.
SKIN=$(timeout 300 "$GODOT" --headless --path "$(pwd)/game" --script tests/skin_extent_check.gd 2>&1)
echo "$SKIN" | grep -E '^SKINEXT'
if ! echo "$SKIN" | grep -q 'SKINEXT RESULT PASS'; then
  # Every rig in the library is shipping, so a failing rig is a shipping defect, not a note.
  echo "RIG INTEGRITY: FAIL - a rig that ships does not hold human proportions under animation"
  echo "             see docs/BLOCKER_REGISTER.md B-19"
  FAIL=1
fi
# Arm posture: SKINEXT proves a rig holds human proportions, but a permanently raised arm does not
# violate any extent bound - which is exactly how B-21 shipped. This measures upper-arm elevation over
# the walk cycle for BOTH arms, plus their symmetry. Soldier's left arm was parked 180 deg out by an
# asymmetric shoulder rest frame; this is the guard that catches it if it ever comes back.
ARM=$(timeout 300 "$GODOT" --headless --path "$(pwd)/game" --script tests/b21_arm_check.gd 2>&1)
echo "$ARM" | grep -E '^B21'
if ! echo "$ARM" | grep -q 'B21 RESULT PASS'; then
  echo "ARM POSTURE: FAIL - a shipping rig does not swing its arms naturally through the walk cycle"
  echo "             see docs/BLOCKER_REGISTER.md B-21"
  FAIL=1
fi
# iOS export readiness: the preset must exist and agree with the project. This proves the
# configuration only - it cannot export, sign or run on a device, and does not claim to.
IOS=$(timeout 300 "$GODOT" --headless --path "$(pwd)/game" --script tests/ios_export_check.gd 2>&1)
echo "$IOS" | grep -E '^IOSCHECK'
if ! echo "$IOS" | grep -q 'IOSCHECK RESULT PASS'; then
  echo "IOS EXPORT CONFIG: FAIL"
  FAIL=1
fi
echo "SIM CHECK: $([ "$FAIL" -eq 0 ] && echo PASS || echo FAIL)"
exit $FAIL
