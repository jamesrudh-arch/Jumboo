#!/usr/bin/env bash
# Measures native skinned-glTF loading and real clip playback across the staged review library.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "SKIN BENCH: no engine at $GODOT"; exit 2; }
"$GODOT" --headless --path "$(pwd)/game" --script ../tools/lab/godot/skin_main.gd 2>&1 | grep -E '^SKINBENCH'
