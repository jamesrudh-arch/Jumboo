#!/usr/bin/env bash
# Rebuilds the sourced Marcus character end to end. Every stage reads CC0 sources and writes a report.
set -euo pipefail
cd "$(dirname "$0")/../.."
PY="/tmp/py313inst/bin/python3.13"
RUN="/tmp/run525.py"
export LD_LIBRARY_PATH=/tmp/bpylibs525 PYTHONPATH=/tmp/site313

echo "== 1. build character mesh from sourced base + target =="
"$PY" "$RUN" x tools/pipeline/gen_character_sourced.py

echo "== 2. rig from MPFB2 authored rig + retarget UAL clips =="
"$PY" "$RUN" x tools/pipeline/rig_from_mpfb_retarget.py

echo "== 3. prove clips deform the mesh =="
"$PY" "$RUN" x tools/pipeline/render_animated.py

echo "== 4. Khronos validation =="
node tools/pipeline/validate_glb.js game/assets/models/marcus_sourced.glb \
  game/assets/models/marcus_sourced_collision.glb game/assets/models/marcus_ual.glb \
  > production/runs/run01/CHARACTER_GLB_VALIDATION.txt 2>&1 || true
tail -2 production/runs/run01/CHARACTER_GLB_VALIDATION.txt
