#!/usr/bin/env bash
# Idempotent bootstrap for the two applications this project depends on.
#
# Run it before any Blender- or Godot-dependent work:
#     bash tools/pipeline/toolchain_bootstrap.sh
#
# For each tool it: detects an existing valid install, REUSES it, recovers a missing or wrong-version
# one through the route named in tools/pipeline/toolchain_manifest.json, then verifies the version.
# It never silently accepts a different version and it fails honestly when a real external restriction
# stops recovery - naming the capability that is missing, not just "failed".
#
# Exit 0 = both tools usable. Exit 1 = at least one tool could not be recovered; the dependent work
# must not proceed, and the reason is printed.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MANIFEST="$ROOT/tools/pipeline/toolchain_manifest.json"
REQUIRED_BLENDER="5.2.5"
REQUIRED_GODOT_MINOR="4.7.2"
FAIL=0
GODOT_OK=0

say() { printf '%s\n' "$*"; }

# --- Blender -------------------------------------------------------------------------------------
say "== bootstrap: Blender $REQUIRED_BLENDER LTS =="
BLENDER_PROBE="${BLENDER525_PY313:-}"
if [ -z "$BLENDER_PROBE" ]; then
  for cand in "$ROOT/tools/pipeline/../blender525/py313/bin/python3" \
              "${BLENDER525_WORK:-/tmp/b525}/py313/bin/python3" \
              "${BLENDER525_WORK:-/tmp/b525}/py313/bin/python3.13" \
              /tmp/py313inst/bin/python3.13; do
    [ -x "$cand" ] && BLENDER_PROBE="$cand" && break
  done
fi
blender_ok() {
  [ -n "$BLENDER_PROBE" ] && [ -x "$BLENDER_PROBE" ] || return 1
  local site lib ver
  site="${BLENDER525_SITE:-${BLENDER525_WORK:-/tmp/b525}/site}"
  [ -d "$site" ] || site="/tmp/b525/site"
  lib="${BLENDER525_LIBDIR:-${BLENDER525_WORK:-/tmp/b525}/x11-stubs}"
  [ -d "$lib" ] || lib="/tmp/b525/x11-stubs"
  ver=$(LD_LIBRARY_PATH="$lib" PYTHONPATH="$site" "$BLENDER_PROBE" -c \
        'import bpy;print(bpy.app.version_string)' 2>/dev/null | tail -1)
  case "$ver" in
    "$REQUIRED_BLENDER"*) say "   REUSE: Blender $ver at $BLENDER_PROBE (site=$site libs=$lib)"; return 0 ;;
    "") say "   bpy did not import with $BLENDER_PROBE (site=$site libs=$lib)"; return 1 ;;
    *) say "   WRONG VERSION: found '$ver', manifest requires $REQUIRED_BLENDER"
       say "   Refusing to accept a different version."; return 1 ;;
  esac
}

if blender_ok; then
  :
else
  say "   recovering through tools/pipeline/blender525.sh ..."
  if bash "$ROOT/tools/pipeline/blender525.sh" 2>&1 | tail -5; then
    # the provision installs under ${BLENDER525_WORK:-/tmp/b525}
    if [ -x "${BLENDER525_WORK:-/tmp/b525}/py313/bin/python3" ]; then
      BLENDER_PROBE="${BLENDER525_WORK:-/tmp/b525}/py313/bin/python3"
    fi
    if blender_ok; then
      say "   RECOVERED"
    else
      say "   BOOTSTRAP FAIL: Blender $REQUIRED_BLENDER could not be recovered;"
      say "   inspect the output above. Dependent work must not proceed."
      FAIL=1
    fi
  else
    say "   BOOTSTRAP FAIL: the provisioning route errored. A likely external restriction is that"
    say "   pypi.org or codeload.github.com is unreachable from this host; both are required."
    FAIL=1
  fi
fi

# --- Godot ---------------------------------------------------------------------------------------
say "== bootstrap: Godot $REQUIRED_GODOT_MINOR =="
GODOT_FOUND="${GODOT_BIN:-}"
if [ -z "$GODOT_FOUND" ]; then
  GODOT_FOUND="$(command -v godot 2>/dev/null || true)"
fi
if [ -z "$GODOT_FOUND" ] || [ ! -x "$GODOT_FOUND" ]; then
  for cand in /tmp/godot-src-probe/bin/godot.linuxbsd.editor.x86_64 \
              "$HOME/.local/bin/godot" /usr/local/bin/godot; do
    [ -x "$cand" ] && GODOT_FOUND="$cand" && break
  done
fi
if [ -z "$GODOT_FOUND" ]; then
  say "   BOOTSTRAP FAIL: no Godot binary found at GODOT_BIN, on PATH, or at the usual locations."
  say "   This is an external dependency: the binary is not vendored in this repository on purpose."
  say "   Acquire a Godot $REQUIRED_GODOT_MINOR editor binary and set GODOT_BIN, then re-run."
else
  gv="$("$GODOT_FOUND" --version 2>/dev/null | head -1)"
  case "$gv" in
    "$REQUIRED_GODOT_MINOR"|"$REQUIRED_GODOT_MINOR".*|"$REQUIRED_GODOT_MINOR"-*) say "   REUSE: Godot $gv at $GODOT_FOUND"; GODOT_OK=1 ;;
    "") say "   BOOTSTRAP FAIL: $GODOT_FOUND did not report a version (cannot execute)" ;;
    *) say "   WRONG VERSION: found '$gv', manifest requires $REQUIRED_GODOT_MINOR"
       say "   Refusing to accept a different version." ;;
  esac
fi


if [ "$GODOT_OK" -eq 0 ]; then
  say "== attempting Godot $REQUIRED_GODOT_MINOR source recovery =="
  if bash "$ROOT/tools/runtime/build_godot_vulkan.sh"; then
    GODOT_FOUND="${GODOT_SRC:-/tmp/godot-4.7.2-src}/bin/godot.linuxbsd.editor.x86_64"
    GODOT_OK=1
  else
    say "BOOTSTRAP FAIL: Godot recovery failed; see the build log and docs/TOOLCHAIN.md"
    FAIL=1
  fi
fi
if [ "$GODOT_OK" -eq 1 ]; then
  export GODOT_BIN="$GODOT_FOUND"
fi

# --- Preflight -----------------------------------------------------------------------------------
say
say "== bootstrap: mandatory preflight =="
if python3 "$ROOT/tools/pipeline/toolchain_preflight.py" && [ "$FAIL" -eq 0 ]; then
  say "BOOTSTRAP OK: both applications verified; nine preflight results passed"
  exit 0
fi
say "BOOTSTRAP FAIL: preflight did not pass - do not start dependent work"
exit 1
