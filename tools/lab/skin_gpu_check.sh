#!/usr/bin/env bash
# GPU-skinning regression suite: skeleton name rule, bone array type, retarget, animation LOD.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "SKINGPU: no engine at $GODOT"; exit 2; }
OUT=$(timeout 300 "$GODOT" --headless --path "$(pwd)/game" --script tests/skin_gpu_main.gd 2>&1)
echo "$OUT" | grep -E '^SKINGPU (LOD|CLIP|SUMMARY|RESULT|FAIL)'
echo "$OUT" | grep -q 'SKINGPU RESULT ALL_PASS' && ! echo "$OUT" | grep -q 'SCRIPT ERROR'
