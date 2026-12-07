#!/usr/bin/env bash
# Integration test for the assembled world: city + warehouse + pedestrians in one tree.
# Distinct from city_check.sh, which tests the district builder in isolation.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "WORLD CHECK: no engine at $GODOT"; exit 2; }
OUT=$(timeout 300 "$GODOT" --headless --path "$(pwd)/game" --script tests/world_main.gd 2>&1)
echo "$OUT" | grep -E '^WORLDTEST'
echo "$OUT" | grep -q 'WORLDTEST RESULT ALL_PASS' && ! echo "$OUT" | grep -q 'SCRIPT ERROR'
