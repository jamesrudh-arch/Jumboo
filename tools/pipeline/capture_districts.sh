#!/usr/bin/env bash
# Capture all six districts through the REAL game scene and the player's own camera.
#
# This exists so the night-grade gate has evidence to measure. It deliberately does not use
# `district_capture.gd`, which loads block GLBs directly under a bright procedural sky and a
# 1.6-energy sun: the codebase already recorded why that is not evidence - it is a lighting rig, not
# the game, and it is how a district of white boxes was once signed off.
#
# `scene_district_capture.gd` instantiates mission.tscn, asks its real DistrictLoader to switch
# district, and photographs the live Camera3D. One process per district, because a SubViewport freezes
# after its first present.
#
#   bash tools/pipeline/capture_districts.sh [outdir]
#   bash tools/pipeline/capture_districts.sh production/runs/run11/evidence/districts_after
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 1
OUTDIR="${1:-/tmp/district_captures}"
mkdir -p "$OUTDIR"
OUTDIR="$(cd "$OUTDIR" && pwd)"

# shellcheck disable=SC1091
. tools/runtime/godot_env.sh

# Do NOT pipe Godot into `grep -q`: grep exits at the first match, closes the pipe, and Godot dies of
# SIGPIPE (141). Under `set -o pipefail` that makes the whole pipeline non-zero and a perfectly good
# capture reports FAIL. Capture to a variable first, then search with a here-string: even piping
# `echo "$out"` to grep -q can give echo SIGPIPE when the output is large.
fail=0
for d in ashfield harbor neon hollows foundry crown; do
  rm -f "$OUTDIR/$d.png"
  out=$(DISTRICT="$d" SHOT_OUT="$OUTDIR/$d.png" \
        "$GODOT_BIN" --headless --rendering-driver vulkan --path "$PWD/game" \
        --script res://tests/scene_district_capture.gd 2>&1)
  rc=$?
  if [ "$rc" -eq 0 ] && grep -Fq "SDCAP saved" <<< "$out" \
      && grep -Fq "SDCAP RESULT PASS district=$d" <<< "$out" \
      && [ -s "$OUTDIR/$d.png" ] \
      && python3 tools/pipeline/validate_capture_png.py "$OUTDIR/$d.png"; then
    echo "CAPTURE ok   $d -> $OUTDIR/$d.png"
  else
    echo "CAPTURE FAIL $d"
    echo "$out" | grep -E "SDCAP|SCRIPT ERROR|Parse Error" | head -4
    fail=1
  fi
done

if [ "$fail" -ne 0 ]; then
  echo "CAPTURE RESULT FAIL (some districts did not render)"
  exit 1
fi
echo "CAPTURE RESULT PASS 6/6 districts -> $OUTDIR"
