#!/usr/bin/env bash
# Regenerates every district block with baked textures.
#
# Baking is not optional: without it the glTF exporter omits base colour and roughness entirely, so the
# districts reach Godot white. See tools/pipeline/art_bake.py for the measurement behind that claim.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2
PY="${BLENDER525_PY313:?set BLENDER525_PY313}"
RUNNER="${BLENDER525_RUNNER:-/tmp/run525.py}"
OUT="${1:-game/assets/models}"
DISTRICTS="${2:-ashfield harbor neon hollows foundry crown}"
for d in $DISTRICTS; do
  echo "=== $d ==="
  LD_LIBRARY_PATH="${BLENDER525_LIBDIR:-/tmp/bpylibs525}" \
  PYTHONPATH="${BLENDER525_SITE:-/tmp/site313}" \
    "$PY" "$RUNNER" x tools/pipeline/gen_city_blocks.py \
      --out "$OUT" --district "$d" --bake --bake-size 1024 2>&1 \
    | grep -E "^BLOCK|^BAKE|Traceback|Error"
done
