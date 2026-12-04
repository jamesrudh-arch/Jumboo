#!/bin/sh
# Run a Blender build/render script headlessly.
#
# `bpy` as a Python module needs the X/GL libraries its binary links against; this container
# has none of them. `tools/blender/xlibs/gen.py` generates no-op stubs for exactly the
# symbols the import demands (background mode never calls any of them, and a call would die
# loudly rather than render something quietly wrong). Both paths are relative to the repo so
# the pipeline does not depend on /tmp surviving.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
VENV=${BLENDER_VENV:-/tmp/blenderenv}
LIBS=${BLENDER_LIBS:-/tmp/blendlibs}
if [ ! -x "$VENV/bin/python" ]; then
  echo "no bpy environment at $VENV (pip install bpy==4.2.0)" >&2
  exit 1
fi
if [ ! -f "$LIBS/libgenerated.so" ]; then
  echo "no X stubs at $LIBS (run tools/blender/xlibs/gen.py once)" >&2
  exit 1
fi
LD_LIBRARY_PATH="$LIBS" LD_PRELOAD="$LIBS/libgenerated.so" PYTHONPATH="$HERE:$ROOT/tools" \
  "$VENV/bin/python" "$@"
