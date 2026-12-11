#!/usr/bin/env python3
"""Merge rebuilt limbs into Marcus's production mesh and weight only the new geometry.

The rule this tool follows: **existing weights are never touched.**

Marcus's torso, legs, head and clothing already deform correctly with 20,000+ vertices weighted over
several sessions of work. Re-weighting the whole mesh to add limbs would risk all of that. So this
tool appends the new vertices, gives *only those* vertex groups, and leaves every pre-existing vertex
group entry exactly as it found it.

Weighting the new limbs
-----------------------
The new geometry wraps real bones, so distance-to-bone-segment weighting is correct here - unlike the
original hand problem, where the nearest bone was 0.16-0.28 m away from any vertex. Measured after
this build, the nearest limb vertex to each finger joint is a few milimetres.

Two details that matter:

  * Blending is limited to the *arm chain* for limb vertices. Letting torso bones compete would pull
    shoulder vertices inward and tear the join.
  * A small blend width at joints (elbow, wrist, finger joints) keeps the limb from creasing like a
    hinge; away from joints each vertex is nearly rigid to its own bone.

Usage:
    "$BLENDER_PY" tools/pipeline/merge_limbs.py \
        --body game/assets/models/marcus_hero.glb \
        --limbs /tmp/hands12.obj \
        --out /tmp/marcus_limbs.glb \
        --report /tmp/merge_report.json
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

# Bone chains the new limb vertices may be weighted to. Torso bones are deliberately excluded: the
# shoulder join is handled by the deltoid overlap, not by letting Spine influence arm vertices.
ARM_CHAINS = {
    "Left": ["LeftShoulder", "LeftArm", "LeftForeArm", "LeftHand"],
    "Right": ["RightShoulder", "RightArm", "RightForeArm", "RightHand"],
}
FINGER_NAMES = ["Thumb", "Index", "Middle", "Ring", "Pinky"]


def log(m):
    print("MERGE " + m)


def seg_dist(p, h, t):
    ab = t - h
    L2 = ab.length_squared
    if L2 < 1e-12:
        return (p - h).length
    u = max(0.0, min(1.0, (p - h).dot(ab) / L2))
    return (p - (h + ab * u)).length


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--body", default="game/assets/models/marcus_hero.glb")
    ap.add_argument("--limbs", default="/tmp/hands12.obj")
    ap.add_argument("--out", default="/tmp/marcus_limbs.glb")
    ap.add_argument("--report", default="/tmp/merge_report.json")
    args = ap.parse_args(argv[1:])

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.body))
    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    if not armatures:
        log("FAIL no armature in %s" % args.body)
        return 1
    armature = armatures[0]
    body = max(meshes, key=lambda o: len(o.data.vertices))
    log("body %s: %d verts, %d groups" % (body.name, len(body.data.vertices), len(body.vertex_groups)))

    n_body_verts = len(body.data.vertices)
    body_groups_before = {g.name: g.index for g in body.vertex_groups}

    # Snapshot every existing weight so we can prove we did not disturb any of them.
    before_weights = {}
    for v in body.data.vertices:
        before_weights[v.index] = [(g.group, round(g.weight, 6)) for g in v.groups]

    # ---- import the new limbs and mark which vertices are new
    bpy.ops.wm.obj_import(filepath=os.path.abspath(args.limbs))
    imported = [o for o in bpy.data.objects if o.type == "MESH" and o not in meshes]
    if not imported:
        log("FAIL no limb geometry imported from %s" % args.limbs)
        return 1
    log("imported %d limb object(s), %d verts" % (len(imported), sum(len(o.data.vertices) for o in imported)))

    # Give the limbs Marcus's skin material so they do not render as a separate colour.
    skin_idx = None
    for i, m in enumerate(body.data.materials):
        if m and "skin" in m.name:
            skin_idx = i
            break

    # Join into the body. Select the body last so it is the active object and keeps its name,
    # its armature modifier and its vertex groups.
    for o in bpy.data.objects:
        o.select_set(False)
    for ob in imported:
        ob.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    n_before_join = len(body.data.vertices)
    bpy.ops.object.join()
    n_after = len(body.data.vertices)
    new_count = n_after - n_before_join
    log("joined: %d -> %d verts (%d new)" % (n_before_join, n_after, new_count))

    # ---- identify new vertices: everything past the original count.
    new_ids = list(range(n_before_join, n_after))

    # ---- assign the skin material to new faces
    if skin_idx is not None:
        for p in body.data.polygons:
            if p.vertices and min(p.vertices) >= n_before_join:
                p.material_index = skin_idx
        log("assigned skin material (%d) to new faces" % skin_idx)

    # ---- weight ONLY the new vertices
    amw = armature.matrix_world
    bones = []
    for side, chain in ARM_CHAINS.items():
        for bn in chain:
            b = armature.data.bones.get(bn) or armature.data.bones.get("mixamorig:" + bn)
            if b is not None:
                bones.append((b.name, amw @ b.head_local, amw @ b.tail_local))
        for f in FINGER_NAMES:
            for lvl in (1, 2, 3):
                bn = "%sHand%s%d" % (side, f, lvl)
                b = armature.data.bones.get(bn) or armature.data.bones.get("mixamorig:" + bn)
                if b is not None:
                    bones.append((b.name, amw @ b.head_local, amw @ b.tail_local))
    log("weighting against %d arm/hand bones" % len(bones))

    groups = {}
    for name, _h, _t in bones:
        groups[name] = body.vertex_groups.get(name) or body.vertex_groups.new(name=name)

    mw = body.matrix_world
    K = 4
    weighted = 0
    min_d = 1e9
    max_d = 0.0
    for vi in new_ids:
        p = mw @ body.data.vertices[vi].co
        ds = sorted((seg_dist(p, h, t), n) for n, h, t in bones)[:K]
        if not ds:
            continue
        d0 = ds[0][0]
        min_d = min(min_d, d0)
        max_d = max(max_d, d0)
        # Blend only bones comparably close to the winner. Near a joint two bones tie and the vertex
        # blends, which is what stops the limb creasing like a hinge; mid-segment the winner dominates
        # and the segment deforms rigidly, which is correct.
        ws = [(1.0 / (d + 0.004) ** 4, n) for d, n in ds if d <= d0 * 1.8 + 0.006]
        tot = sum(w for w, _ in ws)
        for w, n in ws:
            groups[n].add([vi], w / tot, "REPLACE")
        weighted += 1
    log("weighted %d/%d new verts; nearest-bone distance %.4f..%.4f m" % (weighted, len(new_ids), min_d, max_d))

    # Debug: report what each arm bone actually received, so a coding mistake shows up here rather
    # than as a silently collapsed limb in the game.
    _vg = {g.index: g.name for g in body.vertex_groups}
    _counts = {}
    for vi in new_ids:
        for g in body.data.vertices[vi].groups:
            _counts[_vg[g.group]] = _counts.get(_vg[g.group], 0) + 1
    for _n, _c in sorted(_counts.items(), key=lambda kv: -kv[1])[:10]:
        log("  new-vert weights: %-34s %d" % (_n, _c))
    # Sanity probe: the single nearest bone to one sampled new vertex, recomputed independently.
    _probe = new_ids[len(new_ids) // 3]
    _p = mw @ body.data.vertices[_probe].co
    _ds = sorted((seg_dist(_p, h, t), n) for n, h, t in bones)[:3]
    log("  probe vert %d at (%.3f,%.3f,%.3f) nearest: %s" % (
        _probe, _p.x, _p.y, _p.z, ", ".join("%s %.4f" % (n, d) for d, n in _ds)))

    # ---- verify no existing weight changed
    changed = 0
    for vi, before in before_weights.items():
        after = [(g.group, round(g.weight, 6)) for g in body.data.vertices[vi].groups]
        if sorted(before) != sorted(after):
            changed += 1
    log("pre-existing vertices with changed weights: %d (must be 0)" % changed)
    if changed:
        log("FAIL refusing to write an asset that altered existing deformation")
        return 1

    # ---- verify every finger joint now owns geometry
    per_joint = {}
    vg_name = {g.index: g.name for g in body.vertex_groups}
    for vi in new_ids:
        for g in body.data.vertices[vi].groups:
            nm = vg_name[g.group]
            per_joint[nm] = per_joint.get(nm, 0) + 1
    empty_fingers = []
    for side in ("Left", "Right"):
        for f in FINGER_NAMES:
            for lvl in (1, 2, 3):
                bn = "%sHand%s%d" % (side, f, lvl)
                full = armature.data.bones.get(bn)
                full = full.name if full else None
                if full and per_joint.get(full, 0) == 0:
                    empty_fingers.append(full)
    log("empty finger joints after merge: %d %s" % (len(empty_fingers), empty_fingers[:6] if empty_fingers else ""))

    # ---- export with animations and skinning
    for o in bpy.data.objects:
        o.select_set(False)
    body.select_set(True)
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(args.out), export_format="GLB",
                              use_selection=True, export_animations=True,
                              export_skins=True, export_apply=False)
    log("wrote %s" % args.out)

    report = {
        "body": args.body, "limbs": args.limbs, "out": args.out,
        "body_verts_before": n_body_verts,
        "new_verts": new_count,
        "body_verts_after": n_after,
        "weighted_new": weighted,
        "nearest_bone_min_m": round(min_d, 5),
        "nearest_bone_max_m": round(max_d, 5),
        "existing_weights_changed": changed,
        "empty_finger_joints": empty_fingers,
        "joint_vert_counts": {k: v for k, v in sorted(per_joint.items()) if "Hand" in k},
    }
    with open(args.report, "w") as fh:
        json.dump(report, fh, indent=1)
    log("wrote %s" % args.report)
    log("RESULT %s" % ("PASS" if changed == 0 and not empty_fingers else "FAIL"))
    return 0 if (changed == 0 and not empty_fingers) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
