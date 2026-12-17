#!/usr/bin/env bash
# Prepare a working Blender module (`bpy`) for headless asset generation.
#
# WHY THIS EXISTS
# Blender has no system package in this environment, and apt has no network route to the Debian/Ubuntu
# archives (only PyPI and GitHub are reachable). The `bpy` wheel on PyPI *is* Blender: it ships the real
# geometry kernel, modifier stack and glTF exporter. It links against X11 display libraries that are
# absent here, but those are only touched on a display/input path, which headless asset generation never
# executes.
#
# So: install the real Blender module, then supply stub implementations for the small set of symbols the
# loader demands. This is NOT a fake Blender. The verification step at the end builds geometry, applies a
# modifier and exports a GLB, so a stub that broke real work would fail loudly instead of quietly passing.
#
#   bash tools/pipeline/blender_env.sh           # install, prepare, verify
#   bash tools/pipeline/blender_env.sh --check    # verify only
#
# Verified here: Blender 5.0.1; cube 8 verts -> bevel -> 24 verts; GLB exported; Godot imported it.
set -euo pipefail

PY="${PYTHON_BIN:-/tmp/gdvenv/bin/python}"
LIBDIR="${BLENDER_LIBDIR:-/tmp/bpylibs}"
BPY_VERSION="${BPY_VERSION:-5.0.1}"
MODE="${1:---install}"

STUB_NAMES="libXfixes.so.3 libXrender.so.1 libXi.so.6 libXxf86vm.so.1 libSM.so.6 libICE.so.6
libxkbcommon.so.0 libGL.so.1 libGLX.so.0 libOpenGL.so.0 libEGL.so.1"

if [ ! -x "$PY" ]; then
  echo "BLENDER ENV FAIL: python not found at $PY (set PYTHON_BIN)" >&2
  exit 1
fi

rebuild_stubs() {
  gcc -shared -fPIC -o "$LIBDIR/libstub.so" "$LIBDIR/stubs.c"
  for n in $STUB_NAMES; do cp "$LIBDIR/libstub.so" "$LIBDIR/$n"; done
}

if [ "$MODE" != "--check" ]; then
  echo "== installing bpy $BPY_VERSION (the real Blender module, from PyPI) =="
  "$PY" -m pip install --quiet "bpy==$BPY_VERSION"
  mkdir -p "$LIBDIR"

  # The library *filenames* must exist before the first import attempt, otherwise the loader fails with
  # "cannot open shared object file" and never gets as far as naming a missing symbol. So an empty stub is
  # installed under every required name first, then rebuilt in place as missing symbols accrue.
  printf '/* Stub X11/XKB entry points Blender links against but never calls headlessly. */\n' \
    > "$LIBDIR/stubs.c"
  rebuild_stubs

  for _ in $(seq 1 200); do
    msg="$(LD_LIBRARY_PATH="$LIBDIR" "$PY" -c 'import bpy' 2>&1 || true)"
    sym="$(printf '%s' "$msg" | sed -n 's/.*undefined symbol: \([A-Za-z_][A-Za-z0-9_]*\).*/\1/p' | head -1)"
    if [ -z "$sym" ]; then
      if printf '%s' "$msg" | grep -qiE 'ImportError|OSError'; then
        echo "BLENDER ENV FAIL: unresolved error with no symbol:" >&2
        printf '%s\n' "$msg" >&2
        exit 1
      fi
      break
    fi
    if grep -q "\b${sym}(" "$LIBDIR/stubs.c"; then
      echo "BLENDER ENV FAIL: $sym still missing after stubbing" >&2
      printf '%s\n' "$msg" >&2
      exit 1
    fi
    printf 'int %s(void *a, void *b, void *c, void *d, void *e, void *f) { return 0; }\n' "$sym" \
      >> "$LIBDIR/stubs.c"
    echo "   stubbed $sym"
    rebuild_stubs
  done
fi

echo "== verifying Blender does real work, not just import =="
LD_LIBRARY_PATH="$LIBDIR" "$PY" - <<'PYCODE'
import os, sys, tempfile
import bpy

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_cube_add(size=2)
ob = bpy.context.active_object
v0 = len(ob.data.vertices)
mod = ob.modifiers.new("bev", "BEVEL")
mod.width = 0.1
bpy.ops.object.modifier_apply(modifier="bev")
v1 = len(ob.data.vertices)

out = os.path.join(tempfile.gettempdir(), "blender_env_probe.glb")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB")
size = os.path.getsize(out) if os.path.exists(out) else 0

ok = v0 > 0 and v1 > v0 and size > 0
print(f"BLENDER ENV version={bpy.app.version_string} verts={v0}->{v1} glb={size}B")
print("BLENDER ENV RESULT " + ("PASS" if ok else "FAIL"))
sys.exit(0 if ok else 1)
PYCODE
