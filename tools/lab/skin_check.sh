#!/usr/bin/env bash
# Reproduces the CPU-skinning cost measurement independently of any prior report.
# Advisory: it prints numbers and never fails the gate, because it is a measurement, not an assertion.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "SKIN CHECK: no engine at $GODOT"; exit 2; }
OUT=$(timeout 400 "$GODOT" --headless --path "$(pwd)/game" --script tests/skin_main.gd 2>&1)
echo "$OUT" | grep -E '^SKINBENCH (model|gpu|cpu model=(multidao_10|bento) actors=(1|12)|SUMMARY|VERDICT|RESULT)'
