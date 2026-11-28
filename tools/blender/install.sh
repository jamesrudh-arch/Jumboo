#!/bin/sh
# Install Blender 4.2's Python module (`bpy`) into this container.
#
#   sh tools/blender/install.sh
#
# One 519 MB wheel from PyPI, unpacked to $BPY_DIR (default /tmp/bpyx). It is not
# installed with pip because the GraphicsFault the wheel triggers on `import` has
# to be answered with symbol stubs first, and pip would abort on it. Unpacking and
# pointing PYTHONPATH at the directory gets the same result with control over the
# failure.
#
# ~/.cache is outside the snapshot, /tmp is wiped between sessions: if this is run
# again after a cold start it simply re-downloads. That is cheaper than shipping
# half a gigabyte of vendor binary in the repository.

set -e

BPY_DIR="${BPY_DIR:-/tmp/bpyx}"
WHEEL_DIR="${WHEEL_DIR:-/tmp/bpywheel}"
VERSION="${BPY_VERSION:-4.2.0}"
PY_TAG="cp311-cp311-manylinux_2_28_x86_64"

mkdir -p "$WHEEL_DIR" "$BPY_DIR"

if [ -d "$BPY_DIR/bpy" ] && [ -f "$BPY_DIR/bpy/__init__.so" ]; then
  echo "bpy already unpacked at $BPY_DIR"
else
  echo "fetching bpy $VERSION ($PY_TAG) ..."
  pip download "bpy==$VERSION" --no-deps --only-binary=:all: -d "$WHEEL_DIR"
  WHEEL="$WHEEL_DIR/bpy-$VERSION-$PY_TAG.whl"
  [ -f "$WHEEL" ] || WHEEL="$(ls "$WHEEL_DIR"/bpy-*.whl | head -1)"
  echo "unpacking $(basename "$WHEEL") ..."
  ( cd "$BPY_DIR" && unzip -q -o "$WHEEL" )
fi

# The glTF exporter imports numpy, and bpy does not bundle it. Without this the
# importer works and every export fails at the last step.
NUMPY_DIR="${NUMPY_DIR:-/tmp/numpy_extra}"
if [ ! -d "$NUMPY_DIR/numpy" ]; then
  echo "installing numpy for Blender's Python ..."
  pip install --no-deps --target "$NUMPY_DIR" numpy >/dev/null
fi

echo "building symbol stubs ..."
BPY_DIR="$BPY_DIR" python3 "$(dirname "$0")/make_stubs.py"

echo
echo "done. verify with:"
echo "  tools/blender/blender-python -c 'import bpy; print(bpy.app.version_string)'"
