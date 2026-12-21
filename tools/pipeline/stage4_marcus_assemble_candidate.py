#!/usr/bin/env python3
"""Assemble a non-destructive 68-bone / 77-motion Marcus candidate from existing GLB sources.

This is an authoring candidate builder, not an acceptance shortcut. It reads the shipped hero GLB, extends its
Mixamo skeleton with functional root/fingertip/toetip/face joints, retargets selected CC0 UAL2 actions, and
writes only to caller-supplied paths. It never overwrites the game asset. The output still requires per-clip
visual review, deformation checks, category traceability, and Godot integration.

Usage (Blender 5.2.5 bpy):
  blender525.sh --run tools/pipeline/stage4_marcus_assemble_candidate.py -- \
    --hero game/assets/models/marcus_hero.glb \
    --ual2 assets_source/cc0/quaternius_ual/UAL2_Standard.glb \
    --out /tmp/marcus_68_77_candidate.glb --blend /tmp/marcus_68_77_candidate.blend
"""
import argparse
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Matrix, Vector

# Existing 52-bone Mixamo target -> UAL2 Standard source-bone mapping.
UAL2_FOR = {
    "mixamorig:Root": "root",
    "mixamorig:Hips": "pelvis",
    "mixamorig:Spine": "spine_01",
    "mixamorig:Spine1": "spine_02",
    "mixamorig:Spine2": "spine_03",
    "mixamorig:Neck": "neck_01",
    "mixamorig:Head": "Head",
    "mixamorig:LeftShoulder": "clavicle_l",
    "mixamorig:LeftArm": "upperarm_l",
    "mixamorig:LeftForeArm": "lowerarm_l",
    "mixamorig:LeftHand": "hand_l",
    "mixamorig:RightShoulder": "clavicle_r",
    "mixamorig:RightArm": "upperarm_r",
    "mixamorig:RightForeArm": "lowerarm_r",
    "mixamorig:RightHand": "hand_r",
    "mixamorig:LeftUpLeg": "thigh_l",
    "mixamorig:LeftLeg": "calf_l",
    "mixamorig:LeftFoot": "foot_l",
    "mixamorig:LeftToeBase": "ball_l",
    "mixamorig:RightUpLeg": "thigh_r",
    "mixamorig:RightLeg": "calf_r",
    "mixamorig:RightFoot": "foot_r",
    "mixamorig:RightToeBase": "ball_r",
}
FINGERS = {"Index": "index", "Middle": "middle", "Pinky": "pinky", "Ring": "ring", "Thumb": "thumb"}
for side, tag in (("Left", "l"), ("Right", "r")):
    for finger, source in FINGERS.items():
        for seg in (1, 2, 3):
            UAL2_FOR[f"mixamorig:{side}Hand{finger}{seg}"] = f"{source}_{seg:02d}_{tag}"
    UAL2_FOR[f"mixamorig:{side}Hand{list(FINGERS)[0]}4"] = f"index_04_leaf_{tag}"
    UAL2_FOR[f"mixamorig:{side}HandMiddle4"] = f"middle_04_leaf_{tag}"
    UAL2_FOR[f"mixamorig:{side}HandPinky4"] = f"pinky_04_leaf_{tag}"
    UAL2_FOR[f"mixamorig:{side}HandRing4"] = f"ring_04_leaf_{tag}"
    UAL2_FOR[f"mixamorig:{side}HandThumb4"] = f"thumb_04_leaf_{tag}"
    UAL2_FOR[f"mixamorig:{side}ToeTip"] = f"ball_leaf_{tag}"
    UAL2_FOR[f"mixamorig:{side}ToeBase"] = f"ball_{tag}"
# Intentional supplemental source actions: the UAL1 subset in marcus_hero.glb plus 39 distinct UAL2 motions.
EXCLUDE_BASE = {"Spell_Simple_Enter", "Spell_Simple_Exit", "Spell_Simple_Idle_Loop", "Spell_Simple_Shoot"}
STATIC_BASE = {"A_TPose", "Pistol_Aim_Down", "Pistol_Aim_Neutral", "Pistol_Aim_Up"}
PRESERVED_EXTRA_BASE = {"ual_Punch_Enter", "ual_Roll_RM", "ual_Sword_Attack_RM"}
EXCLUDE_UAL2 = {"Zombie_Idle_Loop", "Zombie_Scratch", "Zombie_Walk_Fwd_Loop"}
TARGET_DYNAMIC = 77
TORSO_BONES = {"mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2",
              "mixamorig:Neck", "mixamorig:Head"}


def rotation_only(matrix):
    """Return a normalized 4x4 rotation matrix, discarding translation and scale."""
    return matrix.to_3x3().normalized().to_4x4()


def twist_angle(quaternion, axis):
    """Extract the twist component of a quaternion about a unit axis."""
    projection = quaternion.x * axis.x + quaternion.y * axis.y + quaternion.z * axis.z
    return 2.0 * math.atan2(projection, quaternion.w)


def add_extra_bones(arm, meshes):
    """Adds 16 functional joints: root, ten fingertip endpoints, two toe endpoints, jaw, and two gaze pivots."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    edit = arm.data.edit_bones
    hips = edit.get("mixamorig:Hips")
    if hips is None:
        raise RuntimeError("missing Mixamo Hips bone")
    root = edit.new("mixamorig:Root")
    root.head = Vector((0.0, 0.0, 0.0))
    root.tail = Vector((0.0, 0.0, 0.10))
    hips.parent = root
    hips.use_connect = False
    added = [root.name]
    for side, tag in (("Left", "l"), ("Right", "r")):
        for finger in FINGERS:
            parent = edit.get(f"mixamorig:{side}Hand{finger}3")
            if parent is None:
                raise RuntimeError(f"missing terminal finger bone {side}{finger}")
            bone = edit.new(f"mixamorig:{side}Hand{finger}4")
            bone.head = parent.tail.copy()
            direction = parent.tail - parent.head
            bone.tail = bone.head + (direction.normalized() * max(0.008, direction.length * 0.48))
            bone.parent = parent
            bone.use_connect = False
            added.append(bone.name)
        parent = edit.get(f"mixamorig:{side}ToeBase")
        bone = edit.new(f"mixamorig:{side}ToeTip")
        bone.head = parent.tail.copy()
        direction = parent.tail - parent.head
        bone.tail = bone.head + (direction.normalized() * max(0.010, direction.length * 0.55))
        bone.parent = parent
        bone.use_connect = False
        added.append(bone.name)
    head = edit.get("mixamorig:Head")
    # These rest locations are authored in metres from the actual imported character rig, not generic metre guesses.
    # Anchor the jaw to the lower-front facial surface and pivot near the actual jaw hinge, not to an
    # arbitrary offset from the very short imported Head bone. Coordinates come from the sourced mesh.
    face = next((o for o in meshes if o.name == "Human_export"), None)
    if face is None:
        raise RuntimeError("cannot place facial controls without Human_export geometry")
    face_points = [arm.matrix_world.inverted() @ (face.matrix_world @ v.co) for v in face.data.vertices]
    jaw_region = [p for p in face_points if abs(p.x) < 0.075 and 1.47 < p.z < 1.60 and p.y < -0.08]
    if len(jaw_region) < 100:
        raise RuntimeError(f"jaw placement region too small: {len(jaw_region)}")
    jaw = edit.new("mixamorig:Jaw")
    jaw.head = Vector((0.0, -0.095, 1.595))
    jaw.tail = Vector((0.0, -0.145, 1.535))
    jaw.parent = head
    jaw.use_connect = False
    added.append(jaw.name)
    # Keep the earlier upward eye-pivot correction, but resolve its placement from the actual iris geometry
    # instead of the short Head bone. This puts each pivot at its eye's geometric center.
    eye_mesh = next((o for o in meshes if o.name == "Human.high-poly"), None)
    if eye_mesh is None:
        raise RuntimeError("cannot place eye pivots without Human.high-poly iris geometry")
    for label, positive in (("Left", True), ("Right", False)):
        pts = [arm.matrix_world.inverted() @ (eye_mesh.matrix_world @ v.co)
               for v in eye_mesh.data.vertices if (v.co.x > 0.0) == positive]
        if len(pts) < 100:
            raise RuntimeError(f"eye pivot source region too small for {label}: {len(pts)}")
        center = sum(pts, Vector()) / len(pts)
        eye = edit.new(f"mixamorig:Eye_{label}")
        eye.head = center
        eye.tail = center + Vector((0.0, -0.035, 0.0))
        eye.parent = head
        eye.use_connect = False
        added.append(eye.name)
    bpy.ops.object.mode_set(mode="OBJECT")
    for name in added:
        arm.data.bones[name].use_deform = True
    return added


def transfer_region_weights(obj, source_group, new_group, indices, amount):
    """Transfer an existing normalized influence to a new functional deform bone for selected vertices."""
    source = obj.vertex_groups.get(source_group)
    if source is None:
        return 0
    dest = obj.vertex_groups.get(new_group) or obj.vertex_groups.new(name=new_group)
    by_index = {g.index: g.name for g in obj.vertex_groups}
    changed = 0
    for idx in indices:
        vert = obj.data.vertices[idx]
        old = next((g.weight for g in vert.groups if by_index.get(g.group) == source_group), 0.0)
        if old <= 0.0:
            continue
        w = min(amount, old * 0.75)
        source.add([idx], old - w, "REPLACE")
        dest.add([idx], w, "REPLACE")
        changed += 1
    return changed


def skin_added_face_joints(arm, meshes):
    """Give jaw/eye bones actual weights; root/fingertip/toe joints are animated end-effector controls."""
    head_name = "mixamorig:Head"
    jaw_name = "mixamorig:Jaw"
    totals = {jaw_name: 0, "mixamorig:Eye_Left": 0, "mixamorig:Eye_Right": 0}
    for obj in meshes:
        if obj.type != "MESH":
            continue
        names = {g.name for g in obj.vertex_groups}
        if head_name not in names:
            continue
        coords = [obj.matrix_world @ v.co for v in obj.data.vertices]
        if obj.name == "Human_export":
            region = [v.index for v in obj.data.vertices
                      if abs(coords[v.index].x) < 0.075 and coords[v.index].z < 1.60
                      and coords[v.index].z > 1.47 and coords[v.index].y < -0.08]
            totals[jaw_name] += transfer_region_weights(obj, head_name, jaw_name, region, 0.55)
        if obj.name in {"Human.high-poly", "Human.eyelashes01"}:
            left = [v.index for v in obj.data.vertices if coords[v.index].x > 0.0]
            right = [v.index for v in obj.data.vertices if coords[v.index].x <= 0.0]
            eyeL = obj.vertex_groups.get("mixamorig:Eye_Left") or obj.vertex_groups.new(name="mixamorig:Eye_Left")
            eyeR = obj.vertex_groups.get("mixamorig:Eye_Right") or obj.vertex_groups.new(name="mixamorig:Eye_Right")
            head_group = obj.vertex_groups[head_name]
            by_index = {g.index: g.name for g in obj.vertex_groups}
            for side_name, ids, vg in (("Left", left, eyeL), ("Right", right, eyeR)):
                moved = 0
                for i in ids:
                    old = next((g.weight for g in obj.data.vertices[i].groups
                                if by_index.get(g.group) == head_name), 0.0)
                    if old <= 0.0:
                        continue
                    # Transfer, do not layer a 1.0 eye weight over the existing Head weight; duplicated
                    # influence causes normalized but unwanted head-following eye deformation.
                    head_group.remove([i])
                    vg.add([i], old, "REPLACE")
                    moved += 1
                totals[f"mixamorig:Eye_{side_name}"] += moved
    return totals


def repair_head_weight_regions(meshes):
    """Remove impossible limb influences from the scalp/face while preserving normalized skinning totals."""
    moved = {"scalp_vertices_pinned": 0, "facial_limb_influences_removed": 0, "hair_vertices_pinned": 0}
    for obj in meshes:
        if obj.type != "MESH":
            continue
        if obj.name == "Human.afro01":
            head = obj.vertex_groups.get("mixamorig:Head") or obj.vertex_groups.new(name="mixamorig:Head")
            ids = [v.index for v in obj.data.vertices]
            for group in list(obj.vertex_groups):
                if group.name != head.name:
                    try:
                        group.remove(ids)
                    except RuntimeError:
                        pass
            head.add(ids, 1.0, "REPLACE")
            moved["hair_vertices_pinned"] += len(ids)
            continue
        if obj.name != "Human_export":
            continue
        head = obj.vertex_groups.get("mixamorig:Head")
        neck = obj.vertex_groups.get("mixamorig:Neck")
        if head is None or neck is None:
            continue
        names = {g.index: g.name for g in obj.vertex_groups}
        for vert in obj.data.vertices:
            p = obj.matrix_world @ vert.co
            scalp = p.z > 1.68 and abs(p.x) < 0.11
            # Include lower jaw, upper neck and shoulder roots. The source has vertices in this region with
            # 0.55 leg weights; a narrow front-only mask missed the bottom of the chin and collar junction.
            face = 1.40 < p.z < 1.76 and p.y < 0.12 and abs(p.x) < 0.16
            if not (scalp or face):
                continue
            groups = [(g.group, g.weight, names.get(g.group, "")) for g in vert.groups]
            if scalp:
                bad = [(idx, weight, name) for idx, weight, name in groups if name != "mixamorig:Head"]
                destination = head
            else:
                # Only impossible lower-body influences are rewritten here. Shoulder and torso weights remain
                # intact; leg/foot/toe groups cannot plausibly drive head, neck or clavicle vertices.
                leg_tokens = ("Hips", "UpLeg", "Leg", "Foot", "Toe")
                bad = [(idx, weight, name) for idx, weight, name in groups
                       if any(token in name for token in leg_tokens)]
                if p.z >= 1.58:
                    destination = head
                elif abs(p.x) >= 0.08:
                    destination = obj.vertex_groups.get("mixamorig:LeftShoulder" if p.x > 0 else "mixamorig:RightShoulder")
                elif p.z >= 1.50:
                    destination = neck
                else:
                    destination = obj.vertex_groups.get("mixamorig:Spine2") or neck
            if bad and destination is not None:
                added = sum(weight for _, weight, _ in bad)
                for idx, _weight, _name in bad:
                    obj.vertex_groups[idx].remove([vert.index])
                destination_name = destination.name
                old = next((weight for idx, weight, name in groups if name == destination_name), 0.0)
                destination.add([vert.index], old + added, "REPLACE")
                if scalp:
                    moved["scalp_vertices_pinned"] += 1
                else:
                    moved["facial_limb_influences_removed"] += 1
    return moved


def retarget_action(target, source, action, mapping, prefix):
    """Bake source per-bone local motion after aligning source and target rest-space axes.

    The current tested probe keeps source rest-relative torso deltas and uses direction alignment plus
    twist for limbs. This is retained as a diagnostic baseline only: v8 phone still shows a folded sleeve,
    and later world/local basis experiments also failed visual review. Do not treat this method as accepted.
    """
    pairs = [(t, s) for t, s in mapping.items() if t in target.data.bones and s in source.data.bones]
    if len(pairs) < 60:
        raise RuntimeError(f"retarget map too short for {action.name}: {len(pairs)}")
    if not source.animation_data:
        source.animation_data_create()
    source.animation_data.action = action
    if action.slots:
        source.animation_data.action_slot = action.slots[0]
    target.animation_data_create()
    # Cache full rest matrices and hierarchy. The target is solved in topological order: torso bones use
    # rest-relative world deltas, while limbs are aimed at the source's animated bone direction with twist
    # retained. This avoids replaying the UAL T-pose/A-pose offset twice.
    rest_arm = {b.name: b.matrix_local.copy() for b in target.data.bones}
    rest_world = {b.name: target.matrix_world @ b.matrix_local for b in target.data.bones}
    parent_of = {b.name: (b.parent.name if b.parent else None) for b in target.data.bones}
    order = []
    def visit(bone):
        order.append(bone.name)
        for child in bone.children:
            visit(child)
    for bone in target.data.bones:
        if bone.parent is None:
            visit(bone)
    dst_arm_rot = target.matrix_world.to_3x3().normalized().to_4x4()
    dst_arm_rot_inv = dst_arm_rot.inverted()
    source_rest_world = {src: source.matrix_world @ source.data.bones[src].matrix_local for _, src in pairs}
    f0, f1 = action.frame_range
    frames = list(range(max(0, int(math.floor(f0))), int(math.ceil(f1)) + 1))
    if len(frames) < 2:
        raise RuntimeError(f"non-playable action range: {action.name} {action.frame_range}")
    sampled = []
    scene = bpy.context.scene
    previous = {}
    pair_source = dict(pairs)
    source_for_target = {dst: src for dst, src in pairs}
    for frame in frames:
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        source_pose_world = {src: source.matrix_world @ source.pose.bones[src].matrix for _, src in pairs}
        delta_world = {}
        for dst, src in pairs:
            delta_world[dst] = rotation_only(source_pose_world[src] @ source_rest_world[src].inverted())
        row = {}
        actual = {}
        for name in order:
            parent = parent_of[name]
            base = rest_arm[name].copy() if parent is None else actual[parent] @ rest_arm[parent].inverted() @ rest_arm[name]
            if name not in pair_source or name == "mixamorig:Root":
                actual[name] = base
                continue
            if name in TORSO_BONES:
                desired = rotation_only(dst_arm_rot_inv @ delta_world[name] @ dst_arm_rot @ rest_arm[name])
            else:
                src = source_for_target[name]
                source_rot = rotation_only(source_pose_world[src])
                src_dir = (source_rot.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
                dst_dir = (rest_world[name].to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
                align = dst_dir.rotation_difference(src_dir)
                twist = twist_angle(delta_world[name].to_quaternion(), src_dir)
                desired = (align.to_matrix().to_4x4() @ rest_arm[name]
                           @ Matrix.Rotation(twist, 4, "Y"))
            basis = rotation_only(base).inverted() @ desired
            q = basis.to_quaternion()
            q.normalize()
            if name in previous and q.dot(previous[name]) < 0.0:
                q.negate()
            previous[name] = q.copy()
            row[name] = q
            actual[name] = base @ rotation_only(basis)
        sampled.append(row)
    baked_name = prefix + action.name
    if bpy.data.actions.get(baked_name):
        raise RuntimeError(f"duplicate baked action: {baked_name}")
    baked = bpy.data.actions.new(name=baked_name)
    baked.use_fake_user = True
    slot = baked.slots.new(id_type="OBJECT", name=target.name)
    target.animation_data.action = baked
    target.animation_data.action_slot = slot
    for dst, _src in pairs:
        target.pose.bones[dst].rotation_mode = "QUATERNION"
        if dst == "mixamorig:Root":
            continue
        path = f'pose.bones["{dst}"].rotation_quaternion'
        for axis in range(4):
            fc = baked.fcurve_ensure_for_datablock(target, path, index=axis, group_name=dst)
            fc.keyframe_points.add(len(frames))
            for i, frame in enumerate(frames):
                fc.keyframe_points[i].co = (frame, sampled[i][dst][axis])
                fc.keyframe_points[i].interpolation = "LINEAR"
            fc.update()
    return {"source_name": action.name, "export_name": baked_name, "frames": len(frames),
            "duration_seconds": round((frames[-1] - frames[0]) / scene.render.fps, 4),
            "mapped_bones": len(pairs)}


def add_control_tracks(target, actions):
    """Animate jaw/eye controls in speech and phone clips; this is a control test, not final dialogue sync."""
    # Existing and UAL2 talking loops receive small articulated jaw and gaze motion. Final line-synchronised
    # facial acting must be authored from approved dialogue; these loops are not represented as that evidence.
    candidates = [(a, int(a.get("frames", max(2, int(a.frame_range[1] - a.frame_range[0]) + 1))))
                  for a in bpy.data.actions if (a.name.startswith("ual_") or a.name.startswith("ual2_"))
                  and ("Talking" in a.name or "TalkingPhone" in a.name)]
    for action, nframes in candidates:
        target.animation_data_create()
        target.animation_data.action = action
        if action.slots:
            target.animation_data.action_slot = action.slots[0]
        path = 'pose.bones["mixamorig:Jaw"].rotation_quaternion'
        jaw_values = {0: [1.0, 0.992, 1.0, 0.994], 1: [0.0, 0.126, 0.0, 0.110],
                      2: [0.0, 0.0, 0.0, 0.0], 3: [0.0, 0.0, 0.0, 0.0]}
        frames = [0, max(1, nframes // 3), max(2, nframes * 2 // 3), nframes - 1]
        for axis in range(4):
            fc = action.fcurve_ensure_for_datablock(target, path, index=axis, group_name="mixamorig:Jaw")
            if len(fc.keyframe_points):
                continue
            fc.keyframe_points.add(len(frames))
            for i, (frame, value) in enumerate(zip(frames, jaw_values[axis])):
                fc.keyframe_points[i].co = (frame, value)
                fc.keyframe_points[i].interpolation = "BEZIER"
            fc.update()
        # Gaze pivots get subtle opposing saccade keys; no iris material or shape key is overwritten.
        for eye, sign in (("Left", 1.0), ("Right", -1.0)):
            path = f'pose.bones["mixamorig:Eye_{eye}"].rotation_quaternion'
            vals = {0: [1.0, 0.9997, 1.0, 0.9998], 1: [0.0, 0.0, 0.0, 0.0],
                    2: [0.0, 0.025 * sign, 0.0, -0.018 * sign], 3: [0.0, 0.0, 0.0, 0.0]}
            for axis in range(4):
                fc = action.fcurve_ensure_for_datablock(target, path, index=axis, group_name=f"mixamorig:Eye_{eye}")
                if len(fc.keyframe_points):
                    continue
                fc.keyframe_points.add(len(frames))
                for i, (frame, value) in enumerate(zip(frames, vals[axis])):
                    fc.keyframe_points[i].co = (frame, value)
                    fc.keyframe_points[i].interpolation = "BEZIER"
                fc.update()


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--hero", required=True)
    ap.add_argument("--ual2", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--blend", required=True)
    ap.add_argument("--report")
    args = ap.parse_args(argv)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.hero))
    scene = bpy.context.scene
    target = next((o for o in scene.objects if o.type == "ARMATURE"), None)
    if target is None or len(target.data.bones) != 52:
        raise RuntimeError("expected the shipped 52-bone hero armature")
    meshes = [o for o in scene.objects if o.type == "MESH" and o.name != "Icosphere"]
    for o in list(scene.objects):
        if o.type == "MESH" and o.name == "Icosphere":
            bpy.data.objects.remove(o, do_unlink=True)
    preserved = [a for a in bpy.data.actions if a.name.startswith("ual_")
                 and a.name[4:] not in EXCLUDE_BASE]
    base_actions = list(preserved)
    if len(preserved) != 42:
        raise RuntimeError(f"expected 42 retained target-specific base entries (38 dynamic + 4 static), got {len(preserved)}")
    # These `ual_` actions are already authored on the Mixamo target rig; they are not UAL1 source-space
    # curves. Preserve their target-space basis, repair the actual vertex weights, and retarget only UAL2.
    # Reinterpreting the base curves as source-world deltas was experimentally worse and is not kept.
    # Add the 16 real joints, then actual facial weights/control use.
    extras = add_extra_bones(target, meshes)
    face_weights = skin_added_face_joints(target, meshes)
    weight_repairs = repair_head_weight_regions(meshes)
    print("ASSEMBLE base_bones=52 extra_bones=%d total=%d extras=%s" % (
        len(extras), len(target.data.bones), ",".join(extras)))
    print("ASSEMBLE face_weighted_vertices=%s" % json.dumps(face_weights, sort_keys=True))
    print("ASSEMBLE head_weight_repairs=%s" % json.dumps(weight_repairs, sort_keys=True))

    # UAL1 base animations are target-specific actions already bound to the Mixamo destination rig;
    # keep them in that space. Only UAL2 library actions below require cross-rig retargeting.
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.ual2))
    src = next((o for o in reversed(scene.objects) if o.type == "ARMATURE" and len(o.data.bones) == 65
                and "pelvis" in o.data.bones), None)
    if src is None:
        raise RuntimeError("UAL2 65-bone source rig was not imported")
    actions = [a for a in bpy.data.actions if a.name in {n for n in (
        "Chest_Open", "ClimbUp_1m", "Consume", "Farm_Harvest", "Farm_PlantSeed", "Farm_Watering",
        "Hit_Knockback", "Idle_FoldArms_Loop", "Idle_Lantern_Loop", "Idle_No_Loop", "Idle_Rail_Call",
        "Idle_Rail_Loop", "Idle_Shield_Break", "Idle_Shield_Loop", "Idle_TalkingPhone_Loop", "LayToIdle",
        "Melee_Hook", "Melee_Hook_Rec", "NinjaJump_Idle_Loop", "NinjaJump_Land", "NinjaJump_Start",
        "OverhandThrow", "Shield_Dash", "Shield_OneShot", "Slide_Exit", "Slide_Loop", "Slide_Start",
        "Sword_Block", "Sword_Dash", "Sword_Heavy_Combo", "Sword_Regular_A", "Sword_Regular_A_Rec",
        "Sword_Regular_B", "Sword_Regular_B_Rec", "Sword_Regular_C", "Sword_Regular_Combo",
        "TreeChopping_Loop", "Walk_Carry_Loop", "Yes")}
        and a.name not in EXCLUDE_UAL2]
    actions.sort(key=lambda a: a.name)
    if len(actions) != 39:
        raise RuntimeError(f"expected 39 selected non-zombie UAL2 actions, got {len(actions)}")
    rows = [retarget_action(target, src, action, UAL2_FOR, prefix="ual2_") for action in actions]
    add_control_tracks(target, rows)
    # Keep only the retargeted UAL2 output actions, imported hero actions, and exclude source mannequin assets.
    for ob in list(scene.objects):
        if ob.type == "MESH" and ob not in meshes:
            bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.objects.remove(src, do_unlink=True)
    for action in list(bpy.data.actions):
        if action not in base_actions and not action.name.startswith("ual2_"):
            bpy.data.actions.remove(action)
    # 38 retained target-specific dynamics + 39 retargeted UAL2 dynamics = 77.
    total_dynamic = 38 + len(rows)
    if total_dynamic != TARGET_DYNAMIC or len(target.data.bones) != 68:
        raise RuntimeError(f"candidate count mismatch: bones={len(target.data.bones)} dynamic={total_dynamic}")
    os.makedirs(os.path.dirname(os.path.abspath(args.blend)), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.blend))
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(args.out), export_format="GLB", use_selection=False,
                              export_animations=True, export_animation_mode="ACTIONS", export_skins=True,
                              export_morph=True, export_yup=True, export_def_bones=False,
                              export_bake_animation=False)
    # Structural report is corroborated by the separate GLB inventory tool after export.
    report = {"hero_source": os.path.abspath(args.hero), "ual2_source": os.path.abspath(args.ual2),
              "added_bone_names": extras, "bone_count_in_blender": len(target.data.bones),
              "face_weight_counts": face_weights, "head_weight_repairs": weight_repairs,
              "retained_target_space_base_clip_count": 38, "static_pose_count": 4,
              "ual2_dynamic_clips": rows, "dynamic_clip_target": TARGET_DYNAMIC,
              "output": os.path.abspath(args.out), "output_bytes": os.path.getsize(args.out),
              "status": "CANDIDATE_REQUIRES_VISUAL_AND_CATEGORY_VALIDATION"}
    if args.report:
        os.makedirs(os.path.dirname(os.path.abspath(args.report)), exist_ok=True)
        with open(args.report, "w", encoding="utf-8") as fh:
            json.dump(report, fh, indent=2)
    print("ASSEMBLE RESULT CANDIDATE bones=%d selected_ual2=%d dynamic_target=%d output=%s" % (
        len(target.data.bones), len(rows), total_dynamic, os.path.abspath(args.out)))


if __name__ == "__main__":
    main()
