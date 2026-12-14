#!/usr/bin/env python3
"""Retarget the UAL animation library onto the six hero rigs, in REAL Blender.

Run under the provisioned Blender 5.2.5 LTS interpreter (tools/pipeline/blender525.sh):

    BLENDER525_PY313=tools/pipeline/blender525.sh --run tools/pipeline/retarget_ual_worldspace.py -- <out.glb>

Environment:
    RT_DST   destination rig GLB to read the rest pose from (default marcus_hero.glb)
    RT_SRC   source clip library GLB (default the vendored UAL1_Standard.glb)
    argv[-1] output GLB

WHY THIS EXISTS
The clips in every *_hero.glb came from UAL1_Standard through a LOCAL-rotation copy. That is only valid
when both rigs share a rest orientation, and they do not. Measured in Blender at rest:

    UAL  upperarm_l world Y = ( 1.000,  0.017, 0.000)   T-pose, arm straight out
    Marcus mixamorig:LeftArm  = ( 0.675,  0.008,-0.738)  A-pose, ~47 degrees down

Copying local rotations folded the arms across the chest: the arm clearance gate measured a hand 0.003 m
from the spine in Sprint - inside the ribcage - and the rendered frames showed a forearm through the shirt.

THE TRANSFER
  torso   delta_world(t) = src_pose_world(t) @ src_rest_world^-1, applied to the destination rest.
  limbs   AIMED, not deltaed: the destination bone is rotated so its own +Y axis points where the source
          bone points in world space, with the source twist carried over. A delta on a limb double-counts
          the rest-pose offset: an 82-degree swing from a T-pose rest replayed on a rig already 47 degrees
          down lands at 129 degrees, past vertical. That is what put Jog at 0.000 m.
  root    mixes to the destination's own rest matrix (not identity), or the destination's rest spine twist
          is subtracted from every clip and the torso folds forward (neck 1.26 m -> 0.67 m).
  motion  the destination's own root translation curve is preserved frame by frame, so the foot contact,
          pelvis height and stride calibration already accepted for these rigs is untouched.

WHAT BIT ME, TWICE
Blender 4.4+ slotted actions: bpy.data.actions.new() creates no slot, so animation_data binds nothing and
every keyframe_insert is silently discarded - the export is then byte-for-byte the old pose. And a rebuilt
action named the same as an already-imported one is auto-renamed ".001": both export and the consumer keeps
the first, so a correct fix looks like it did nothing. Both are guarded here (explicit slot; originals
removed; an empty action raises instead of exporting).
"""
import bpy, sys, os, math
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# The CC0 Quaternius Universal Animation Library, vendored in the repository. The .gltf references its
# buffer as AnimationLibrary_Godot_Standard.bin; the repo copy carries a unique prefix, so the referenced
# name is restored beside it (same fix rig_character_ual.py uses).
SRC = os.environ.get('RT_SRC') or os.path.join(
    ROOT, 'assets_source/cc0/quaternius_ual/glTF__AnimationLibrary_Godot_Standard.gltf')
_bin_ref = os.path.join(os.path.dirname(SRC), 'AnimationLibrary_Godot_Standard.bin')
_bin_local = os.path.join(os.path.dirname(SRC), 'glTF__AnimationLibrary_Godot_Standard.bin')
if os.path.exists(_bin_local) and not os.path.exists(_bin_ref):
    import shutil
    shutil.copyfile(_bin_local, _bin_ref)
DST = os.environ.get('RT_DST') or os.path.join(ROOT, 'game/assets/models/marcus_hero.glb')
OUT = sys.argv[-1] if sys.argv[-1].endswith('.glb') else os.path.join(ROOT, 'production/retargeted.glb')

MAP = {
    "mixamorig:Hips": "pelvis", "mixamorig:Spine": "spine_01",
    "mixamorig:Spine1": "spine_02", "mixamorig:Spine2": "spine_03",
    "mixamorig:Neck": "neck_01", "mixamorig:Head": "Head",
    "mixamorig:LeftArm": "upperarm_l", "mixamorig:LeftForeArm": "lowerarm_l",
    "mixamorig:LeftHand": "hand_l",
    "mixamorig:RightArm": "upperarm_r", "mixamorig:RightForeArm": "lowerarm_r",
    "mixamorig:RightHand": "hand_r",
    "mixamorig:LeftUpLeg": "thigh_l", "mixamorig:LeftLeg": "calf_l",
    "mixamorig:LeftFoot": "foot_l", "mixamorig:LeftToeBase": "ball_l",
    "mixamorig:RightUpLeg": "thigh_r", "mixamorig:RightLeg": "calf_r",
    "mixamorig:RightFoot": "foot_r", "mixamorig:RightToeBase": "ball_r",
}
FING = {"Index": "index", "Middle": "middle", "Pinky": "pinky", "Ring": "ring", "Thumb": "thumb"}
for side, tag in (("Left", "_l"), ("Right", "_r")):
    for mz, ual in FING.items():
        for seg in (1, 2, 3):
            MAP[f"mixamorig:{side}Hand{mz}{seg}"] = f"{ual}_0{seg}{tag}"


def load_rig(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    return next(o for o in bpy.data.objects if o.type == 'ARMATURE')


def rot(m):
    return m.to_3x3().normalized().to_4x4()


# The torso chain keeps its motion with a world-space DELTA (rest-relative): that reproduced an upright
# torso (neck at 1.40 m, Idle 0.138 m, Walk 0.165 m). The LIMBS cannot use a delta: the UAL rig rests in a
# T-pose and Marcus rests in an A-pose 47 degrees down, so replaying "swung down 82 degrees from rest" on a
# rig that is already 47 degrees down put the arms at 129 degrees - past vertical, hands inside the ribcage
# (Jog 0.000 m, Sprint 0.001 m). Limbs are therefore AIMED: the destination bone is rotated so that its own
# axis points where the source bone points in world space, with the source's twist carried over. That keeps
# the performance (an arm swing is an arm swing) without inheriting the rest-pose offset twice.
TORSO = {"mixamorig:Hips", "mixamorig:Spine", "mixamorig:Spine1", "mixamorig:Spine2",
         "mixamorig:Neck", "mixamorig:Head"}


def twist_about(q, axis):
    """Angle of the twist component of quaternion q about `axis` (axis must be unit length)."""
    p = q.x * axis.x + q.y * axis.y + q.z * axis.z
    return 2.0 * math.atan2(p, q.w)


# --- 1. source: rest world rotations and per-frame pose world rotations, per clip
src = load_rig(SRC)
src_rest = {}
for sname in set(MAP.values()):
    b = src.data.bones.get(sname)
    if b is not None:
        src_rest[sname] = (src.matrix_world @ b.matrix_local).copy()

src_clips = {}
for act in bpy.data.actions:
    src.animation_data_create()
    src.animation_data.action = act
    frames = int(act.frame_range[1]) + 1
    per_frame = {}
    for f in range(frames):
        bpy.context.scene.frame_set(f)
        bpy.context.view_layer.update()
        pose = {}
        for sname in src_rest:
            pb = src.pose.bones.get(sname)
            if pb is not None:
                pose[sname] = (src.matrix_world @ pb.matrix).copy()
        per_frame[f] = pose
    src_clips[act.name] = (frames, per_frame)
print(f"RETARGET src clips={len(src_clips)} bones={len(src_rest)}")


# --- 2. destination: hierarchy, rest matrices, and the ORIGINAL root translation per clip
dst = load_rig(DST)
bones = dst.data.bones
order = []
def walk(b):
    order.append(b.name)
    for c in b.children:
        walk(c)
for b in bones:
    if b.parent is None:
        walk(b)
rest_local = {b.name: b.matrix_local.copy() for b in bones}
parent_of = {b.name: (b.parent.name if b.parent else None) for b in bones}
hips = "mixamorig:Hips"
rest_world = {b.name: (dst.matrix_world @ b.matrix_local).copy() for b in bones}
# A glTF armature is Y-up, so the armature object carries a rotation relative to the world. pose_bone's
# local basis lives in ARMATURE space, while the transferred delta is measured in WORLD space. Moving it
# across therefore needs a conjugation by the armature rotation:
#     pose_arm = arm_rot^-1 @ delta_world @ arm_rot @ rest_arm
# The first rewrite applied delta_world straight to the armature-space rest and made every clip worse
# (Idle 0.138 -> 0.067), which is the signature of a missing conjugation.
dst_arm_rot = dst.matrix_world.to_3x3().normalized().to_4x4()
dst_arm_rot_inv = dst_arm_rot.inverted()
rest_arm = {b.name: b.matrix_local.copy() for b in bones}

# TRANSLATION IS NOT RE-TRANSFERRED. The shipped rigs already carry a pelvis/root translation that was
# solved against the engine's own ground measurement (tools/pipeline/ground_clips.py, driven by
# game/tests/pelvis_ground_check.gd), including per-clip lift curves for Death01/Roll/Roll_RM. Rebuilding it
# from the source rig's proportions was tried and failed: the crouches then floated 0.42 m and 20 clips
# penetrated, because the destination bone's local axes do not line up with the source's (restoring only one
# axis index restored nothing at all). So the original location curves - every bone, all three axes - are
# carried over verbatim, and only ROTATION comes from the world-space transfer.
orig_loc = {}
for act in bpy.data.actions:
    n = int(act.frame_range[1]) + 1
    per_bone = {}
    try:
        cb = act.layers[0].strips[0].channelbag(act.slots[0])
        for fc in cb.fcurves:
            if not fc.data_path.startswith('pose.bones["'):
                continue
            if not fc.data_path.endswith(".location"):
                continue
            bone = fc.data_path[len('pose.bones["'):].split('"')[0]
            per_bone.setdefault(bone, {})[fc.array_index] = [fc.evaluate(float(f)) for f in range(n)]
    except Exception:
        per_bone = {}
    if per_bone:
        orig_loc[act.name.replace("ual_", "", 1)] = (n, per_bone)
print(f"RETARGET original location curves recovered for {len(orig_loc)} clips")

# Clips the rig ships that the source library does not contain (ual_Punch_Enter, ual_Roll_RM,
# ual_Sword_Attack_RM - all three are referenced by game/scripts/anim_resolver.gd). They cannot be rebuilt
# from a library that has no such clip, so their curves are captured here and re-created after the rebuild.
# Dropping them would be a silent reduction of the shipped clip set from 46 to 43.
survivors = {}
for a in list(bpy.data.actions):
    base = a.name.replace("ual_", "", 1)
    if base in src_clips:
        continue
    n = int(a.frame_range[1]) + 1
    curves = {}
    try:
        cb = a.layers[0].strips[0].channelbag(a.slots[0])
        for fc in cb.fcurves:
            if not fc.data_path.startswith('pose.bones["'):
                continue
            bone = fc.data_path[len('pose.bones["'):].split('"')[0]
            prop = fc.data_path.split('"].')[-1]
            vals = [fc.evaluate(float(f)) for f in range(n)]
            curves.setdefault(bone, {}).setdefault(prop, {})[fc.array_index] = vals
    except Exception as e:
        print(f"RETARGET WARN could not read survivor {a.name}: {e}")
    if curves:
        survivors[base] = (n, curves)
print(f"RETARGET capturing {len(survivors)} clips absent from the library: {sorted(survivors)}")

# The imported rig arrives with all of its own actions already named ual_<Clip>. Creating a rebuilt action
# with the same name makes Blender auto-rename it to "ual_X.001"; both export and Godot keeps the first, so
# the rebuild silently does nothing. The originals are removed here (root motion and survivors are saved).
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
print(f"RETARGET removed originals, actions now={len(bpy.data.actions)}")

# --- 3. build the clips
dst.animation_data_create()
built = 0
for clip_name, (frames, per_frame) in src_clips.items():
    act = bpy.data.actions.new(name="ual_" + clip_name)
    # Blender 4.4+ slotted actions: a fresh action has no slot, so animation_data binds nothing and every
    # keyframe_insert is silently discarded - the export then holds the untouched rest pose.
    slot = act.slots.new(id_type='OBJECT', name=dst.name)
    dst.animation_data.action = act
    dst.animation_data.action_slot = slot

    loc_rec = orig_loc.get(clip_name)
    keyed = 0
    for f in range(frames):
        bpy.context.scene.frame_set(f)
        delta_rot = {}
        for dname, sname in MAP.items():
            if sname not in src_rest or dname not in rest_world:
                continue
            sp = per_frame[f].get(sname)
            if sp is None:
                continue
            delta_rot[dname] = rot(sp @ src_rest[sname].inverted())
        # Forward kinematics down the hierarchy, using the parent's ALREADY COMPUTED pose matrix. Setting
        # pose_bone.matrix instead reads whatever the depsgraph last evaluated, which is stale until an
        # update, so a corrected parent left the child rotating about the wrong frame and the error
        # compounded along the limb: Idle cleared, Jog folded to 2 mm.
        actual = {}
        for name in order:
            p = parent_of[name]
            # A root bone's rest matrix is NOT the identity: it carries the bone's own rest orientation and
            # its offset from the armature origin. Starting a root from Identity applied the world delta
            # straight to the bone instead of conjugating it, so Marcus's rest spine twist (Spine2 +25 deg,
            # Neck +30 deg) was subtracted from every clip: the torso folded forward, the neck dropped from
            # 1.26 m to 0.67 m and the hands ended up beside the ribs.
            base = rest_local[name].copy() if p is None else actual[p] @ rest_local[p].inverted() @ rest_local[name]
            if name in delta_rot:
                if name in TORSO:
                    r_des = rot(dst_arm_rot_inv @ delta_rot[name] @ dst_arm_rot @ rest_arm[name])
                else:
                    sp = per_frame[f].get(MAP[name])
                    if sp is None:
                        actual[name] = base
                        continue
                    srot = rot(sp)
                    # bone axis in Blender is local +Y
                    d_src = (srot.to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
                    d_dst = (rest_world[name].to_3x3() @ Vector((0.0, 1.0, 0.0))).normalized()
                    q_align = d_dst.rotation_difference(d_src)
                    tw = twist_about(delta_rot[name].to_quaternion(), d_src)
                    r_des = (q_align.to_matrix().to_4x4() @ rest_arm[name]
                             @ Matrix.Rotation(tw, 4, 'Y'))
                basis = rot(base).inverted() @ r_des
                q = basis.to_quaternion()
                q.normalize()
                pb = dst.pose.bones.get(name)
                pb.rotation_mode = 'QUATERNION'
                pb.rotation_quaternion = q
                pb.keyframe_insert(data_path="rotation_quaternion", frame=f)
                actual[name] = base @ basis
                keyed += 1
            else:
                actual[name] = base
        if loc_rec is not None:
            n_orig, per_bone = loc_rec
            # Sample the original clip at the same point in time (the rebuilt clip can differ by a frame).
            of = 0 if frames <= 1 else int(round(f * (n_orig - 1) / float(frames - 1)))
            for bone, axes in per_bone.items():
                pb2 = dst.pose.bones.get(bone)
                if pb2 is None:
                    continue
                if len(axes) == 3:
                    pb2.location = [axes[i][min(of, len(axes[i]) - 1)] for i in range(3)]
                    pb2.keyframe_insert(data_path="location", frame=f)

    cb = act.layers[0].strips[0].channelbag(slot)
    nfc = len(cb.fcurves) if cb else 0
    nkeys = int(act.frame_range[1]) + 1
    if keyed == 0 or nfc == 0 or nkeys < 2:
        raise RuntimeError(f"empty action {act.name}: keyed={keyed} fcurves={nfc} nkeys={nkeys} frames={frames}")
    if built < 3:
        print(f"RETARGET ok {act.name} frames={frames} keyed={keyed} fcurves={nfc} nkeys={nkeys}")
    # glTF exports the active action plus NLA strips; one strip per action is how a whole clip library goes
    # out. Without this only the last active action reached the file (2 animations instead of 43).
    track = dst.animation_data.nla_tracks.new()
    track.name = act.name
    strip = track.strips.new(act.name, 0, act)
    strip.action_frame_start = 0
    strip.action_frame_end = frames - 1
    strip.frame_start = 0
    strip.frame_end = frames - 1
    track.mute = True
    dst.animation_data.action = None
    built += 1
print(f"RETARGET built {built} actions")

# Replay the captured clips verbatim so the shipped clip set stays at 46.
for base, (n, curves) in sorted(survivors.items()):
    act = bpy.data.actions.new(name="ual_" + base)
    slot = act.slots.new(id_type='OBJECT', name=dst.name)
    dst.animation_data.action = act
    dst.animation_data.action_slot = slot
    keyed = 0
    for f in range(n):
        bpy.context.scene.frame_set(f)
        for bone, props in curves.items():
            pb = dst.pose.bones.get(bone)
            if pb is None:
                continue
            if "rotation_quaternion" in props and len(props["rotation_quaternion"]) == 4:
                c = props["rotation_quaternion"]
                pb.rotation_mode = 'QUATERNION'
                pb.rotation_quaternion = [c[min(f, len(c[i]) - 1)][0] if False else c[i][min(f, len(c[i]) - 1)]
                                          for i in range(4)]
                pb.keyframe_insert(data_path="rotation_quaternion", frame=f)
                keyed += 1
            if "location" in props and len(props["location"]) == 3:
                c = props["location"]
                pb.location = [c[i][min(f, len(c[i]) - 1)] for i in range(3)]
                pb.keyframe_insert(data_path="location", frame=f)
    cb = act.layers[0].strips[0].channelbag(slot)
    nfc = len(cb.fcurves) if cb else 0
    if keyed == 0 or nfc == 0:
        raise RuntimeError(f"could not preserve clip {base}: keyed={keyed} fcurves={nfc}")
    print(f"RETARGET preserved {act.name} frames={n} keyed={keyed} fcurves={nfc}")
    track = dst.animation_data.nla_tracks.new()
    track.name = act.name
    strip = track.strips.new(act.name, 0, act)
    strip.action_frame_start = 0
    strip.action_frame_end = n - 1
    strip.frame_start = 0
    strip.frame_end = n - 1
    track.mute = True
    dst.animation_data.action = None

bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_animations=True,
                          export_nla_strips=True)
print("RETARGET wrote", OUT, os.path.getsize(OUT))
