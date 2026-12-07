#!/usr/bin/env bash
# Validates game/core/clip_map.gd against the real UAL animation library.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "CLIPMAP CHECK: no engine at $GODOT"; exit 2; }
OUT=$("$GODOT" --headless --path "$(pwd)/game" --script ../tools/lab/godot/clip_main.gd 2>&1)
echo "$OUT" | grep -E '^CLIPTEST'
echo "$OUT" | grep -q 'CLIPTEST RESULT ALL_PASS' && ! echo "$OUT" | grep -q 'SCRIPT ERROR'
