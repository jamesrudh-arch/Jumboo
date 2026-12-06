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

echo "== 3. engine boot + automated playthrough =="
if [ ! -d /tmp/chromium-libs/lib ]; then
  echo "SKIP browser deps missing (need /tmp/chromium-libs/lib and puppeteer-core)"
  exit 1
fi

OUT=$(cd "$(dirname "$0")/.." && PROBE_VERBOSE=1 LD_LIBRARY_PATH=/tmp/chromium-libs/lib \
  timeout 400 node tools/pipeline/run_engine.mjs --seconds 55 --timeout 130000 \
  --engine-arg --autotest 2>&1)

echo "$OUT" | grep -E '^\s*"(P )?TEST (PASS|FAIL|SUMMARY|RESULT)' | sed 's/^ *"//; s/",\?$//' | sed 's/^P //'

if ! echo "$OUT" | grep -q 'TEST RESULT ALL_PASS'; then
  echo "ENGINE/TEST FAIL"
  echo "$OUT" | grep -E 'SCRIPT ERROR|TEST FAIL' | head -20
  FAIL=1
fi
if ! echo "$OUT" | grep -q '"errorCount": 0'; then
  echo "ENGINE ERRORS PRESENT"
  echo "$OUT" | grep -A6 '"errors"' | head -20
  FAIL=1
fi

echo
if [ "$FAIL" -eq 0 ]; then
  echo "VERIFY: PASS"
else
  echo "VERIFY: FAIL"
fi
exit $FAIL
