#!/usr/bin/env bash
# Run the LEVERAGE project in a NATIVE Godot binary — no browser, no WebGPU, no emulation.
#
#   tools/lab/godot_headless.sh --factory       import + parse the project, print engine version
#   tools/lab/godot_headless.sh --seconds 55    boot the game, pump frames, run --autotest
#   tools/lab/godot_headless.sh --script X.gd   run an arbitrary script
#
# Why this exists: the project was previously qualified only through a WebGPU-only wasm build in a
# browser, which cannot present a frame in this environment. A Godot binary compiled from source
# here (platform=linuxbsd, x11=no, vulkan=no) runs the real engine natively. It cannot rasterise
# (there is no GL driver) so it runs with the dummy display server; everything except pixels —
# scene tree, GDScript, physics, signals, timers, input actions, resource loading — is the real
# engine executing the real project.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 1

GODOT="${GODOT_BIN:-/tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64}"
if [ ! -x "$GODOT" ]; then
  echo "godot_headless: no engine at $GODOT" >&2
  echo "  build it: cd /tmp/godot-src-probe && PATH=/tmp/shimbin:\$PATH \\" >&2
  echo "            /tmp/audenv/bin/scons platform=linuxbsd target=editor vulkan=no x11=no \\" >&2
  echo "            pulseaudio=no dbus=no speechd=no fontconfig=no alsa=no udev=no -j2" >&2
  exit 2
fi

PROJECT="$(pwd)/game"
MODE="${1:---seconds}"

case "$MODE" in
  --factory|--version)
    "$GODOT" --headless --version 2>&1 | head -3
    ;;
  --import)
    # Force a full resource import so .import sidecars and the .godot cache exist.
    "$GODOT" --headless --path "$PROJECT" --import 2>&1
    ;;
  --script)
    shift
    "$GODOT" --headless --path "$PROJECT" --script "$1" 2>&1
    ;;
  --seconds)
    SECS="${2:-30}"
    shift 2 2>/dev/null || true
    # --quit-after N quits after N frames. At 60 Hz physics that is 60*secs frames.
    FRAMES=$(( SECS * 60 ))
    "$GODOT" --headless --path "$PROJECT" --quit-after "$FRAMES" "$@" 2>&1
    ;;
  *)
    "$GODOT" --headless --path "$PROJECT" "$@" 2>&1
    ;;
esac
