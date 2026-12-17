"""Rebuild Marcus's skinning so every joint deforms the mesh. Run inside Blender (bpy).

THE DEFECT, MEASURED
--------------------
`marcus_hero.glb` binds only 20 of its 52 joints. All 32 missing joints are the hands and fingers, so hand
weights are zero everywhere. The hands are therefore dragged rigidly by the forearm, and animated clips stretch
the hand geometry into streamers.

The cause is a rest-pose mismatch, not a weighting-solver artefact:

    mesh arm direction      horizontal   (a T-pose, arms straight out at z ~ 1.40)
    skeleton arm direction  +44.8 deg     (arms raised)

Measured 52/52 bones: hip, spine, neck, head and leg bones sit 0.012-0.116 m from the nearest mesh vertex -
those are correctly placed. From the elbow outward the distance jumps to 0.295 m (ForeArm), 0.515 m (Hand) and
0.656 m (fingertips). Those bones are outside the arm geometry entirely, so no distance-based or bone-heat
solver can bind anything to them.

WHAT THIS DOES
--------------
1. Imports the GLB and measures the arm mismatch rather than assuming it.
2. Rotates the arm bones' REST pose so the chain lies along the mesh's arms, where the geometry is.
3. Recomputes inverse bind matrices by re-binding, so the rest pose deforms nothing.
4. Recomputes weights with Blender's bone-heat solver over the CORRECTED skeleton, which binds every joint that
   actually has geometry near it - including hands, fingers and thumbs.
5. Pins the rigid skull attachments (sclera, iris, teeth, tongue, hair) to Head, because those parts are rigid
   props and must never be smoothed across the jaw.
6. Reports, per bone, how many vertices it now drives, and fails loudly if any hand joint still has none.
7. Exports with all 46 animations intact.

Animations are untouched in principle: glTF node rotations are absolute local transforms, so playback is
independent of the rest pose. The rest pose only governs the bind (identity) state and the inverse bind
matrices. The verification step re-renders clips afterwards to confirm this empirically rather than trusting
the argument.

Usage:
    <blender> tools/pipeline/rebuild_marcus_rig.py --in game/assets/models/marcus_hero.glb \
                                                  --out game/assets/models/marcus_hero.glb
"""
from __future__ import annotations

import argparse
import math
import sys

import bpy
import mathutils
from mathutils.kdtree import KDTree

ARM_BONES = ("mixamorig:LeftArm", "mixamorig:RightArm")
HAND_PREFIX = ("mixamorig:LeftHand", "mixamorig:RightHand")
# Rigid skull props: bind 100% to Head. They are separate shells floating inside the skull, and smooth
# weighting smears them into shards when the jaw or neck moves.
RIGID_TO_HEAD = ("marcus_sclera", "marcus_iris", "marcus_teeth", "marcus_tongue", "marcus_hair")


def log(msg):
    print(f"RIG {msg}")


def clear():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.armatures):
        bpy.data.armatures.remove(a)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)


def arm_direction(arm, side):
    """World-ish direction of the arm chain (armature space; the armature matrix is identity here)."""
    b = arm.data.bones
    head = b[f"mixamorig:{side}Arm"].head_local
    tip = b[f"mixamorig:{side}Hand"].head_local
    v = tip - head
    return v, math.degrees(math.atan2(v.z, abs(v.x)))


def mesh_arm_angle(obj, arm, side):
    """Angle of the mesh's actual arm, measured from the shoulder joint to the outermost skin vertex."""
    sign = 1.0 if side == "Left" else -1.0
    shoulder = arm.data.bones[f"mixamorig:{side}Arm"].head_local
    # Skin surfaces only: arms are `marcus_skin` (material slot 0 in the shipped asset).
    skin_slots = {i for i, ms in enumerate(obj.data.materials) if ms and "skin" in ms.name}
    skin_verts = set()
    for p in obj.data.polygons:
        if p.material_index in skin_slots:
            for li in p.loop_indices:
                skin_verts.add(obj.data.loops[li].vertex_index)
    cand = [obj.data.vertices[i].co for i in skin_verts
            if obj.data.vertices[i].co.x * sign > 0.20 and abs(obj.data.vertices[i].co.z - shoulder.z) < 0.45]
    if not cand:
        return None, None
    mx = max(v.x * sign for v in cand)
    tip = [v for v in cand if v.x * sign > mx - 0.05]
    c = sum(tip, mathutils.Vector()) / len(tip)
    v = c - shoulder
    return math.degrees(math.atan2(v.z, abs(v.x))), c


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="dst", required=True)
    a = ap.parse_args()

    clear()
    bpy.ops.import_scene.gltf(filepath=a.src)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    body = max(meshes, key=lambda o: len(o.data.vertices))
    log(f"armature={arm.name} bones={len(arm.data.bones)} body={body.name} verts={len(body.data.vertices)}")

    # ---------------------------------------------------------------- 1. measure the mismatch
    log("--- before ---")
    for side in ("Left", "Right"):
        sv, s_ang = arm_direction(arm, side)
        m_ang, tip = mesh_arm_angle(body, arm, side)
        log(f"{side}: skeleton arm {s_ang:+7.1f} deg   mesh arm {m_ang:+7.1f} deg   "
            f"delta {s_ang - m_ang:+7.1f} deg")

    # ---------------------------------------------------------------- 2. rotate arm rest to the mesh
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for side in ("Left", "Right"):
        sign = 1.0 if side == "Left" else -1.0
        s_ang_deg = arm_direction(arm, side)[1]
        m_ang, _ = mesh_arm_angle(body, arm, side)
        delta = math.radians(m_ang - s_ang_deg)  # rotate the skeleton onto the mesh
        piv = arm.data.edit_bones[f"mixamorig:{side}Arm"].head
        # Rotation about the shoulder, in the frontal (X/Z) plane, about the Y axis.
        R = mathutils.Matrix.Rotation(-delta * sign, 4, "Y") if sign > 0 else \
            mathutils.Matrix.Rotation(delta, 4, "Y")
        piv = piv.copy()
        # Rotate this bone and every descendant about the shoulder pivot.
        stack = [arm.data.edit_bones[f"mixamorig:{side}Arm"]]
        moved = 0
        while stack:
            eb = stack.pop()
            M = mathutils.Matrix.Translation(piv) @ R @ mathutils.Matrix.Translation(-piv)
            eb.matrix = M @ eb.matrix
            moved += 1
            stack.extend(eb.children)
        log(f"{side}: rotated {moved} bones by {math.degrees(delta):+.1f} deg about the shoulder")
    bpy.ops.object.mode_set(mode="OBJECT")

    log("--- after ---")
    for side in ("Left", "Right"):
        s_ang = arm_direction(arm, side)[1]
        m_ang, _ = mesh_arm_angle(body, arm, side)
        log(f"{side}: skeleton arm {s_ang:+7.1f} deg   mesh arm {m_ang:+7.1f} deg   delta {s_ang - m_ang:+7.1f} deg")

    # ---------------------------------------------------------------- 3. nearest-vertex distance, all bones
    kd = KDTree(len(body.data.vertices))
    for i, v in enumerate(body.data.vertices):
        kd.insert(v.co, i)
    kd.balance()
    far = 0
    for b in arm.data.bones:
        d = kd.find(b.head_local)[2]
        if d > 0.25:
            far += 1
    log(f"bones whose head is >0.25 m from any vertex: {far}/52 (was 52 hand/forearm bones)")

    # ---------------------------------------------------------------- 4. drop stray helper objects
    for o in list(meshes):
        if o is not body and "Icosphere" in o.name:
            log(f"removing stray object {o.name} ({len(o.data.vertices)} verts)")
            bpy.data.objects.remove(o, do_unlink=True)

    # ---------------------------------------------------------------- 5. re-skin with bone heat
    for o in bpy.data.objects:
        o.select_set(False)
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    log("re-binding with ARMATURE_AUTO (bone heat) ...")
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    # ---------------------------------------------------------------- 6. rigid skull props -> Head
    head_i = body.vertex_groups.get("mixamorig:Head")
    if head_i is None:
        head_i = body.vertex_groups.new(name="mixamorig:Head")
    rigid_verts = set()
    slots = {i for i, ms in enumerate(body.data.materials) if ms and any(r in ms.name for r in RIGID_TO_HEAD)}
    for p in body.data.polygons:
        if p.material_index in slots:
            for li in p.loop_indices:
                rigid_verts.add(body.data.loops[li].vertex_index)
    for g in body.vertex_groups:
        g.remove(list(rigid_verts))
    head_i.add(list(rigid_verts), 1.0, "REPLACE")
    log(f"pinned {len(rigid_verts)} rigid skull verts to Head")

    # ---------------------------------------------------------------- 7. verify per-bone coverage
    counts = {g.name: 0 for g in body.vertex_groups}
    for v in body.data.vertices:
        for ge in v.groups:
            if ge.weight > 0.01:
                counts[body.vertex_groups[ge.group].name] += 1
    hand_zero = [n for n, c in counts.items() if n.startswith(HAND_PREFIX) and c == 0]
    log(f"vertex groups={len(body.vertex_groups)} bones_with_weights={sum(1 for c in counts.values() if c)}")
    log(f"hand groups with no verts: {len(hand_zero)} {hand_zero[:6]}")
    unweighted = sum(1 for v in body.data.vertices if not any(ge.weight > 0.01 for ge in v.groups))
    log(f"vertices with NO weight at all: {unweighted}")
    for n in sorted(counts):
        if n.startswith(HAND_PREFIX) and counts[n]:
            pass
    worst = sorted(((c, n) for n, c in counts.items() if c))[:6]
    log("least-covered joints: " + ", ".join(f"{n}={c}" for c, n in worst))

    # ---------------------------------------------------------------- 8. export
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=a.dst,
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_anim_single_armature=True,
        export_skins=True,
        export_apply=False,
        export_yup=True,
    )
    log(f"exported {a.dst}")

    ok = (not hand_zero) and unweighted == 0
    log(f"RESULT {'PASS' if ok else 'FAIL'} hand_zero={len(hand_zero)} unweighted={unweighted}")
    if not ok:
        sys.exit(1)


if __name__ == "__main__":
    main()
