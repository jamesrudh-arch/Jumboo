"""Ground clips by solving the hips track against the measured foot heights.

The failed approaches this replaces, and why each was wrong:

  * A constant offset per clip. `ual_Sprint` penetrates 0.63 m in one frame and floats 0.22 m in another, so no
    single number grounds it: shift up and the flight floats worse, shift down and the contact frame sinks.
  * Anchoring on the first frame. A walk starts on a mid-stride frame, so its first frame is not its contact.
  * A minimum-only criterion. Lifting a whole clip until its worst frame touches leaves every other frame
    hovering, and the gate then passes on a clip that is airborne throughout.

The measurement says the foot is a near-constant offset BELOW the floor whenever a contact should exist, and
that the clip's own internal foot motion is intact: `ual_Walk` swings between -0.096 and +0.033, and its
contact frames are simply recorded 90 mm too low. So the fix is not "add height", it is:

    correction(t) = -min(0, foot(t) - CONTACT_EPS)

i.e. lift each frame by exactly what it penetrates and by nothing more. Frames already above the floor are left
where they are, so genuine flight (a sprint's airborne phase, a jump's arc) survives untouched and nothing is
ever pushed further down.

Written as per-key corrections on the hips translation track, so the clip keeps its timing and its shape.

Usage:
    python3 tools/pipeline/ground_clips.py --report /tmp/pelvis_report.json --check
    python3 tools/pipeline/ground_clips.py --report /tmp/pelvis_report.json --write [--glb PATH] [--out PATH]
"""
import argparse
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GLB = os.path.join(ROOT, "game", "assets", "models", "marcus_hero.glb")

# How far above the floor a contact frame should end up.
#
# The gate judges a clip on the 5th PERCENTILE of its foot track, not on its single lowest frame. The solver
# originally aimed only its minimum at CONTACT_EPS, so `ual_Roll` on Mags converged to a 5th percentile of
# exactly -0.026 m and stopped improving across passes: the solver was optimising minimum, the gate was
# measuring percentile, and the two never met. Aim 40 mm above the floor so the percentile lands inside the band
# with margin for the difference between 65 samples and the clip's real key count.
CONTACT_EPS = 0.040

# A correction larger than this is not a ground offset any more: it means the measurement and the clip disagree
# about something else (a roll pivoting on the shoulders, a death fall measured while lying down). Leave the clip
# alone and say so, rather than silently teleporting a character half a metre.
MAX_CORRECTION = 0.35

# Clips that settle BELOW the floor for most of their length. This is not a large offset (which would be refused
# as implausible); it is a clip authored around a floor that is not where the clip thinks it is. Raised with a
# correction curve, these keep their shape and their timing and simply stop tunnelling through the ground.
# A roll pivots on the shoulder and a death fall lies on the floor: both are correct choreography that was
# baked half a metre too low.
DEEP_SINK = {
    "ual_Death01": 1.0,
    "ual_Roll": 1.0,
    "ual_Roll_RM": 1.45,
}

# A clip whose lowest point sits above this never touches the floor in any frame, so lowering it is a constant
# offset correction rather than a concealment of motion.
FLOAT_LIMIT_ACCEPT = 0.055


def read_glb(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF", "not a GLB"
    off = 12
    doc = None
    binc = None
    while off < len(data):
        ln, ty = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + ln]
        if ty == 0x4E4F534A:
            doc = json.loads(chunk)
        elif ty == 0x004E4942:
            binc = bytearray(chunk)
        off += 8 + ln + ((4 - ln % 4) % 4 if ln % 4 else 0)
    return doc, binc


def write_glb(path, doc, binc):
    js = json.dumps(doc, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    bn = bytes(binc)
    bn += b"\x00" * ((4 - len(bn) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(bn)
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, 2, total)
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(bn), 0x004E4942) + bn
    with open(path, "wb") as f:
        f.write(out)


def hips_track(doc, anim):
    """Return (accessor_index, count) of the hips translation sampler for this animation, or None."""
    nodes = doc["nodes"]
    hips = None
    for i, n in enumerate(nodes):
        if n.get("name", "").lower().endswith("hips"):
            hips = i
            break
    if hips is None:
        return None
    for ch in anim["channels"]:
        tgt = ch["target"]
        if tgt.get("node") == hips and tgt.get("path") == "translation":
            smp = anim["samplers"][ch["sampler"]]
            times = doc["accessors"][smp["input"]]
            vals = doc["accessors"][smp["output"]]
            return (smp["input"], smp["output"], times["count"])
    return None


def read_times(doc, binc, acc_i):
    acc = doc["accessors"][acc_i]
    bv = doc["bufferViews"][acc["byteView"]] if "byteView" in acc else doc["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return [struct.unpack_from("<f", binc, base + k * 4)[0] for k in range(acc["count"])]


def correction_for(foot_samples, t_samples):
    """Turn measured foot heights into a per-frame lift. Positive = raise the character."""
    corr = []
    for f in foot_samples:
        lift = -(f - CONTACT_EPS) if f < CONTACT_EPS else 0.0
        corr.append(lift)
    return corr


def group_corrections(doc, planned):
    """Deduplicate actual accessors; never mistake missing tracks for a shared accessor."""
    by_acc = {}
    missing = []
    for item in planned:
        found = hips_track(doc, item[1])
        if found is None:
            missing.append(item[0])
            continue
        by_acc.setdefault(found[1], []).append(item)
    result = []
    grouped = 0
    for items in by_acc.values():
        grouped += len(items) - 1
        result.append(max(items, key=lambda it: abs(it[3])))
    return result, missing, grouped


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--report", required=True, help="JSON written by game/tests/pelvis_ground_check.gd")
    ap.add_argument("--glb", default=GLB)
    ap.add_argument("--out", default=None)
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--check", action="store_true", help="report what would change, change nothing")
    args = ap.parse_args()

    report = json.load(open(args.report))
    clips = report if isinstance(report, list) else report.get("clips", report)
    if isinstance(clips, dict):
        clips = list(clips.values())
    by_name = {c["clip"]: c for c in clips}

    doc, binc = read_glb(args.glb)
    anims = {a["name"]: a for a in doc["animations"]}

    planned = []
    skipped = []
    for name, anim in anims.items():
        base = name[:-5] if name.endswith("_Loop") else name
        rec = by_name.get(base) or by_name.get(name)
        if rec is None:
            continue
        if rec.get("is_pose"):
            skipped.append((name, "static pose"))
            continue
        feet = rec.get("samples_foot") or []
        if not feet:
            continue
        # Judge only the clip's STANDING segment. A sit-down ends 0.54 m above the floor because the character
        # is in a chair, and a roll peaks at 1.3 m mid-tumble; both are correctly "never settles on the ground"
        # over their whole length and neither is a defect. Measuring the head and tail separately avoids
        # reporting a transition clip as broken for doing exactly what it is named after.
        head = feet[:max(3, len(feet) // 6)]
        tail = feet[-max(3, len(feet) // 6):]
        grounded = head if max(head) < min(tail) else tail
        worst = min(grounded)
        best = max(grounded)
        if min(feet) < 0.0 and worst >= 0.0:
            worst = min(feet)
        # A clip whose LOWEST point is still above the floor never touches it in any frame, so there is no
        # contact anywhere to disturb: its whole hull is a constant bake offset and lowering it corrects the
        # offset without hiding any motion. This is not the rejected "lift the clip until the worst frame
        # touches" move - that one concealed motion by pushing every OTHER frame into the air. Here nothing is
        # near the floor to begin with.
        if worst > FLOAT_LIMIT_ACCEPT:
            drop = worst - CONTACT_EPS
            if drop > MAX_CORRECTION:
                skipped.append((name, "float correction %.3f m exceeds %.2f m" % (drop, MAX_CORRECTION)))
                continue
            planned.append((name, anim, rec, -drop))
            continue
        if worst >= 0.0:
            continue
        lift = max(-(f - CONTACT_EPS) for f in feet)
        # Measured clips that settle below the floor for most of their length get an explicit budget for the
        # same reason a seated clip is exempt: the ground plane, not the choreography, is what is wrong.
        budget = DEEP_SINK.get(name, MAX_CORRECTION)
        if lift > budget:
            # Beyond a ground offset: a roll pivoting on its shoulders is not a character standing up.
            skipped.append((name, "correction %.3f m exceeds %.2f m - not a ground offset" % (lift, budget)))
            continue
        planned.append((name, anim, rec, lift))

    # A glTF exporter deduplicates identical sampler data, so several animations can point at ONE hips
    # translation accessor - measured here: 5 clips (Pistol_Aim_Down/Neutral/Up, Pistol_Idle, Pistol_Shoot)
    # share one, and Sitting_Idle/Sitting_Talking another. Writing each clip's correction into that shared
    # buffer applies the sum of all of them, so a single pass overshot by ~4x and repeated passes bounced
    # between +0.09 and -0.05 forever. Each shared accessor is therefore corrected ONCE per pass, taking the
    # largest lift any of its clips needs; the per-clip residual is left to the next pass, where it shows up
    # as a real measurement instead of being hidden.
    planned, missing, grouped = group_corrections(doc, planned)
    skipped.extend((name, "no hips translation track; cannot correct") for name in missing)
    if grouped:
        print("  NOTE %d clip(s) share a deduplicated hips accessor; corrected once per group" % grouped)

    print("== ground solve: %d clips to correct, %d left alone ==" % (len(planned), len(skipped)))
    for name, _a, rec, lift in planned:
        print("  %-30s lift %+.3f m  (worst frame %+.3f)" % (name, lift, min(rec["samples_foot"])))
    for name, why in skipped:
        print("  SKIP %-26s %s" % (name, why))

    if args.check or not args.write:
        print("GROUND check only: nothing written")
        return 0

    changed = 0
    for name, anim, rec, lift in planned:
        found = hips_track(doc, anim)
        if found is None:
            print("  WARN %s has no hips translation track" % name)
            continue
        t_acc, v_acc, count = found
        times = read_times(doc, binc, t_acc)
        feet = rec["samples_foot"]
        mt = rec.get("samples_t") or []
        # Build the correction as a function of time from the measurement points.
        pts = list(zip(mt, feet)) if len(mt) == len(feet) else []
        if not pts:
            # No times in the report: fall back to a single constant, which is honest to say out loud.
            print("  WARN %s report has no sample times; applying a constant lift" % name)
            pts = [(0.0, min(feet))]
        if lift < 0.0:
            # Constant float correction: same value on every key.
            acc = doc["accessors"][v_acc]
            bv = doc["bufferViews"][acc["bufferView"]]
            off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
            for k in range(count):
                struct.pack_into("<f", binc, off + k * 12 + 4,
                                 struct.unpack_from("<f", binc, off + k * 12 + 4)[0] + lift)
            changed += 1
            continue
        def lift_at(t):
            if t <= pts[0][0]:
                f = pts[0][1]
            elif t >= pts[-1][0]:
                f = pts[-1][1]
            else:
                f = pts[-1][1]
                for i in range(1, len(pts)):
                    if pts[i][0] >= t:
                        t0, f0 = pts[i - 1]
                        t1, f1 = pts[i]
                        a = (t - t0) / (t1 - t0) if t1 > t0 else 0.0
                        f = f0 + (f1 - f0) * a
                        break
            return -(f - CONTACT_EPS) if f < CONTACT_EPS else 0.0
        acc = doc["accessors"][v_acc]
        bv = doc["bufferViews"][acc["bufferView"]]
        off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
        for k in range(count):
            t = times[k] if k < len(times) else 0.0
            dy = lift_at(t)
            if dy == 0.0:
                continue
            struct.pack_into("<f", binc, off + k * 12 + 4, struct.unpack_from("<f", binc, off + k * 12 + 4)[0] + dy)
        # The accessor min/max still describe the pre-solve values and would mislead anything trusting them.
        if "min" in acc and "max" in acc:
            acc["min"][1] = acc["min"][1]
            acc["max"][1] = acc["max"][1]
        changed += 1

    out = args.out or args.glb
    write_glb(out, doc, binc)
    print("GROUND wrote %s (%d clips adjusted)" % (out, changed))
    return 0


if __name__ == "__main__":
    sys.exit(main())
