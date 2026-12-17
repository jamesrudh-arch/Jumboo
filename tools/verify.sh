#!/usr/bin/env bash
# LEVERAGE: CINDER CITY - the gate that must pass before any commit claiming progress.
#
# Every check here runs against real artefacts. A check that cannot run reports BLOCKED and fails the
# gate; it is never treated as a pass.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 2
GODOT="${GODOT_BIN:-godot}"
PY="${PYTHON_BIN:-python3}"
FAIL=0
declare -A GATE_RESULTS=()

# Rendering environment for headless runs.
#
# A fresh clone failed the import pass with exit 134 and an X11 crash inside XGetSelectionOwner, even though
# `--headless` was already passed. The cause is not the headless flag: this build still initialises a display
# loader and reaches for XCursor/libX11, and it needs a Vulkan device to be named explicitly. The failure only
# appears on a machine that has not already loaded those, which is why it was invisible on the build machine
# and appeared in a clean clone - the same class of defect as the .import race.
#
# These are defaults, not overrides: anything already set in the environment wins, so a caller that has a
# real GPU or a display can supply its own.
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/tmp/swiftshader/vk_swiftshader_icd.json}"
export LD_LIBRARY_PATH="${LD_LIBRARY_PATH:-/tmp/swiftshader:/tmp/xstub2:/tmp/blendlibs}"

echo "== verification infrastructure: negative controls =="
if ! "$PY" -m unittest discover -s tools/pipeline/tests -p "test_*.py"; then
  echo "GATE FAIL: verification infrastructure negative controls"; FAIL=1
fi

echo "== rejected assets: exact-hash reintroduction =="
if ! "$PY" tools/pipeline/rejection_registry.py; then
  echo "GATE FAIL: rejected asset or invalid rejection registry"; FAIL=1
fi

echo "== governance: the authority copies are unmodified =="
# V1.1 §01 requires a pristine copy with its SHA-256 recorded and the prior version retained; §17
# declares the hashes of the two embedded appendices. This checks both, and it can fail: swapping an
# appendix or flipping one byte in the master turns the gate red (mutation-tested).
if ! "$PY" tools/pipeline/governance_check.py | tail -2; then
  echo "GATE FAIL: a governance authority copy is missing or modified"
  FAIL=1
fi

echo "== canon + narrative data =="
if ! "$PY" tools/pipeline/build_city_data.py --check; then
  echo "GATE FAIL: game/data/city.json does not match class-1 canon"; FAIL=1
fi
echo "== cast: every character is a different person =="
# MPFB ships one albedo per ethnicity+sex+band, so two characters of the same demographic build with
# byte-identical skin unless the tone is set: marcus and theo shipped as the same man's skin, nina and mags
# likewise, and all six shared one iris texture. This gate reads the shipped GLBs and compares the
# identity-bearing materials (skin, hair, eyes). Anatomy that can legitimately be shared - tongue, teeth,
# shoes - is excluded, so the check stays meaningful instead of being tuned out.
if ! "$PY" tools/pipeline/cast_likeness_check.py --check | tail -2; then
  echo "GATE FAIL: two characters share an identity material"; FAIL=1
fi

if ! "$PY" tools/pipeline/build_mission_data.py --check; then
  echo "GATE FAIL: game/data/missions.json has drifted from V10"; FAIL=1
fi

if ! command -v "$GODOT" >/dev/null 2>&1; then
  echo "GATE BLOCKED: no Godot at GODOT_BIN='$GODOT' - runtime checks cannot run"
  exit 1
fi

echo "== import pass: materialise the .import cache before any gate reads it =="
# WHY THIS EXISTS
# `game/.godot/` is generated and never committed, so in a fresh clone the first Godot process has to
# build the whole import cache - 2200 imported resources for this project. Every gate launched before that
# finishes sees `load()` fail on assets that are present and correct.
#
# That is not a theoretical concern: a clean clone of 9705024 failed face_check, asset_import_check,
# district_check, district_tour_check, the M01 playthrough and the whole district night grade on the first
# run, and every one of them PASSED on a second run with no source change. An earlier clone appeared to
# pass because its first gate happened to finish after the import had settled. A gate whose result depends
# on which process won a race is not a gate.
#
# `--import` runs the editor's import pass and exits. It is run unconditionally: on a warm tree it is fast
# and changes nothing, which is cheaper than reasoning about whether it is needed.
timeout 1200 "$GODOT" --headless --rendering-driver vulkan --path game --import >/tmp/godot_import.log 2>&1
IMPORT_RC=$?
if [ $IMPORT_RC -ne 0 ]; then
  echo "GATE FAIL: the Godot import pass exited $IMPORT_RC (see /tmp/godot_import.log)"
  tail -5 /tmp/godot_import.log
  FAIL=1
else
  echo "IMPORT ok: $(ls game/.godot/imported 2>/dev/null | wc -l) imported resources"
fi

run_gd() {
  # Runs one headless harness and fails the gate unless its RESULT line says PASS.
  # The budget is per harness: the 48-mission campaign sweep genuinely needs 580 s because it walks every
  # mission through the real state machine, and a flat 400 s cap made the gate fail on a healthy suite. A
  # timeout is reported as a timeout, never as a pass.
  local script="$1" tag="$2" budget="${3:-400}"
  local out rc
  # The rendering driver must be explicit: this build's headless DisplayServer only registers the Vulkan
  # device when asked for it, and several harnesses step physics or capture through it.
  out=$(timeout "$budget" "$GODOT" --headless --rendering-driver vulkan --path game --script "res://tests/$script" 2>&1)
  rc=$?
  grep -E "^(${tag})" <<< "$out" | tail -6
  # Require the terminal RESULT line specifically. An earlier version matched "${tag} RESULT PASS" anywhere,
  # which a per-check line such as "CAR PASS stops_after_exit" does not satisfy - but a suite that printed
  # both PASS and FAIL lines and never wrote a RESULT line would have slipped through.
  if [ "$rc" -ne 0 ] || ! grep -qE "^${tag} RESULT PASS([[:space:]]|$)" <<< "$out" \
      || grep -qE "^${tag} RESULT (FAIL|BLOCKED)" <<< "$out"; then
    echo "GATE FAIL: $script (exit=$rc)"
    echo "$out" | grep -E 'FAIL|ERROR' | head -8
    FAIL=1
    GATE_RESULTS["$tag"]=FAIL
  else
    GATE_RESULTS["$tag"]=PASS
  fi
}

# The character, face and clip gates are run here, not only by hand. They were missing from this
# script, which is exactly how a character gate that measured nothing stayed "green" for three
# runs while the shipped model had a shattered face and skin punching through the shirt: nothing in
# the verification path ever asked it. Any gate that can fail has to be in the gate.
echo "== runtime: character gate (rig, clips, skin bleed through garments) =="
run_gd character_check.gd CHARACTER 900

echo "== runtime: face gate (expression units, spatial locality) =="
run_gd face_check.gd FACE 600

echo "== runtime: arms do not occupy the torso =="
# Every shot in the opening is a character standing or walking, and three locomotion clips folded the arms
# across the chest - Jog brought a hand 0.025 m from the spine axis, inside the ribcage. No existing gate could
# see it: CLIPS checks a clip is finite and animated, PELVIS checks feet touch the floor, FACE checks shapes.
# The result was a sequence that passed everything and rendered a man with his forearm through his shirt.
run_gd arms_clearance_check.gd ARMS 400

echo "== runtime: all animation clips =="
CLIP_ASSET=res://assets/models/marcus_hero.glb run_gd clip_sweep.gd CLIPS 900

# Every clip's lowest skinned foot against the floor. The clip sweep above answers "does this clip animate";
# this answers "does the character stand on the ground", which is a different defect and the one that shipped:
# the retarget used to drop the pelvis translation, so crouch, sitting, driving and swimming all played at the
# standing bind height and 17 of 46 clips had a foot outside tolerance. Seated, in-water and kneeling clips are
# measured and reported but not failed - see the constants at the top of the test.
CLIP_ASSET=res://assets/models/marcus_hero.glb PELVIS_OUT=/tmp/pelvis_report.json \
  run_gd pelvis_ground_check.gd PELVIS 900

# The other five characters carry the same 46 clips and were ported from Marcus, so they can drift apart from
# him - and did: at one point Theo's Pistol_Idle sat a constant +0.150 m off the floor because a correction
# solved against Marcus's feet was copied onto feet 0.15 m lower. Each is grounded against its own feet now, and
# each is gated here rather than trusted because Marcus passes.
for _who in theo nina lila mags ruiz; do
  # The tag must be the one the harness actually prints. "PELVIS-${_who}" looked more informative and matched
  # nothing, so five healthy runs were reported as GATE FAIL: pelvis_ground_check.gd.
  CLIP_ASSET="res://assets/models/${_who}_hero.glb" PELVIS_OUT="/tmp/pelvis_${_who}.json" \
    run_gd pelvis_ground_check.gd PELVIS 900
done

echo "== runtime: canon data guard =="
run_gd city_data_check.gd CITYDATA

echo "== runtime: V10 mission register =="
run_gd mission_data_check.gd MDC

echo "== runtime: mission state machine, decisions, boss consequences, endings =="
run_gd mission_runtime_check.gd MRT

echo "== runtime: Blender assets import with geometry and skeleton =="
run_gd asset_import_check.gd ASSET

echo "== runtime: Ashfield district + full M01 mission integration =="
run_gd district_check.gd DIST

echo "== runtime: all six districts load with their acts =="
run_gd district_tour_check.gd TOUR

echo "== runtime: the opening title stages the ACTUAL cast, in frame and readable =="
# The title loaded marcus_hero.glb five times and called it the cast. This harness measures each named
# character's head and feet through the real camera and fails if the cast is duplicated, clipped by the
# frame edge, buried behind the wordmark, or floating off the floor.
run_gd title_cast_check.gd TCAST 300

echo "== runtime: the floor is solid in every scene and the player stands on it =="
run_gd ground_collision_check.gd GROUND

echo "== runtime: M01 completes through the PLAYER interaction route + checkpoint round trip =="
run_gd m01_playthrough_check.gd M01

echo "== runtime: prototype vehicle physics, driver gate, entry/exit =="
run_gd vehicle_proto_check.gd CAR

echo "== runtime: all 48 missions play to their decision and close =="
run_gd mission_campaign_check.gd CAMPAIGN 1800

echo "== runtime: the opening cinematic plays its story beats and hands over =="
run_gd opening_check.gd OPENING

echo "== runtime: faces perform speech off 34 morph targets, not a still mask =="
run_gd facial_performance_check.gd FACEPERF

echo "== runtime: the opening is audible - ambience, a looping bed, a voice per line, story SFX =="
run_gd opening_audio_check.gd OPENAU 600

echo "== runtime: the district follows the mission's act =="
run_gd district_swap_check.gd SWAP

echo "== toolchain: Blender 5.2.5 LTS and Godot 4.7.2 (the versions V10 pins) =="
# Nine separate results, each proved by real execution: blender discovery/version/execution,
# godot discovery/version/execution, project import, runtime execution, rendering capability.
# See docs/TOOLCHAIN.md - the BLENDER AND GODOT TOOLCHAIN PRECONDITION. A failure here is never a
# note: a milestone that depends on either application must not be reported complete while this is red.
if [ -n "${BLENDER525_PY313:-}" ]; then
  if ! "$PY" tools/pipeline/toolchain_preflight.py --json /tmp/toolchain_preflight.json; then
    echo "GATE FAIL: toolchain preflight did not pass (see docs/TOOLCHAIN.md)"; FAIL=1
  fi
else
  # Not an error: the provision is a heavy one-off build. Report UNVERIFIED rather than silently passing.
  # The Godot half is still checked because GODOT_BIN is available even when Blender is not provisioned.
  echo "GATE NOTE: BLENDER525_PY313 unset; the Blender half of the toolchain is UNVERIFIED in this run"
  if ! "$PY" tools/pipeline/toolchain_preflight.py --skip-blender \
        --json /tmp/toolchain_preflight.json; then
    echo "GATE FAIL: Godot half of the toolchain did not pass"; FAIL=1
  fi
fi

echo "== provenance: every shipped asset hashed and traced to its generator =="
if ! "$PY" tools/pipeline/build_asset_manifest.py --verify; then
  echo "GATE FAIL: asset manifest drifted - regenerate with tools/pipeline/build_asset_manifest.py"
  FAIL=1
fi

echo "== district night grade: measured from real in-engine captures =="
# Structural gates passed happily while every district read as a silhouette (mean grey 32-41/255) and
# Neon's signage clipped to pure white. Neither is visible in a geometry or texture check, so this gate
# renders the six districts through the real game scene and measures the pixels. It is skipped with a
# loud note when no display-independent capture is possible, never silently passed.
if [ "${SKIP_VIEWPORT_GATE:-0}" = "1" ]; then
  echo "GATE NOTE: district light gate skipped by SKIP_VIEWPORT_GATE=1"
else
  CAP_DIR="${DISTRICT_CAPTURE_DIR:-/tmp/district_captures}"
  if bash tools/pipeline/capture_districts.sh "$CAP_DIR" >/tmp/capture.log 2>&1; then
    tail -2 /tmp/capture.log
    if ! "$PY" tools/pipeline/district_light_gate.py "$CAP_DIR"; then
      echo "GATE FAIL: district night grade outside acceptance (see numbers above)"
      FAIL=1
    fi
  else
    tail -8 /tmp/capture.log
    # A capture failure is a FAILURE, not a note. Rendering works in this environment (proven by the
    # passing captures), so if the districts do not render then the districts are broken. An earlier
    # version downgraded this to a note and the gate printed PASS while five of six districts had not
    # been measured at all. Use SKIP_VIEWPORT_GATE=1 to opt out deliberately, never to hide a failure.
    echo "GATE FAIL: district captures failed - night grade NOT verified"
    FAIL=1
  fi
fi

echo "== device route: Godot -> iOS chain (probed early, per V10.3) =="
bash tools/pipeline/check_ios_route.sh || { echo "GATE FAIL: iOS route probe errored"; FAIL=1; }

echo "== static: no retired implementation artefacts in the game tree =="
# These two formats belonged to the wiped implementation and must never come back. `.tscn` is NOT in this
# list any more: the rebuild legitimately authors its own scenes, which are checked for placement below.
BAD=$(find game -type f \( -name '*.levmsk' -o -name '*.pck' \) \
  -not -path 'game/.godot/*' 2>/dev/null | wc -l)
[ "$BAD" -eq 0 ] || { echo "GATE FAIL: $BAD legacy skin/pack artefacts in game/"; FAIL=1; }

# Every scene must live under game/scenes/, so a stray scene cannot be dropped anywhere in the tree.
STRAY=$(find game -type f -name '*.tscn' -not -path 'game/scenes/*' \
  -not -path 'game/.godot/*' 2>/dev/null | wc -l)
[ "$STRAY" -eq 0 ] || { echo "GATE FAIL: $STRAY scene(s) outside game/scenes/"; FAIL=1; }

# Scan CONTENT only. tests/ is excluded deliberately: the guards have to name the retired districts in
# order to forbid them, and flagging their own prohibition list would be a false positive.
HITS=$(grep -rIl -E 'Hearthline|Glassward|Violet Mile|Low Cross|Breakwater|Foundry Reach' \
  --exclude-dir=tests game/ 2>/dev/null || true)
[ -z "$HITS" ] || { echo "GATE FAIL: retired district name in game content:"; echo "$HITS"; FAIL=1; }

# The narrative spec and the canon must never be inside the Godot project: V10 00A.4 keeps both outside
# the runtime tree so a document cannot be mistaken for game content.
SPECS=$(find game -type f \( -name '*.html' -o -name '*.pdf' \) 2>/dev/null | wc -l)
[ "$SPECS" -eq 0 ] || { echo "GATE FAIL: $SPECS spec document(s) inside game/"; FAIL=1; }

echo "== traceability register is current =="
TRACE_SUITE_FILE=$(mktemp)
{
  printf '{'
  sep=''
  for tag in CITYDATA MDC MRT ASSET DIST TOUR; do
    printf '%s"%s":"%s"' "$sep" "$tag" "${GATE_RESULTS[$tag]:-UNRECORDED}"
    sep=,
  done
  printf '}\n'
} > "$TRACE_SUITE_FILE"
if ! TRACE_GATE_LOG="$TRACE_SUITE_FILE" "$PY" tools/pipeline/build_traceability.py --check; then
  echo "GATE FAIL: docs/TRACEABILITY.md is stale or cites missing evidence"; FAIL=1
fi
rm -f "$TRACE_SUITE_FILE"

echo
if [ "$FAIL" -eq 0 ]; then echo "GATE: PASS"; else echo "GATE: FAIL"; fi
exit "$FAIL"
