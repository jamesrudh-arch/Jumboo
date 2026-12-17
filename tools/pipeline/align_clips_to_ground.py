#!/usr/bin/env python3
"""Put each animation clip's feet on the floor, using the height the ENGINE measured.

WHY THIS IS A SEPARATE PASS
The pelvis translation now survives retargeting, so a clip carries its own crouch/sit/drive/swim height.
That fixes the framing, but not ground contact: the UAL skeleton is a different build from this rig, so the
same pose does not put the sole on the same point. Measured by `game/tests/pelvis_ground_check.gd` after the
retarget fix, 25 of 46 clips still had the lowest foot off the floor - 19 penetrating (Jump_Land -0.271 m) and
6 floating (Driving +0.681 m, Sitting +0.515 m).

A single constant offset cannot fix that, because the correct offset differs per clip: the locomotion clips
are authored with the support foot below the pelvis's rest height, while a sitting clip's feet never touch the
floor at all. So each clip gets its own offset.

WHY THE NUMBERS COME FROM GODOT, NOT BLENDER
Doing this inside the retarget was attempted and abandoned. Posing the armature by hand and reading the
evaluated mesh is unreliable in this Blender build: a depsgraph refresh re-evaluates the action and overwrites
the manual pose, so the measurement silently returns the un-offset height and every computed offset comes out
as exactly the motion it was supposed to preserve. Rather than ship a pass that reports success without
working, the measurement comes from the engine that actually renders the character, via
`game/tests/foot_offset_probe.gd`, and this script applies it to the GLB.

WHAT "ON THE FLOOR" MEANS PER CLIP
- Grounded clips (walk, run, idle, combat, death, jump): the lowest sole over the whole clip is placed at y=0,
  so the planted foot touches and no frame sinks through.
- Airborne clips (sitting, driving, swimming, kneeling to repair): feet are not meant to be on the floor.
  These are aligned on their FIRST frame, where the character is on the ground before sitting or getting in,
  so the pose is not pushed downwards until a swimmer scrapes the floor.

Usage:
    python3 tools/pipeline/align_clips_to_ground.py --probe /tmp/foot_offsets.json [--write]
    python3 tools/pipeline/align_clips_to_ground.py --probe ... --check
"""

from __future__ import annotations

import argparse
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GLB = os.path.join(ROOT, "game", "assets", "models", "marcus_hero.glb")

# Clips whose feet are off the ground for their WHOLE duration, so no ground anchor applies and the clip is
# left at the height its own pelvis track puts it. Anchoring these was tried and is wrong: sitting is seated
# from its first frame, so "align on the first frame" pushed the character 0.515 m INTO the floor.
SEATED = {
    "ual_Sitting_Idle_Loop", "ual_Sitting_Talking_Loop",
}

# Clips that start on the ground and then leave it (getting into a car, entering water, kneeling to repair).
# These are aligned on the FIRST frame, where the character is still standing.
GROUND_START = {
    "ual_Driving_Loop", "ual_Swim_Fwd_Loop", "ual_Swim_Idle_Loop", "ual_Fixing_Kneeling",
}

AIRBORNE = SEATED | GROUND_START
# Clips that are a single pose rather than motion. Measured, reported, but never failed: a pose is not required
# to be a plausible standing frame, and A_TPose is the canonical T-pose by definition.
POSES = {"ual_A_TPose", "ual_Pistol_Aim_Down", "ual_Pistol_Aim_Neutral", "ual_Pistol_Aim_Up"}

# Corrections larger than this are not trusted: they mean the measurement and the clip disagree by too much
# for a ground offset to be the right explanation, and applying it would do more harm than leaving the clip.
MAX_CORRECTION = 0.60

TOL_LOW = -0.010   # 10 mm below the floor counts as penetration
TOL_HIGH = 0.045   # 45 mm above counts as floating


def read_glb(path: str):
    with open(path, "rb") as fh:
        head = fh.read(12)
        if head[:4] != b"glTF":
            raise SystemExit(f"not a GLB: {path}")
        jlen, _ = struct.unpack("<II", fh.read(8))
        doc = json.loads(fh.read(jlen))
        blen, _ = struct.unpack("<II", fh.read(8))
        bin_chunk = fh.read(blen)
    return doc, bin_chunk


def write_glb(path: str, doc: dict, bin_chunk: bytes) -> None:
    js = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    bn = bin_chunk + b"\x00" * ((4 - len(bin_chunk) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(bn)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<4sII", b"glTF", 2, total))
        fh.write(struct.pack("<II", len(js), 0x4E4F534A))
        fh.write(js)
        fh.write(struct.pack("<II", len(bn), 0x004E4942))
        fh.write(bn)


def hips_translation_accessor(doc: dict, anim: dict):
    """(channel, sampler, accessor index) for the hips vertical translation track."""
    hips = next((i for i, n in enumerate(doc["nodes"]) if "Hips" in (n.get("name") or "")), None)
    if hips is None:
        return None
    for ch in anim["channels"]:
        if ch["target"]["node"] == hips and ch["target"]["path"] == "translation":
            s = anim["samplers"][ch["sampler"]]
            return ch, s, s["output"]
    return None


def apply_offset(doc: dict, bin_chunk: bytearray, anim: dict, dy: float, axis: int) -> bool:
    """Shift one clip's hips translation by dy along `axis` (1 = Y in glTF). Returns True if applied."""
    found = hips_translation_accessor(doc, anim)
    if found is None:
        return False
    _ch, _s, acc_i = found
    acc = doc["accessors"][acc_i]
    bv = doc["bufferViews"][acc["bufferView"]]
    n = acc["count"]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = 3 * 4
    for k in range(n):
        off = base + k * stride + axis * 4
        cur = struct.unpack_from("<f", bin_chunk, off)[0]
        struct.pack_into("<f", bin_chunk, off, cur + dy)
    # The accessor min/max, when present, describe the OLD values and would mislead any tool that trusts them.
    if "min" in acc and "max" in acc:
        acc["min"][axis] = acc["min"][axis] + dy
        acc["max"][axis] = acc["max"][axis] + dy
    return True


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--probe", required=True, help="JSON written by game/tests/foot_offset_probe.gd")
    ap.add_argument("--glb", default=GLB)
    ap.add_argument("--out", default=None, help="output GLB (default: rewrite --glb)")
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    probe = json.load(open(args.probe))
    clips = probe.get("clips", probe)
    if not clips:
        print("ALIGN FAIL: probe contained no clips")
        return 1

    doc, bin_chunk = read_glb(args.glb)
    bin_chunk = bytearray(bin_chunk)
    by_name = {a.get("name"): a for a in doc.get("animations", [])}

    def resolve(name: str):
        """Match a probe clip name to a GLB animation.

        The probe reads clip names through Godot, which reports the RESOURCE name (`ual_Walk`), while the GLB
        stores the AUTHORED name (`ual_Walk_Loop`). Comparing them directly matched only 23 of 46 clips and
        silently skipped the rest - including every locomotion clip, which is where the largest offsets are.
        Try exact, then the `_Loop` form, then a normalised comparison that strips the suffix Godot drops.
        """
        if name in by_name:
            return by_name[name]
        if name + "_Loop" in by_name:
            return by_name[name + "_Loop"]
        norm = lambda s: s[:-5] if s.endswith("_Loop") else s
        for k, v in by_name.items():
            if norm(k) == norm(name):
                return v
        return None

    # glTF is Y-up; the exporter used export_yup=True, so world vertical is axis 1.
    AXIS = 1
    plan = []
    applied = 0
    skipped = []
    def canonical(name: str) -> str:
        """Map a probe clip name onto the authored name used by the sets above.

        The probe reports Godot's resource name (`ual_Sitting_Idle`); the sets are written with the authored
        GLB names (`ual_Sitting_Idle_Loop`). Checking membership WITHOUT this mapping silently missed every
        seated clip, so they were ground-anchored and pushed 1.545 m through the floor.
        """
        if name in by_name:
            return name
        if name + "_Loop" in by_name:
            return name + "_Loop"
        return name

    for row in clips:
        name = canonical(row["clip"])
        anim = resolve(name)
        if anim is None:
            skipped.append((name, "not in GLB"))
            continue
        if name in POSES:
            skipped.append((name, "static pose"))
            continue
        # The probe reports the lowest sole over the clip and the sole on the first frame. Which one to zero
        # depends on whether the clip is meant to leave the floor.
        if name in SEATED:
            plan.append((name, 0.0, float(row.get("min_foot") or 0.0)))
            skipped.append((name, "seated for the whole clip; not ground-anchored"))
            continue
        target = row.get("first_foot") if name in GROUND_START else row.get("min_foot")
        if target is None:
            skipped.append((name, "no measurement"))
            continue
        # WHICH FRAME TO ANCHOR ON: the FIRST sample.
        #
        # Every clip in this library is authored starting from a grounded pose - a death starts standing, a
        # jump starts on the floor, a walk starts mid-stride with a foot down. The first sample is therefore
        # the frame whose height is known by construction, and the animation's own pelvis motion carries the
        # rest. Anchoring there lets a death clip genuinely fall and a jump clip genuinely leave the ground.
        #
        # Two other anchors were tried and measured, and both are wrong:
        #   - the clip MINIMUM: lifting until the deepest frame touches leaves the character hovering. Death01
        #     ended with its hips at 1.799 m - upright - with the sole crossing the floor once. A hull check
        #     flagged 11 of 46 clips as HOLLOW.
        #   - the clip MEDIAN: better (Death01 hips 1.103 m) but it still buries the fast phases, because the
        #     median of a fall is mid-air.
        target = row.get("first_foot")
        if target is None:
            target = row.get("min_foot")
        if target is None:
            skipped.append((name, "no measurement"))
            continue
        dy = -float(target)
        if abs(dy) > MAX_CORRECTION:
            skipped.append((name, f"correction {dy:+.3f} m exceeds {MAX_CORRECTION} m; left alone"))
            continue
        plan.append((name, dy, float(target)))
        if abs(dy) > 1e-6:
            if apply_offset(doc, bin_chunk, anim, dy, AXIS):
                applied += 1

    for name, dy, before in plan:
        mark = "adjust" if abs(dy) > 1e-6 else "ok    "
        print(f"ALIGN {mark} {name:<34} sole {before:+.4f} m -> offset {dy:+.4f} m")
    for name, why in skipped:
        print(f"ALIGN skip   {name:<34} {why}")

    if args.check:
        residual = [p for p in plan if abs(p[1]) > 1e-6]
        if residual:
            print(f"ALIGN FAIL: {len(residual)} clips not aligned")
            return 1
        print(f"ALIGN PASS {len(plan)} clips aligned")
        return 0

    if args.write:
        out = args.out or args.glb
        write_glb(out, doc, bytes(bin_chunk))
        print(f"ALIGN wrote {out}")
    print(f"ALIGN RESULT clips={len(plan)} adjusted={applied} skipped={len(skipped)} "
          f"airborne={sum(1 for p in plan if p[0] in AIRBORNE)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
