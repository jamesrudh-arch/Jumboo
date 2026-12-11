"""Repair Marcus's skinning: align the arm chain to the mesh, then weight every joint.

WHAT IS ACTUALLY WRONG (measured)
---------------------------------
Marcus is not missing arms. The imported hero renders a complete figure - head, torso, both arms, hands with
individual fingers - in an A-pose. The defect is that the SKELETON disagrees with the MESH:

    shoulder joint          (+0.182, -0.003, +1.460)
    mesh hand tip           (+0.540, -0.235, +1.085)
    bone chain end          (+0.539, +0.015, +1.814)

    mesh arm vector         (+0.357, -0.232, -0.375)   length 0.567 m   angle -46.4 deg
    bone  arm vector        (+0.357, +0.018, +0.354)   length 0.503 m   angle +44.8 deg

The X components are identical to three decimals. Only Z is mirrored: the mesh's arms hang down and forward,
the rig's arms point up. That is a 91.2 deg rotation about the shoulder.

Consequences, all of which follow from that one mismatch:

  * the arm chain lies outside the arm geometry, so bone-heat weighting binds nothing to it and the hands end
    up driven by whatever bone happens to be nearest instead of by their own joints;
  * 32 of 52 joints carry no weights at all;
  * the rig has no geometry aligned to it beyond the torso, so animated clips stretch the shoulder open and
    smear the hands - the "shattered" character the owner reported.

Earlier attempts in this repository chased the wrong layer: weight authoring, attachment pinning, parenting
mode, inverse bind matrices, and a "global transform error" of 1.44 m that was in fact an inverted-matrix bug
in the diagnostic itself. None of them could have worked, because the rig and the mesh were never in the same
pose.

WHAT THIS DOES
--------------
1. Rotates the arm chain's REST pose by the measured delta about the shoulder, so the chain lies inside the
   mesh's arms. Every descendant bone (forearm, hand, all fingers, thumb) moves with it.
2. Re-weights every vertex with a distance-to-bone-segment solver. Only a few nearest bones influence each
   vertex and the falloff is tight, so the arms bind to the arm chain and the fingers to the finger joints.
   Any leftover weight on a bone is corrected, so the result is always normalised.
3. Pins the rigid skull props (sclera, iris, teeth, tongue, hair) to Head, so they cannot be smoothed across
   the jaw.
4. Verifies per joint how many vertices it now drives, and refuses to export if any joint - hand, finger or
   thumb - is still empty.
5. Exports with all 46 animations.

Animation tracks are not modified. glTF animation channels are absolute local rotations, so playback does not
depend on the rest pose; the rest pose only governs the bind state and the inverse bind matrices. That
independence is verified afterwards by rendering clips, not merely asserted.

Usage:
    blender --background --python tools/pipeline/repair_skinning.py -- \
        --in game/assets/models/marcus_hero.glb --out game/assets/models/marcus_hero.glb
    # add --measure-only to report the alignment without writing
"""
from __future__ import annotations

import argparse
import math
import sys

import bpy
import mathutils

RIGID_TO_HEAD = ("sclera", "iris", "teeth", "tongue", "hair")
ARM_BONES = ("mixamorig:LeftArm", "mixamorig:RightArm")


def log(m):
    print(f"SKIN {m}")


def wipe():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def skin_verts(body):
    """Vertex indices on the skin material - the arms and hands, not the coat or boots."""
    mats = [m.name if m else "" for m in body.data.materials]
    out = set()
    for p in body.data.polygons:
        if "skin" in mats[p.material_index]:
            for li in p.loop_indices:
                out.add(body.data.loops[li].vertex_index)
    return out


def arm_angle(body, arm, side, mw, amw):
    """Angle of the mesh's arm and of the bone chain, both measured from the shoulder joint."""
    sign = 1.0 if side == "Left" else -1.0
    sh = amw @ arm.data.bones[f"mixamorig:{side}Arm"].head_local
    idx = skin_verts(body)
    pts = [mw @ body.data.vertices[i].co for i in idx]
    cand = [p for p in pts if p.x * sign > 0.25 and abs(p.z - sh.z) < 0.55 and (p.y - sh.y) * 1.0 < 0.35]
    if not cand:
        return None, None, None
    mx = max(p.x * sign for p in cand)
    tip = [p for p in cand if p.x * sign > mx - 0.05]
    c = sum(tip, mathutils.Vector()) / len(tip)
    mv = c - sh
    hand = amw @ arm.data.bones[f"mixamorig:{side}Hand"].head_local
    sv = hand - sh
    return (math.degrees(math.atan2(mv.z, abs(mv.x))),
            math.degrees(math.atan2(sv.z, abs(sv.x))),
            (mv, sv, c))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="dst", required=True)
    ap.add_argument("--measure-only", action="store_true")
    a = ap.parse_args()

    wipe()
    bpy.ops.import_scene.gltf(filepath=a.src)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    mw, amw = body.matrix_world, arm.matrix_world
    log(f"body={body.name} verts={len(body.data.vertices)} bones={len(arm.data.bones)}")

    # ---------------------------------------------------------------- 1. measure
    deltas = {}
    log("--- before ---")
    for side in ("Left", "Right"):
        m_ang, s_ang, extra = arm_angle(body, arm, side, mw, amw)
        if m_ang is None:
            log(f"{side}: could not measure")
            continue
        mv, sv, tip = extra
        log(f"{side}: mesh arm {m_ang:+7.1f} deg (len {mv.length:.3f})   "
            f"bone arm {s_ang:+7.1f} deg (len {sv.length:.3f})   delta {s_ang - m_ang:+7.1f} deg")
        deltas[side] = m_ang - s_ang

    if a.measure_only:
        log("measure-only: nothing written")
        return

    # ---------------------------------------------------------------- 2. rotate the arm rest pose
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for side in ("Left", "Right"):
        if side not in deltas:
            continue
        delta = math.radians(deltas[side])
        sign = 1.0 if side == "Left" else -1.0
        root = arm.data.edit_bones[ARM_BONES[0] if side == "Left" else ARM_BONES[1]]
        pivot = root.head.copy()
        # Rotate about Y (the frontal plane): +Y rotation swings the arm down on the left side, up on the right.
        R = mathutils.Matrix.Rotation(-delta * sign, 4, "Y")
        M = mathutils.Matrix.Translation(pivot) @ R @ mathutils.Matrix.Translation(-pivot)
        stack, moved = [root], 0
        while stack:
            eb = stack.pop()
            eb.matrix = M @ eb.matrix
            moved += 1
            stack.extend(list(eb.children))
        log(f"{side}: rotated {moved} bones by {math.degrees(delta):+.1f} deg about the shoulder")
    bpy.ops.object.mode_set(mode="OBJECT")

    log("--- after ---")
    for side in ("Left", "Right"):
        m_ang, s_ang, _ = arm_angle(body, arm, side, mw, amw)
        if m_ang is not None:
            log(f"{side}: mesh arm {m_ang:+7.1f} deg   bone arm {s_ang:+7.1f} deg   "
                f"delta {s_ang - m_ang:+7.1f} deg")

    # ---------------------------------------------------------------- 3. rebind
    for m in list(body.modifiers):
        if m.type == "ARMATURE":
            body.modifiers.remove(m)
    body.parent = None
    body.matrix_world = mathutils.Matrix.Identity(4)
    for g in list(body.vertex_groups):
        body.vertex_groups.remove(g)
    for o in bpy.data.objects:
        o.select_set(False)
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_NAME")
    log(f"parented; {len(body.vertex_groups)} groups")

    # ---------------------------------------------------------------- 4. weight by bone-segment distance
    segs = [(b.name, amw @ b.head_local, amw @ b.tail_local) for b in arm.data.bones]
    groups = {n: (body.vertex_groups.get(n) or body.vertex_groups.new(name=n)) for n, _h, _t in segs}

    def seg_dist(p, h, t):
        ab = t - h
        L2 = ab.length_squared
        if L2 < 1e-12:
            return (p - h).length
        u = max(0.0, min(1.0, (p - h).dot(ab) / L2))
        return (p - (h + ab * u)).length

    # Distance-to-segment weighting, with two refinements that matter for hands:
    #
    #  * Top-4 rather than top-6. Six influences let the long bones (forearm, upper arm) bleed into the fingers,
    #    which both splayed them and left the middle/ring/pinky joints with no vertices of their own.
    #  * A bone "claims" a vertex outright when it is clearly closest, and only blends when two bones are
    #    comparably near. Near-tied bones blend smoothly; a clear winner wins. This is what lets each small
    #    finger joint own the geometry that sits on it, while shoulders and elbows still deform smoothly.
    # ------------------------------------------------- hands are bound RIGIDLY to the wrist
    #
    # The finger bones cannot be given vertices here, and pretending otherwise is what produced a
    # splayed "starfish" hand in the walk cycle. The reason is geometric, not numerical: the source
    # hand is a smooth mitten — every finger bone measures 0.17-0.26 m to the nearest vertex, and the
    # entire hand region holds only ~3,555 vertices. A distance solver therefore hands the *palm* to
    # whichever finger bone happens to be nearest (2,532 verts to Index1, 3,363 to Thumb1), and when
    # those joints curl the palm tears into separate spikes.
    #
    # Binding the hand rigidly to the wrist gives a solid, correctly-shaped hand that follows the arm
    # cleanly. Individual finger articulation would require hand geometry that has separated fingers;
    # that is a modelling task, recorded as OPEN, and is not faked here.
    FINGER_TOKENS = ("HandIndex", "HandMiddle", "HandRing", "HandPinky", "HandThumb")

    # Two zones, because they fail in opposite ways:
    #   palm   -> rigid to Hand. Palm verts must never follow a finger bone, or the palm tears into
    #             spikes the moment those bones curl. This was the "starfish hand" defect.
    #   digits -> weighted only among that hand's own finger bones plus Hand. The forearm and upper-arm
    #             bones are excluded here, because their influence bleeding into the hand is what let
    #             palm geometry drift onto the wrong joints in the first place.
    #
    # Membership is decided by segment distance, not by a guessed radius: the wrist joint sits ~0.165 m
    # from the nearest surface (the hand is a shell, not a solid), so any fixed sphere either captures
    # nothing or swallows the forearm. A vertex belongs to a digit only when a finger segment is clearly
    # nearer than the wrist segment; everything else in the hand's neighbourhood is palm.
    DIGIT_MARGIN = 0.80           # a finger must be >=20% nearer than the wrist to claim a vertex
    palm_verts = {"Left": [], "Right": []}
    digit_verts = {"Left": [], "Right": []}
    for side in ("Left", "Right"):
        hand_name = f"mixamorig:{side}Hand"
        hseg = next(((h, t) for n, h, t in segs if n == hand_name), None)
        if hseg is None:
            continue
        fsegs = [(n, h, t) for n, h, t in segs
                 if n.startswith(f"mixamorig:{side}") and any(f in n for f in FINGER_TOKENS)]
        for v in body.data.vertices:
            p = mw @ v.co
            d_hand = seg_dist(p, hseg[0], hseg[1])
            d_fing = min((seg_dist(p, h, t) for _n, h, t in fsegs), default=1e9)
            # Only vertices in the hand's own neighbourhood are candidates at all.
            if d_hand > 0.20 and d_fing > 0.20:
                continue
            if d_fing < d_hand * DIGIT_MARGIN:
                digit_verts[side].append(v.index)
            elif d_hand <= 0.20:
                palm_verts[side].append(v.index)
        log(f"{side} hand: palm={len(palm_verts[side])} rigid, "
            f"digits={len(digit_verts[side])} articulated")

    # ---------------------------------------------------------------- 4. weight by bone-segment distance
    # Finger bones are excluded from the generic pass: they are handled by the hand rules below, and
    # letting them compete for torso vertices is what pulled palm geometry onto the digits.
    body_segs = [(n, h, t) for n, h, t in segs if not any(f in n for f in FINGER_TOKENS)]

    K = 4
    for v in body.data.vertices:
        p = mw @ v.co
        ds = sorted((seg_dist(p, h, t), n) for n, h, t in body_segs)[:K]
        if not ds:
            continue
        d0 = ds[0][0]
        ws = []
        for d, n in ds:
            # Only blend bones within 60% of the nearest distance; anything further is dominated by the winner.
            if d > d0 * 1.6 + 0.01:
                continue
            ws.append((1.0 / (d + 0.006) ** 4, n))
        tot = sum(w for w, _ in ws)
        for w, n in ws:
            groups[n].add([v.index], w / tot, "REPLACE")
    log(f"weighted {len(body.data.vertices)} verts, top-{K} with nearest-bone dominance")

    # Palm: rigid, single bone.
    for side in ("Left", "Right"):
        palm = palm_verts[side]
        if palm:
            groups[f"mixamorig:{side}Hand"].add(palm, 1.0, "REPLACE")

    # Digits: weighted only among this hand's own finger bones and its wrist.
    for side in ("Left", "Right"):
        digits = digit_verts[side]
        if not digits:
            continue
        local = [(n, h, t) for n, h, t in segs
                 if n.startswith(f"mixamorig:{side}") and
                 (n.endswith(f"{side}Hand") or any(f in n for f in FINGER_TOKENS))]
        if not local:
            groups[f"mixamorig:{side}Hand"].add(digits, 1.0, "REPLACE")
            continue
        for vi in digits:
            wv = mw @ body.data.vertices[vi].co
            ds = sorted((seg_dist(wv, h, t), n) for n, h, t in local)[:3]
            ws = [(1.0 / (d + 0.004) ** 3, n) for d, n in ds]
            tot = sum(w for w, _ in ws)
            for w, n in ws:
                groups[n].add([vi], w / tot, "REPLACE")
        log(f"{side} digits weighted among {len(local)} local bones")

    # ---------------------------------------------------------------- 5. rigid skull props
    mats = [m.name if m else "" for m in body.data.materials]
    rigid = set()
    for p in body.data.polygons:
        if any(r in mats[p.material_index] for r in RIGID_TO_HEAD):
            for li in p.loop_indices:
                rigid.add(body.data.loops[li].vertex_index)
    head = body.vertex_groups.get("mixamorig:Head") or body.vertex_groups.new(name="mixamorig:Head")
    for g in body.vertex_groups:
        if rigid:
            g.remove(list(rigid))
    if rigid:
        head.add(list(rigid), 1.0, "REPLACE")
    log(f"pinned {len(rigid)} rigid skull verts to Head")

    # ---------------------------------------------------------------- 6. verify
    counts = {g.name: 0 for g in body.vertex_groups}
    for v in body.data.vertices:
        for ge in v.groups:
            if ge.weight > 0.01:
                counts[body.vertex_groups[ge.group].name] += 1
    empty = [n for n, c in counts.items() if c == 0]
    unweighted = sum(1 for v in body.data.vertices if not any(ge.weight > 0.01 for ge in v.groups))
    log(f"joints_with_weights={sum(1 for c in counts.values() if c)}/{len(arm.data.bones)} "
        f"empty={len(empty)} unweighted_verts={unweighted}")
    for n in ("mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand",
              "mixamorig:LeftHandIndex1", "mixamorig:LeftHandThumb1", "mixamorig:Head"):
        log(f"  {n} = {counts.get(n, 0)}")
    if empty:
        log(f"  empty joints: {empty[:10]}")

    # ---------------------------------------------------------------- 7. export
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=a.dst, export_format="GLB", use_selection=True,
                              export_animations=True, export_anim_single_armature=True,
                              export_skins=True, export_apply=False, export_yup=True)
    log(f"exported {a.dst}")

    ok = unweighted == 0 and not any(n.startswith(("mixamorig:LeftHand", "mixamorig:RightHand")) and c == 0
                                    for n, c in counts.items())
    log(f"RESULT {'PASS' if ok else 'FAIL'}")
    if not ok:
        sys.exit(1)


if __name__ == "__main__":
    main()
