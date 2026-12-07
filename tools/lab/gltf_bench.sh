#!/usr/bin/env bash
# Measures the native engine's glTF importer against the whole staged asset library.
#
# Why this exists: the entire LEVM pipeline (tools/pipeline/convert_mesh.py + game/core/levm*.gd)
# was built on the finding that "the export template has the glTF modules compiled out". That was
# measured on a WebGPU-only wasm vendor build. A natively built Godot 4.7 has GLTFDocument, and this
# tool establishes, with numbers, what it can actually load.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1
GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
[ -x "$GODOT" ] || { echo "GLTF BENCH: no engine at $GODOT"; exit 2; }
"$GODOT" --headless --path "$(pwd)/game" --script ../tools/lab/godot/gltf_bench.gd 2>&1 \
  | grep -E '^BENCH'
