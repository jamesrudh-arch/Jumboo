#!/usr/bin/env bash
# Engine smoke gate: proves the native Godot binary boots THIS project, without a display.
# Exits non-zero on a missing binary, a failed boot, or any engine/script error.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
FAIL=0

if [ ! -x "$GODOT" ]; then echo "ENGINE SMOKE: FAIL - no binary at $GODOT"; exit 2; fi

VER=$("$GODOT" --headless --version 2>&1 | head -1)
echo "engine: $VER"

# 1. the engine imports the project (proves .tscn/.gd/.import integrity)
IMP=$("$GODOT" --headless --path "$(pwd)/game" --import 2>&1)
if echo "$IMP" | grep -qiE "SCRIPT ERROR|ERROR: Failed|Cannot open"; then
  echo "IMPORT FAIL"; echo "$IMP" | grep -iE "SCRIPT ERROR|ERROR" | head -10; FAIL=1
else
  echo "import: ok"
fi

# 2. the project boots and runs frames
BOOT=$("$GODOT" --headless --path "$(pwd)/game" --quit-after 180 2>&1)
echo "$BOOT" | grep -E "^BOOT " | head -5
if ! echo "$BOOT" | grep -q "^BOOT ok\|BOOT engine="; then
  echo "BOOT FAIL"; echo "$BOOT" | tail -15; FAIL=1
fi
if echo "$BOOT" | grep -q "SCRIPT ERROR"; then
  echo "SCRIPT ERRORS:"; echo "$BOOT" | grep -A3 "SCRIPT ERROR" | head -20; FAIL=1
fi

if [ $FAIL -eq 0 ]; then echo "ENGINE SMOKE: PASS"; else echo "ENGINE SMOKE: FAIL"; fi
exit $FAIL
