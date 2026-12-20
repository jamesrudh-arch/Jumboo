#!/usr/bin/env bash
# Build a headless-capable editor from the official Godot 4.7.2 stable source tag.
# This is an explicit alternative to the official prebuilt release bootstrap.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS="$ROOT/.tools"
SRC_ROOT="$TOOLS/godot-4.7.2-source"
SRC="$SRC_ROOT/godot-4.7.2-stable"
ARCHIVE="$TOOLS/godot-4.7.2-stable-source.zip"
SOURCE_SHA256='f0c95e750cb5f2a75c9ba54103722b241b185c4ea92c15d914575da95a1b3cf0'
OUT="$TOOLS/godot-4.7.2/Godot_v4.7.2-stable_linux.x86_64"
BUILD_JOBS="${GODOT_BUILD_JOBS:-2}"
[[ "$BUILD_JOBS" =~ ^[1-9][0-9]*$ ]] || { echo 'GODOT_BUILD_JOBS must be a positive integer.' >&2; exit 1; }

[[ "$(uname -m)" == x86_64 ]] || { echo 'This source-build helper currently supports Linux x86_64 only.' >&2; exit 1; }
for dep in python3 curl unzip sha256sum; do command -v "$dep" >/dev/null || { echo "Missing prerequisite: $dep" >&2; exit 1; }; done
mkdir -p "$TOOLS"
if [[ ! -f "$ARCHIVE" ]]; then
  curl --fail --silent --show-error --location \
    'https://codeload.github.com/godotengine/godot/zip/refs/tags/4.7.2-stable' -o "$ARCHIVE"
fi
actual_source_sha="$(sha256sum "$ARCHIVE" | awk '{print $1}')"
if [[ "$actual_source_sha" != "$SOURCE_SHA256" ]]; then
  echo "Godot source archive SHA-256 mismatch: expected $SOURCE_SHA256, got $actual_source_sha" >&2
  exit 1
fi
if [[ ! -f "$SRC/version.py" ]]; then
  mkdir -p "$SRC_ROOT"
  unzip -q -o "$ARCHIVE" -d "$SRC_ROOT"
fi
python3 - "$SRC/version.py" <<'PY'
import runpy, sys
v = runpy.run_path(sys.argv[1])
if (v.get("major"), v.get("minor"), v.get("patch"), v.get("status")) != (4, 7, 2, "stable"):
    raise SystemExit("Source version.py is not Godot 4.7.2 stable")
PY
if [[ ! -x "$TOOLS/build-venv/bin/scons" ]]; then
  python3 -m venv "$TOOLS/build-venv"
  "$TOOLS/build-venv/bin/pip" install 'scons==4.11.1'
fi
command -v pkg-config >/dev/null || { echo 'pkg-config is required by Godot SCons configuration.' >&2; exit 1; }
(
  cd "$SRC"
  "$TOOLS/build-venv/bin/scons" platform=linuxbsd target=editor "-j$BUILD_JOBS" \
    use_llvm=no vulkan=no opengl3=no use_wayland=no accesskit=no
)
mkdir -p "$(dirname "$OUT")"
cp "$SRC/bin/godot.linuxbsd.editor.x86_64" "$OUT"
chmod +x "$OUT"
version="$("$OUT" --version)"
[[ "$version" == '4.7.2.stable.custom_build' ]] || {
  echo "Unexpected source-build version: $version" >&2
  exit 1
}
printf '%s\n' "$OUT"
