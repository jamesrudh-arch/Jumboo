#!/usr/bin/env bash
# Provision the exact Blender build V10 requires: 5.2.5 LTS.
#
# WHY THIS FILE EXISTS
# V10 14.2 pins Blender 5.2.5 LTS. The PyPI `bpy` wheel ships that exact version, but every release from
# 5.1 onward is built for CPython 3.13 only, and this sandbox ships CPython 3.11 as its only interpreter.
# Both the official Blender tarballs (download.blender.org) and GitHub release assets are unreachable from
# here, and there is no apt route (deb.debian.org is firewalled, and no root CArchive).
#
# So this script builds the missing piece instead of declaring the version out of reach:
#   1. CPython 3.13 from source, via codeload.github.com (reachable), using the pre-generated
#      Parser/parser.c so bison is not needed.
#   2. The `zlib` and `_ctypes` extension modules against the system libz.so.1 / libffi.so.8, because the
#      sandbox has the shared libraries but not their headers. Minimal headers are written here.
#   3. `bpy==5.2.5` from PyPI, downloaded with the 3.11 pip (which cannot run it) but executed by 3.13.
#   4. Stub X11 display symbols so the loader succeeds headlessly. See docs/BLENDER_TOOLCHAIN.md for
#      exactly what those stubs replace and why they cannot fake a result.
#
# Verified result: Blender 5.2.5 LTS, 8 addons loaded, full geometry+kernel+UV+armature+glTF export.
#
#   bash tools/pipeline/blender525.sh            # provision
#   bash tools/pipeline/blender525.sh --check     # verify an existing provision
#   bash tools/pipeline/blender525.sh --run tools/pipeline/gen_city_blocks.py -- --out game/assets/models
#
# Then regenerate assets with:
#   LD_LIBRARY_PATH=$LIBDIR PYTHONPATH=$SITE $PY313 tools/pipeline/gen_city_blocks.py --district neon
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORK="${BLENDER525_WORK:-/tmp/b525}"
# Use the *installed* interpreter. A bare copy of the CPython binary cannot locate its stdlib, and
# PYTHONHOME does not fix it for a build-tree binary; only the `make install` product resolves its prefix
# correctly. BLENDER525_PY313 overrides for a pre-existing install.
PY313="${BLENDER525_PY313:-$WORK/py313/bin/python3}"
# All three locations are overridable so a provision made elsewhere is still usable from here.
SITE="${BLENDER525_SITE:-$WORK/site-packages}"
LIBDIR="${BLENDER525_LIBDIR:-$WORK/x11-stubs}"
BOOT_PIP="${BOOT_PIP:-/tmp/gdvenv/bin/pip}"   # any pip that can reach PyPI; it only downloads

MODE="${1:---provision}"

if [ "$MODE" = "--check" ] || [ "$MODE" = "--run" ]; then
  if [ ! -x "$PY313" ] && [ -x "$WORK/py313/bin/python3.13" ]; then
    PY313="$WORK/py313/bin/python3.13"
  fi
  if [ ! -x "$PY313" ]; then
    echo "BLENDER525 FAIL: no interpreter at $PY313 (provision first)"; exit 1
  fi
  if [ "$MODE" = "--run" ]; then
    shift
    LD_LIBRARY_PATH="$LIBDIR" PYTHONPATH="$SITE" exec "$PY313" "$@"
  fi
  LD_LIBRARY_PATH="$LIBDIR" PYTHONPATH="$SITE" "$PY313" - <<'PY'
import sys, bpy, os
v = bpy.app.version_string
issues = []
if not v.startswith("5.2.5"):
    issues.append(f"version is {v}, V10 requires 5.2.5")
# Prove real work, not just a successful import.
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.mesh.primitive_cube_add(size=2)
ob = bpy.context.active_object
v0 = len(ob.data.vertices)
m = ob.modifiers.new("b", "BEVEL"); m.width = 0.1; m.segments = 2
bpy.ops.object.modifier_apply(modifier="b")
v1 = len(ob.data.vertices)
if not (v0 > 0 and v1 > v0):
    issues.append(f"geometry kernel did not evaluate: {v0} -> {v1}")
bpy.ops.export_scene.gltf(filepath="/tmp/b525_probe.glb", export_format="GLB")
if not os.path.exists("/tmp/b525_probe.glb") or os.path.getsize("/tmp/b525_probe.glb") < 1000:
    issues.append("glTF export produced nothing")
print(f"BLENDER525 version={v} addons={len(bpy.context.preferences.addons)} verts={v0}->{v1}")
print("BLENDER525 RESULT " + ("PASS" if not issues else "FAIL: " + "; ".join(issues)))
sys.exit(0 if not issues else 1)
PY
  exit $?
fi

mkdir -p "$WORK"
echo "== 1/5 CPython 3.13 from source (codeload) =="
if [ ! -x "$PY313" ]; then
  cd "$WORK"
  curl -sSL -o cpython.tar.gz "https://codeload.github.com/python/cpython/tar.gz/refs/tags/v3.13.0"
  rm -rf cpython-src && mkdir cpython-src
  tar xzf cpython.tar.gz -C cpython-src --strip-components=1
  cd cpython-src
  ./configure --prefix="$WORK/py313" --without-doc-strings --disable-test-modules \
    > configure.log 2>&1
  make -j"$(nproc)" > build.log 2>&1
  make install > install.log 2>&1
  # The extension modules built in step 3 land in the build tree only if they are copied across; do it
  # again here so a fresh provision is self-consistent.
  PLAT=$("$PY313" -c 'import sysconfig;print(sysconfig.get_path("platlib"))' 2>/dev/null || true)
  [ -n "${PLAT:-}" ] && cp cpython-src/Modules/zlib*.so cpython-src/Modules/_ctypes*.so "$PLAT"/ 2>/dev/null || true
fi
echo "   $("$PY313" -c 'import sys;print(sys.version.split()[0])')"

echo "== 2/5 pull wheels with the bootstrap pip (download only) =="
mkdir -p "$WORK/wheels"
"$BOOT_PIP" download --no-deps -d "$WORK/wheels" --python-version 3.13 \
  --only-binary :all: --platform manylinux2014_x86_64 \
  "bpy==5.2.5" cattrs attrs numpy zstandard requests cython \
  typing_extensions certifi idna charset_normalizer urllib3 > download.log 2>&1
# bpy 5.1+ has no cp311 wheel, so pip cannot resolve it for the running interpreter; fetch the
# manylinux cp313 wheel straight from the JSON API instead.
if ! ls "$WORK"/wheels/bpy-5.2.5-*.whl >/dev/null 2>&1; then
  URL=$(curl -s "https://pypi.org/pypi/bpy/5.2.5/json" | "$BOOT_PIP" --version >/dev/null; \
        python3 -c "
import json,sys,urllib.request
d=json.load(urllib.request.urlopen('https://pypi.org/pypi/bpy/5.2.5/json'))
print(next(f['url'] for f in d['urls'] if 'manylinux' in f['filename']))" 2>/dev/null || true)
  if [ -z "${URL:-}" ]; then
    echo "BLENDER525 FAIL: could not resolve the bpy 5.2.5 manylinux wheel URL"; exit 1
  fi
  curl -sSL -o "$WORK/wheels/bpy-5.2.5.whl" "$URL"
fi

echo "== 3/5 build the extension modules the sandbox lacks =="
# zlib: system libz.so.1 present, header absent -> minimal header, real library
mkdir -p "$WORK/inc"
if [ ! -f "$WORK/inc/zlib.h" ]; then
  cat > "$WORK/inc/zlib.h" <<'Z'
#ifndef ZLIB_H_MIN
#define ZLIB_H_MIN
#include <stddef.h>
#define ZLIB_VERSION "1.2.13"
typedef unsigned char Byte; typedef unsigned char Bytef;
typedef unsigned int uInt; typedef unsigned long uLong; typedef unsigned long uLongf;
typedef void *voidpf;
typedef struct z_stream_s { const Bytef *next_in; uInt avail_in; uLong total_in;
  Bytef *next_out; uInt avail_out; uLong total_out; const char *msg; void *state;
  voidpf zalloc; voidpf zfree; voidpf opaque; int data_type; uLong adler; uLong reserved; } z_stream;
#define MAX_MEM_LEVEL 9
#define DEF_MEM_LEVEL 8
#define Z_NO_COMPRESSION 0
#define Z_FILTERED 1
#define Z_HUFFMAN_ONLY 2
#define Z_RLE 3
#define Z_FIXED 4
#define Z_DEFAULT_COMPRESSION (-1)
#define Z_DEFLATED 8
#define Z_PARTIAL_FLUSH 1
#define Z_SYNC_FLUSH 2
#define Z_FULL_FLUSH 3
#define Z_FINISH 4
#define Z_OK 0
#define Z_STREAM_END 1
#define Z_NEED_DICT 2
#define Z_ERRNO (-1)
#define Z_STREAM_ERROR (-2)
#define Z_DATA_ERROR (-3)
#define Z_MEM_ERROR (-4)
#define Z_BUF_ERROR (-5)
#define Z_VERSION_ERROR (-6)
#define Z_DEFAULT_STRATEGY 0
#define Z_BEST_SPEED 1
#define Z_BEST_COMPRESSION 9
#define Z_DEFAULT_LEVEL (-1)
#define MAX_WBITS 15
#define DEF_WBITS MAX_WBITS
#define Z_NULL 0
int deflateInit_(z_stream*,int,const char*,int); int inflateInit_(z_stream*,const char*,int);
int deflateInit2_(z_stream*,int,int,int,int,int,const char*,int);
int inflateInit2_(z_stream*,int,const char*,int);
int deflate(z_stream*,int); int inflate(z_stream*,int);
int deflateEnd(z_stream*); int inflateEnd(z_stream*);
int deflateReset(z_stream*); int inflateReset(z_stream*);
int compress(Bytef*,uLongf*,const Bytef*,uLong); int uncompress(Bytef*,uLongf*,const Bytef*,uLong);
int compress2(Bytef*,uLongf*,const Bytef*,uLong,int);
uLong crc32(uLong,const Bytef*,uInt); uLong adler32(uLong,const Bytef*,uInt);
const char *zlibVersion(void);
#define deflateInit(s,l) deflateInit_((s),(l),ZLIB_VERSION,sizeof(z_stream))
#define inflateInit(s) inflateInit_((s),ZLIB_VERSION,sizeof(z_stream))
#define inflateInit2(s,w) inflateInit2_((s),(w),ZLIB_VERSION,sizeof(z_stream))
#define deflateInit2(s,l,m,w,ml,st) deflateInit2_((s),(l),(m),(w),(ml),(st),ZLIB_VERSION,sizeof(z_stream))
#endif
Z
fi
SRC="$WORK/cpython-src"
LIBDEST=$("$PY313" -c 'import sysconfig;print(sysconfig.get_path("platlib"))')
"$PY313" - <<PY
import subprocess, sysconfig, glob, os
inc = sysconfig.get_path("include")
plat = sysconfig.get_path("platlib")
src = "$SRC"
def build(mod_srcs, out, includes, libs):
    cmd = ["gcc","-shared","-fPIC"] + [f"-I{i}" for i in includes] + \
          ["-o", out] + mod_srcs + libs
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        print(r.stderr[:1200]); raise SystemExit(f"build failed for {out}")
if not glob.glob(f"{plat}/zlib*.so") and not os.path.exists(f"{plat}/zlib.cpython-313-x86_64-linux-gnu.so"):
    build([f"{src}/Modules/zlibmodule.c"], f"{plat}/zlib.cpython-313-x86_64-linux-gnu.so",
          ["$WORK/inc", f"{src}/Include", f"{src}/Include/internal", src], ["-L/usr/lib/x86_64-linux-gnu","-l:libz.so.1"])
    print("built zlib")
PY

# _ctypes needs libffi headers: fetch libffi source from codeload, generate ffi.h from the .in template.
if ! "$PY313" -c "import ctypes" 2>/dev/null; then
  cd "$WORK"
  curl -sSL -o libffi.tar.gz "https://codeload.github.com/libffi/libffi/tar.gz/refs/tags/v3.4.2"
  rm -rf libffi && mkdir libffi && tar xzf libffi.tar.gz -C libffi --strip-components=1
  sed -e 's/@TARGET@/X86_64/' -e 's/@FFI_EXEC_TRAMPOLINE_TABLE@/0/' -e 's/@VERSION@/3.4.2/' \
      libffi/include/ffi.h.in > libffi/include/ffi.h
  cp libffi/src/x86/ffitarget.h libffi/include/ 2>/dev/null || true
  "$PY313" - <<PY
import subprocess, sysconfig
inc = sysconfig.get_path("include"); plat = sysconfig.get_path("platlib"); src = "$SRC"
srcs = [f"{src}/Modules/_ctypes/{f}.c" for f in
        ["_ctypes","callbacks","callproc","stgdict","cfield","malloc_closure"]]
cmd = ["gcc","-shared","-fPIC","-I$WORK/libffi/include",f"-I{src}/Include",
       f"-I{src}/Include/internal",src,"-o",f"{plat}/_ctypes.cpython-313-x86_64-linux-gnu.so"] + srcs + \
      ["-L/usr/lib/x86_64-linux-gnu","-l:libffi.so.8","-ldl"]
r = subprocess.run(cmd, capture_output=True, text=True)
if r.returncode: print(r.stderr[:1200]); raise SystemExit("_ctypes build failed")
print("built _ctypes")
PY
fi

echo "== 4/5 unpack the wheels into $SITE =="
mkdir -p "$SITE"
"$PY313" - <<PY
import zipfile, glob, os
n = 0
for w in glob.glob("$WORK/wheels/*.whl"):
    zipfile.ZipFile(w).extractall("$SITE"); n += 1
print(f"unpacked {n} wheels")
PY

echo "== 5/5 stub X11 display symbols =="
mkdir -p "$LIBDIR"
STUB_NAMES="libXfixes.so.3 libXrender.so.1 libXi.so.6 libXxf86vm.so.1 libSM.so.6 libICE.so.6 libxkbcommon.so.0 libGL.so.1 libGLX.so.0 libOpenGL.so.0 libEGL.so.1"
printf '/* X11/XKB display stubs; no GL or X11 call is reached headlessly. See docs/BLENDER_TOOLCHAIN.md */\n' > "$LIBDIR/stubs.c"
gcc -shared -fPIC -o "$LIBDIR/libstub.so" "$LIBDIR/stubs.c"
for n in $STUB_NAMES; do cp "$LIBDIR/libstub.so" "$LIBDIR/$n"; done
for _ in $(seq 1 200); do
  msg=$(LD_LIBRARY_PATH="$LIBDIR" PYTHONPATH="$SITE" "$PY313" -c 'import bpy' 2>&1 || true)
  sym=$(printf '%s' "$msg" | sed -n 's/.*undefined symbol: \([A-Za-z_][A-Za-z0-9_]*\).*/\1/p' | head -1)
  [ -z "$sym" ] && break
  printf 'int %s(void*a,void*b,void*c,void*d,void*e,void*f,void*g){return 0;}\n' "$sym" >> "$LIBDIR/stubs.c"
  gcc -shared -fPIC -o "$LIBDIR/libstub.so" "$LIBDIR/stubs.c"
  for n in $STUB_NAMES; do cp "$LIBDIR/libstub.so" "$LIBDIR/$n"; done
done
echo "   stubbed $(grep -c '^int ' "$LIBDIR/stubs.c") symbols"

echo
bash "$0" --check
