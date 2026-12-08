#!/usr/bin/env bash
# P5 acceptance: >= 24 animated pedestrians within 45 m of the player, in every district.
# Runs the real game; headless, so it proves binding and animation, never appearance.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT_BIN="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
if [ ! -x "$GODOT_BIN" ]; then
  echo "CROWDTEST SKIP no engine at $GODOT_BIN"
  exit 1
fi
OUT=$(timeout 600 "$GODOT_BIN" --headless --path "$(pwd)/game" --script ../game/tests/crowd_acceptance.gd 2>&1)
echo "$OUT" | grep -E '^CROWDTEST (start|PASS|FAIL|NOTE|RESULT)'
if echo "$OUT" | grep -qE 'SCRIPT ERROR|Parse Error'; then
  echo "$OUT" | grep -E 'SCRIPT ERROR|Parse Error' | head -6
  exit 1
fi
echo "$OUT" | grep -q '^CROWDTEST RESULT ALL_PASS' || exit 1
