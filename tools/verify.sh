#!/usr/bin/env bash
# LEVERAGE: CINDER CITY - the gate that must pass before any commit claiming progress.
#
# Every check here runs against real artefacts. A check that cannot run reports BLOCKED and fails the
# gate; it is never treated as a pass.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
GODOT="${GODOT_BIN:-godot}"
PY="${PYTHON_BIN:-python3}"
FAIL=0

echo "== canon data =="
if ! "$PY" tools/pipeline/build_city_data.py --check; then
  echo "GATE FAIL: game/data/city.json does not match class-1 canon"; FAIL=1
fi

if ! command -v "$GODOT" >/dev/null 2>&1; then
  echo "GATE BLOCKED: no Godot at GODOT_BIN='$GODOT' - runtime checks cannot run"
  exit 1
fi

echo "== runtime: canon data guard =="
OUT=$(timeout 300 "$GODOT" --headless --path game --script res://tests/city_data_check.gd 2>&1)
echo "$OUT" | grep -E '^CITYDATA'
echo "$OUT" | grep -q 'CITYDATA RESULT PASS' || { echo "GATE FAIL: canon data guard"; FAIL=1; }

echo "== static: no retired implementation artefacts in the game tree =="
BAD=$(find game -type f \( -name '*.tscn' -o -name '*.levmsk' -o -name '*.pck' \) 2>/dev/null | wc -l)
[ "$BAD" -eq 0 ] || { echo "GATE FAIL: $BAD scene/pack/skin artefacts in game/"; FAIL=1; }
# Scan CONTENT only. tests/ is excluded deliberately: the canon guard has to name the retired
# districts in order to forbid them, and flagging its own prohibition list would be a false positive.
HITS=$(grep -rIl -E 'Hearthline|Glassward|Violet Mile|Low Cross|Breakwater|Foundry Reach' \
  --exclude-dir=tests game/ 2>/dev/null || true)
[ -z "$HITS" ] || { echo "GATE FAIL: retired district name in game content:"; echo "$HITS"; FAIL=1; }

echo
if [ "$FAIL" -eq 0 ]; then echo "GATE: PASS"; else echo "GATE: FAIL"; fi
exit "$FAIL"
