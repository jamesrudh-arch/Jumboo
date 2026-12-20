#!/bin/bash
# Build the Godot 4.7.2 editor binary this project's runtime gates need, from a clean machine.
#
# WHY THIS FILE EXISTS
# V10 pins Godot 4.7.2 stable. The stock headless DisplayServer hardcodes the dummy rasterizer, so
# `--headless` can never render: every offscreen capture comes back empty. That is not a limitation of
# Godot, it is two specific lines of policy in the headless display server, and
# `tools/runtime/godot-headless-vulkan.patch` changes them. This script fetches 4.7.2-stable, applies the
# patch, and builds.
#
# The previous version of this file started with `cd /tmp/godot-src-probe`, so it only worked if someone
# had already done the hard part by hand. After this sandbox was reset the source tree was gone and the
# script failed at line 2. It now provisions end to end.
#
#   bash tools/runtime/build_godot_vulkan.sh              # fetch (if needed), patch, build
#   bash tools/runtime/build_godot_vulkan.sh --resume     # just re-run scons (incremental)
#
# Sizing notes learned the hard way: the build needs ~4 GB of disk and takes ~35 min on 2 cores. Scons is
# incremental, so a build killed by a harness timeout resumes in minutes; deleting the object tree throws
# that away. The build is also fragile on a full disk - check with `df -h /` first.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SRC="${GODOT_SRC:-/tmp/godot-4.7.2-src}"
TAG="${GODOT_TAG:-4.7.2-stable}"
SCONS="${SCONS:-$(command -v scons || true)}"
[ -n "$SCONS" ] || [ ! -x /tmp/gdvenv/bin/scons ] || SCONS=/tmp/gdvenv/bin/scons
BIN="$SRC/bin/godot.linuxbsd.editor.x86_64"
MODE="${1:-}"

if [ ! -d "$SRC" ] || [ ! -f "$SRC/SConstruct" ]; then
  echo "== fetching Godot $TAG into $SRC =="
  if [ -e "$SRC" ] && [ -n "$(ls -A "$SRC" 2>/dev/null)" ]; then
    echo "BUILD FAIL: source directory exists but is not a Godot source tree: $SRC"; exit 1
  fi
  mkdir -p "$SRC"
  curl -sSL --max-time 900 -o /tmp/godot-src.tar.gz \
    "https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/$TAG" || {
      echo "BUILD FAIL: could not download $TAG"; exit 1; }
  tar xzf /tmp/godot-src.tar.gz -C "$SRC" --strip-components=1 || {
      echo "BUILD FAIL: could not extract"; exit 1; }
  rm -f /tmp/godot-src.tar.gz
fi

if ! grep -qx "major = 4" "$SRC/version.py" || ! grep -qx "minor = 7" "$SRC/version.py" || ! grep -qx "patch = 2" "$SRC/version.py"; then
  echo "BUILD FAIL: $SRC does not contain Godot 4.7.2 source; choose a clean GODOT_SRC."; exit 1
fi

# Patch detection is a CONTENT check, not a dry-run guess.
#
# `patch --dry-run -R` looked like the obvious idempotency test, but it is unreliable on an
# already-patched file: GNU patch reports "Reversed (or previously applied) patch detected" and then,
# under `-f`, can apply the patch anyway and leave `.rej` files behind. A build that "succeeded" while
# the source was half-patched is exactly the class of silent failure this project treats as a blocker.
# Grepping for the marker the patch itself introduces has no such ambiguity.
MARKER="Arena patch:"
if grep -q "$MARKER" "$SRC/servers/display/display_server_headless.cpp" 2>/dev/null; then
  echo "== patch already applied to $SRC =="
  if [ -n "$(find "$SRC/servers/display" -name '*.rej' -print -quit)" ]; then
    echo "BUILD FAIL: .rej files present in $SRC/servers/display - the tree is half-patched."
    echo "   Remove the tree and re-run; do not build on it."
    exit 1
  fi
else
  if patch -p1 --dry-run -s -f -d "$SRC" < "$ROOT/tools/runtime/godot-headless-vulkan.patch" >/dev/null 2>&1; then
    patch -p1 -s -d "$SRC" < "$ROOT/tools/runtime/godot-headless-vulkan.patch" >/dev/null && \
      echo "== patch applied =="
    grep -q "$MARKER" "$SRC/servers/display/display_server_headless.cpp" || {
      echo "BUILD FAIL: patch reported success but the marker is absent - refusing to build."; exit 1; }
  else
    echo "BUILD FAIL: godot-headless-vulkan.patch does not apply to $TAG."
    echo "The patch is version-specific. Re-derive it against the pinned tag rather than forcing it."
    exit 1
  fi
fi

if [ -x "$BIN" ] && [ "$MODE" != "--force" ]; then
  echo "== binary present: $BIN =="
  ver="$("$BIN" --version 2>/dev/null | head -1)"
  case "$ver" in 4.7.2|4.7.2.*|4.7.2-*) echo "$ver" ;;
    *) echo "BUILD FAIL: existing binary reports wrong version: $ver"; exit 1 ;; esac
  echo "   (use --force to rebuild anyway)"
  exit 0
fi

if [ -z "$SCONS" ] || [ ! -x "$SCONS" ]; then
  echo "BUILD FAIL: scons is missing; install SCons, then set SCONS to its executable."; exit 1
fi

echo "== scons build =="
cd "$SRC" || exit 1
export PATH="/tmp/pcbin:/tmp/gdvenv/bin:/tmp/shimbin:$PATH"
export PKG_CONFIG_PATH="${PKG_CONFIG_PATH:-/tmp/zlib-prefix/lib/pkgconfig:/tmp/expat-prefix/lib/pkgconfig:/tmp/drm-prefix/lib/pkgconfig}"
"$SCONS" -j"${GODOT_BUILD_JOBS:-2}" platform=linuxbsd target=editor arch=x86_64 \
  vulkan=yes opengl3=yes x11=yes wayland=no \
  use_volk=yes use_sowrap=yes \
  dbus=no fontconfig=no udev=no pulseaudio=no alsa=no \
  use_static_cpp=yes lto=none \
  production=no deprecated=no accesskit=no \
  > /tmp/godot_rebuild.log 2>&1
rc=$?
if [ $rc -ne 0 ]; then
  echo "BUILD FAIL (scons exit $rc) - last errors:"
  grep -iE "error:|fatal" /tmp/godot_rebuild.log | head -10
  echo "   full log: /tmp/godot_rebuild.log"
  exit $rc
fi
ver="$("$BIN" --version 2>/dev/null | head -1)"
case "$ver" in 4.7.2|4.7.2.*|4.7.2-*) echo "BUILD ok: $ver" ;;
  *) echo "BUILD FAIL: produced unexpected version: $ver"; exit 1 ;; esac
