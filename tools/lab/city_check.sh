#!/usr/bin/env bash
# Builds the six canon districts headlessly and asserts the layout numbers.
# Extracted from the main game deliberately: the district map is not yet wired into main.tscn, and
# the mandate says not to merge unfinished work into the playable build. This proves the world layer
# compiles, builds, collides and is walkable on its own.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "CITY CHECK: no engine at $GODOT"; exit 2; }
OUT=$("$GODOT" --headless --path "$(pwd)/game" --script world/city_main.gd 2>&1)
echo "$OUT" | grep -E '^CITY |^CITYTEST'
echo "$OUT" | grep -q 'CITYTEST RESULT ALL_PASS' && ! echo "$OUT" | grep -q 'SCRIPT ERROR'
