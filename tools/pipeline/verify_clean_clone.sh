#!/usr/bin/env bash
# Clean-clone toolchain proof (P7). Run from a FRESH checkout of the branch, with no reliance on the
# original working directory, an import cache, stale generated files or hidden local dependencies.
#
#     bash tools/pipeline/verify_clean_clone.sh /path/to/empty/dir
#
# It clones the branch into the given empty directory and then, from inside that clone only:
#   1. records the commit that was cloned
#   2. provisions/verifies Blender 5.2.5 LTS      (tools/pipeline/blender525.sh --check)
#   3. verifies Godot 4.7.2                       (GODOT_BIN must be supplied)
#   4. runs the nine-result preflight
#   5. runs the full gate suite
#   6. verifies the asset manifest
#   7. re-runs the two animation gates on all six characters
#   8. records a CPU-only mutation check that the arms gate still fails on a folded-arm asset
#   9. prints every command, its log path and its exit status
#  10. exits non-zero if any step failed - a clean clone that cannot reproduce the toolchain is a defect
set -uo pipefail

DEST="${1:-}"
[ -z "$DEST" ] && { echo "usage: $0 /path/to/empty/dir"; exit 2; }
[ -d "$DEST" ] && [ -n "$(ls -A "$DEST" 2>/dev/null)" ] && { echo "dest not empty: $DEST"; exit 2; }
mkdir -p "$DEST"

REPO="${JUMBOO_REPO:-https://github.com/jamesrudh-arch/Jumboo.git}"
BRANCH="${JUMBOO_BRANCH:-arena/ebb627c6-jumboo}"
LOGDIR="$DEST/_logs"
mkdir -p "$LOGDIR"
FAIL=0
step() { printf '\n== STEP %s: %s ==\n' "$1" "$2"; }

step 1 "clone $BRANCH"
git clone --quiet --branch "$BRANCH" --single-branch "$REPO" "$DEST/repo" 2>&1 | tee "$LOGDIR/01_clone.log"
cd "$DEST/repo" || { echo "clone failed"; exit 1; }
HEAD=$(git rev-parse HEAD)
echo "CLONE HEAD $HEAD" | tee "$LOGDIR/01_clone.log"

step 2 "Blender 5.2.5 LTS provision check"
bash tools/pipeline/blender525.sh --check 2>&1 | tee "$LOGDIR/02_blender.log" || {
  echo "NOTE: no Blender provision; running the provisioning route"
  bash tools/pipeline/blender525.sh 2>&1 | tee "$LOGDIR/02b_blender_provision.log" || {
    echo "STEP FAIL: Blender 5.2.5 could not be provided"; FAIL=1; }
}

step 3 "Godot 4.7.2"
if [ -z "${GODOT_BIN:-}" ]; then
  echo "STEP FAIL: GODOT_BIN is not set; a Godot 4.7.2 binary must be supplied"
  FAIL=1
else
  "$GODOT_BIN" --version 2>&1 | tee "$LOGDIR/03_godot.log"
fi

step 4 "nine-result preflight"
python3 tools/pipeline/toolchain_preflight.py --json "$LOGDIR/04_preflight.json" \
  2>&1 | tee "$LOGDIR/04_preflight.log" || { echo "STEP FAIL: preflight"; FAIL=1; }

step 5 "full gate suite"
bash tools/verify.sh 2>&1 | tee "$LOGDIR/05_verify.log" | tail -40
grep -q "^GATE: PASS" "$LOGDIR/05_verify.log" || { echo "STEP FAIL: verify.sh"; FAIL=1; }

step 6 "asset manifest"
python3 tools/pipeline/build_asset_manifest.py --verify 2>&1 | tee "$LOGDIR/06_manifest.log" \
  || { echo "STEP FAIL: manifest"; FAIL=1; }

step 7 "arms + ground gates, all six characters"
for c in marcus lila mags nina ruiz theo; do
  for pair in "arms_clearance_check.gd:ARMS" "pelvis_ground_check.gd:PELVIS"; do
    script="${pair%%:*}"; tag="${pair##*:}"
    log="$LOGDIR/07_${c}_${tag}.log"
    if ! CLIP_ASSET="$PWD/game/assets/models/${c}_hero.glb" "$GODOT_BIN" --headless \
      --rendering-driver vulkan --path game --script "res://tests/$script" >"$log" 2>&1; then
      echo "STEP FAIL: $c $tag process failed (see $log)"; FAIL=1
    fi
    if ! grep -q "^$tag RESULT PASS" "$log"; then
      echo "STEP FAIL: $c $tag missing PASS (see $log)"; FAIL=1
    fi
  done
done

step 8 "mutation check: the arms gate still rejects a folded-arm asset"
MUT="$DEST/mutant.glb"
python3 - "$PWD/game/assets/models/marcus_hero.glb" "$MUT" <<'PY' 2>&1 | tee "$LOGDIR/08_mutation.log"
import json, struct, sys
src, dst = sys.argv[1], sys.argv[2]
data = bytearray(open(src, "rb").read())
off, doc, binc = 12, None, None
while off < len(data):
    ln, ty = struct.unpack_from("<II", data, off)
    if ty == 0x4E4F534A:
        doc = json.loads(data[off + 8: off + 8 + ln])
    elif ty == 0x004E4942:
        binc = off + 8
    off += 8 + ln
if doc is None or binc is None:
    raise SystemExit("GLB missing JSON or BIN chunk")
# Fold one clip's arm rotation by 80 degrees about the bone's local axis: a hand that used to hang
# clear now sweeps into the torso. If the gate cannot see this, it is not measuring anything.
n = 0
for a in doc["animations"]:
    if a["name"] != "ual_Sprint_Loop":
        continue
    for ch in a["channels"]:
        if ch["target"]["path"] != "rotation":
            continue
        tgt = doc["nodes"][ch["target"]["node"]].get("name", "")
        if not tgt.endswith("LeftArm") and not tgt.endswith("LeftForeArm"):
            continue
        s = a["samplers"][ch["sampler"]]
        acc = doc["accessors"][s["output"]]
        bv = doc["bufferViews"][acc["bufferView"]]
        base = binc + bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        for k in range(acc["count"]):
            x, y, z, w = struct.unpack_from("<4f", data, base + k * 16)
            # rotate 80 deg about local X then write back
            import math
            a80 = math.radians(80.0) / 2
            qx, qw = math.sin(a80), math.cos(a80)
            nx = w * qx + x * qw
            ny = y * qw + z * qx
            nz = z * qw - y * qx
            nw = w * qw - x * qx
            struct.pack_into("<4f", data, base + k * 16, nx, ny, nz, nw)
        n += 1
if n == 0:
    raise SystemExit("no arm channels mutated")
open(dst, "wb").write(data)
print("MUTATION folded %d arm channels in ual_Sprint_Loop -> %s" % (n, dst))
PY
CLIP_ASSET="$MUT" "$GODOT_BIN" --headless --rendering-driver vulkan --path game \
  --script res://tests/arms_clearance_check.gd > "$LOGDIR/08_mutation_gate.log" 2>&1
if grep -q "^ARMS FAIL ual_.*clearance=" "$LOGDIR/08_mutation_gate.log" && \
   grep -q "^ARMS RESULT FAIL checks=" "$LOGDIR/08_mutation_gate.log"; then
  echo "STEP 8 PASS: the gate rejects the folded-arm mutant"
else
  echo "STEP 8 FAIL: the gate accepted a folded-arm mutant - it is not measuring"; FAIL=1
fi

step 9 "summary"
echo "cloned commit : $HEAD"
echo "logs          : $LOGDIR"
ls -1 "$LOGDIR"
step 10 "verdict"
if [ "$FAIL" -eq 0 ]; then
  echo "CLEAN CLONE TOOLCHAIN PASS"
  exit 0
fi
echo "CLEAN CLONE TOOLCHAIN FAIL"
exit 1
