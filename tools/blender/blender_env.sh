#!/usr/bin/env bash
# Source this before running any Blender/Cycles command in this sandbox.
#
#   source tools/blender/blender_env.sh
#   "$BLENDER_PY" tools/blender/render_probe.py
#
# ---------------------------------------------------------------------------
# Why this file exists
# ---------------------------------------------------------------------------
# The Blender build available here is a `bpy` wheel, not the editor binary, and it expects a
# display that does not exist. Three separate problems had to be solved to get a single pixel out
# of it. Each one is recorded here so it is never re-derived:
#
# 1. `libgenerated.so` must be preloaded, or importing `bpy` raises
#    `undefined symbol: xkb_state_update_mask, version V_0.5.0`.
#
# 2. `bpy`'s shared objects have 142 undefined X11 / GLX / XInput / XKB symbols. A stub library
#    providing all of them is generated below on first use. Background Blender never creates a
#    display, so none of the stubs is ever called; they exist purely to satisfy the dynamic linker.
#
# 3. **Cycles is the only usable engine.** EEVEE-Next requires a desktop OpenGL 4.3 context. The
#    only GPU stack in this sandbox is ANGLE-on-Vulkan-on-SwiftShader, which Maxes out at
#    OpenGL ES 3.1 (verified: `GL_VERSION = OpenGL ES 3.1.0 (ANGLE 2.1.24077)`). EEVEE therefore
#    cannot initialise here, ever, and its `System` engine is not compiled into this wheel at all.
#    Cycles is present as an addon, is not registered until enabled at runtime, and renders happily
#    on CPU. Enable it with `addon_utils.enable('cycles')` before assigning `scene.render.engine`.
#
# Verified working: a lit 400x260 Cycles CPU render at 16 samples completes in ~1.7 s.

set -u

BLENDER_ENV_ROOT="${BLENDER_ENV_ROOT:-/tmp/blenderenv}"
BLENDLIBS="${BLENDLIBS:-/tmp/blendlibs}"
XSTUBS="${XSTUBS:-/tmp/xstubs}"

if [[ ! -x "$BLENDER_ENV_ROOT/bin/python" ]]; then
  echo "blender_env.sh: no interpreter at $BLENDER_ENV_ROOT/bin/python" >&2
  return 1 2>/dev/null || exit 1
fi

mkdir -p "$XSTUBS"

# --- X11 / GLX stub library -------------------------------------------------
# Generated from the actual undefined-symbol set rather than a hand-copied list, so it stays
# correct if the wheel changes.
if [[ "${BLENDER_REBUILD_STUBS:-0}" == "1" || ! -f "$XSTUBS/libX11.so.6" ]]; then
  python3 - "$XSTUBS" <<'PY'
import subprocess, glob, re, os, sys

stubdir = sys.argv[1]
root = '/tmp/blenderenv/lib/python3.11/site-packages/bpy'
libs = glob.glob(root + '/lib/*.so') + [root + '/__init__.so']

syms = set()
for lib in libs:
    out = subprocess.run(['nm', '-D', '--undefined-only', lib],
                         capture_output=True, text=True).stdout
    for line in out.splitlines():
        m = re.search(r'U\s+(\w+)$', line.strip())
        if m and re.match(r'^(X|Xkb|Xf86|XF86|glX|glu|EGL)', m.group(1)):
            syms.add(m.group(1))

body = [
    '/* X11 / GLX / XInput / XKB stand-ins for headless bpy.            */',
    '/* Generated from the full undefined-symbol set of bpy\'s objects.  */',
    '/* Background Blender never opens a display, so no function here   */',
    '/* is ever called; each returns the null value for its type.       */',
    '#include <stddef.h>', '',
]
for s in sorted(syms):
    ret = 'void *' if s.startswith(('glX', 'glu', 'EGL')) else 'long'
    body.append(f'{ret} {s}() {{ return { "NULL" if ret == "void *" else "0" }; }}')

src = os.path.join(stubdir, 'libX11gen.c')
open(src, 'w').write('\n'.join(body) + '\n')
subprocess.run(['gcc', '-shared', '-fPIC', '-o', os.path.join(stubdir, 'libX11.so.6'), src],
               check=True)
print(f'blender_env.sh: built {len(syms)} X11 stubs')
PY
fi

# ANGLE + SwiftShader, the only working GL stack here. Chromium uses this same trio.
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/tmp/vk_swiftshader_icd.json}"
export LD_LIBRARY_PATH="$XSTUBS:$BLENDLIBS:$BLENDER_ENV_ROOT/lib/python3.11/site-packages/bpy/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export LD_PRELOAD="$BLENDLIBS/libgenerated.so"

# --- helper: run a script with Cycles available -----------------------------
blender_run() {
  "$BLENDER_ENV_ROOT/bin/python" "$@"
}

BLENDER_PY="$BLENDER_ENV_ROOT/bin/python"
export BLENDER_PY

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  echo "Blender environment configured."
  echo "  interpreter : $BLENDER_PY"
  echo "  Cycles      : CPU only (EEVEE-Next cannot initialise without desktop GL 4.3)"
  "$BLENDER_PY" - <<'PY'
import bpy, addon_utils
addon_utils.enable('cycles', default_set=True, persistent=True)
print(f"  version     : {bpy.app.version_string}")
print(f"  engines     : {[i.identifier for i in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]}")
PY
fi
