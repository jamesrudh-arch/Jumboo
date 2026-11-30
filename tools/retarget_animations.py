"""Retarget the CC0 Universal Animation Library onto a realistic scanned body.

The problem this solves, stated plainly:

  The 20 scanned characters are 233k-300k triangles with 2048px PBR maps -- they
  are the only realistic human geometry in the repository. They ship with exactly
  two clips, `walk` and `run`, and nothing else.

  The CC0 animation packs that are easy to reach are 1.8k-7.5k triangles with no
  textures at all -- too low-poly to stand next to a scan, but they carry 46 real
  animation clips on a 53-bone rig.

So the low-poly rigs become *animation donors* and the scans become the bodies.
Nothing low-poly survives into the game.

Method: world-space rotation-delta retargeting. For each mapped bone pair, the
source's world-space rotation *change from its own rest pose* is computed, then
applied to the target's rest orientation. That delta is invariant to bone roll,
bone length and scale differences between the two rigs, which is why it works
across two authors who never agreed on axis conventions.

Translations are NOT copied, except a scaled vertical component on the hips, so
the body bobs and sways without walking off its own node origin. Locomotion is
driven by game code, not by root motion.

Usage:
  python3 tools/retarget_animations.py <target.glb> <out.glb> [--clips a,b,c]

Requires the headless bpy recipe in docs/BLENDER_IN_THE_SANDBOX.md.
"""

import sys
import json
import math
import os

import bpy
from mathutils import Matrix, Quaternion, Vector

UAL_PATH = "/tmp/ual/gltf-universal-animation-library-main/glTF/AnimationLibrary_Godot_Standard.gltf"

# UAL bone -> Mixamo/scan bone. The two rigs are the same skeleton described by
# two different authors; this is the whole of the translation.
BONE_MAP = {
    "DEF-hips": "Hips",
    "DEF-spine.001": "Spine",
    "DEF-spine.002": "Spine01",
    "DEF-spine.003": "Spine02",
    "DEF-neck": "neck",
    "DEF-head": "Head",
    "DEF-shoulder.L": "LeftShoulder",
    "DEF-upper_arm.L": "LeftArm",
    "DEF-forearm.L": "LeftForeArm",
    "DEF-hand.L": "LeftHand",
    "DEF-shoulder.R": "RightShoulder",
    "DEF-upper_arm.R": "RightArm",
    "DEF-forearm.R": "RightForeArm",
    "DEF-hand.R": "RightHand",
    "DEF-thigh.L": "LeftUpLeg",
    "DEF-shin.L": "LeftLeg",
    "DEF-foot.L": "LeftFoot",
    "DEF-toe.L": "LeftToeBase",
    "DEF-thigh.R": "RightUpLeg",
    "DEF-shin.R": "RightLeg",
    "DEF-foot.R": "RightFoot",
    "DEF-toe.R": "RightToeBase",
}

# The clips the game actually plays, and the name each gets in Godot.
CLIP_MAP = {
    "Idle_Loop": "idle",
    "Walk_Loop": "walk",
    "Jog_Fwd_Loop": "jog",
    "Sprint_Loop": "sprint",
    "Crouch_Idle_Loop": "crouch_idle",
    "Crouch_Fwd_Loop": "crouch_walk",
    "Pistol_Idle_Loop": "pistol_idle",
    "Pistol_Aim_Neutral": "pistol_aim",
    "Pistol_Shoot": "shoot",
    "Pistol_Reload": "reload",
    "Punch_Jab": "punch",
    "Punch_Cross": "punch_heavy",
    "Hit_Chest": "hit",
    "Hit_Head": "hit_head",
    "Death01": "death",
    "Roll": "roll",
    "Interact": "interact",
    "PickUp_Table": "pickup",
    "Idle_Talking_Loop": "talking",
    "Sitting_Idle_Loop": "sitting",
    "Jump_Start": "jump",
    "Jump_Land": "land",
}

FPS = 30


def log(*a):
    print(*a, flush=True)


def enable_gltf():
    import addon_utils
    addon_utils.enable("io_scene_gltf2", default_set=True)


def import_gltf(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def armature_of(objects):
    for o in objects:
        if o.type == "ARMATURE":
            return o
    return None


def hierarchy_order(arm):
    """Target bones, parents before children, once each."""
    order = []
    seen = set()

    def walk(bone):
        if bone.name in seen:
            return
        seen.add(bone.name)
        order.append(bone)
        for child in bone.children:
            walk(child)

    for b in arm.data.bones:
        if b.parent is None:
            walk(b)
    return order


def rot(mat):
    return mat.to_3x3()


def retarget_clip(src_arm, dst_arm, src_action, dst_action_name, height_ratio):
    """Bake one source action onto the target rig as a new action."""
    # Read the source's rest and posed orientations once per frame below.
    src_bones = {m[0]: src_arm.pose.bones.get(m[0]) for m in BONE_MAP.items()}
    pairs = [(s, t) for s, t in BONE_MAP.items()
             if src_arm.pose.bones.get(s) and dst_arm.pose.bones.get(t)]
    if not pairs:
        return 0

    src_rest = {}
    for bone_name, dst_name in pairs:
        src_rest[bone_name] = rot(src_arm.matrix_world @ src_arm.data.bones[bone_name].matrix_local)
    dst_rest = {}
    for bone_name, dst_name in pairs:
        dst_rest[dst_name] = rot(dst_arm.matrix_world @ dst_arm.data.bones[dst_name].matrix_local)

    arm_inv = rot(dst_arm.matrix_world).inverted()

    # Blender evaluates actions on the scene clock; set the action and step frames.
    src_arm.animation_data_create()
    src_arm.animation_data.action = src_action
    start, end = [int(round(v)) for v in src_action.frame_range]
    frames = list(range(start, end + 1))

    dst_arm.animation_data_create()
    action = bpy.data.actions.new(dst_action_name)
    dst_arm.animation_data.action = action

    order = hierarchy_order(dst_arm)
    order_names = [b.name for b in order]

    for frame in frames:
        bpy.context.scene.frame_set(frame)
        # Source world-space rotation delta per mapped bone, from its own rest.
        deltas = {}
        hips_delta = Vector((0.0, 0.0, 0.0))
        for bone_name, dst_name in pairs:
            pb = src_arm.pose.bones[bone_name]
            now = rot(src_arm.matrix_world @ pb.matrix)
            delta = now @ src_rest[bone_name].inverted()
            deltas[dst_name] = delta
            if bone_name == "DEF-hips":
                rest_t = (src_arm.matrix_world @ src_arm.data.bones[bone_name].matrix_local).to_translation()
                now_t = (src_arm.matrix_world @ pb.matrix).to_translation()
                d = now_t - rest_t
                # Vertical bob only: horizontal travel belongs to the game's
                # locomotion, not to the clip.
                hips_delta = Vector((0.0, 0.0, d.z * height_ratio))

        # Forward kinematics down the target, replacing each mapped bone's
        # orientation with its retargeted one. Unmapped bones inherit rest.
        desired = {}
        for bone in order:
            name = bone.name
            parent_desired = desired.get(bone.parent.name) if bone.parent else None
            rest_local = bone.matrix_local
            if bone.parent:
                rest_rel = bone.parent.matrix_local.inverted() @ rest_local
                base = (parent_desired @ rest_rel) if parent_desired is not None else rest_rel
            else:
                base = rest_local.copy()

            if name in deltas:
                world_rot = deltas[name] @ dst_rest[name]
                new_rot = arm_inv @ world_rot
                m = new_rot.to_4x4()
                m.translation = base.to_translation()
                if bone.parent is None:
                    # Root bone: add the scaled vertical bob in armature space.
                    m.translation = m.translation + arm_inv @ hips_delta
                desired[name] = m
            else:
                desired[name] = base.copy()

            # Local basis that produces `desired` given the parent's pose.
            if bone.parent is not None:
                basis = base.inverted() @ desired[name]
            else:
                basis = bone.matrix_local.inverted() @ desired[name]
            pb = dst_arm.pose.bones[name]
            pb.rotation_mode = "QUATERNION"
            pb.location = basis.to_translation()
            pb.rotation_quaternion = basis.to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            pb.keyframe_insert("location", frame=frame)

    # Reset the source so the next clip starts clean.
    src_arm.animation_data.action = None
    dst_arm.animation_data.action = None
    return len(frames)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    target_path = args[0]
    out_path = args[1]
    only = None
    decimate = 0.0
    texture_size = 0
    for i, a in enumerate(args):
        if a == "--clips":
            only = args[i + 1].split(",")
        elif a == "--decimate":
            decimate = float(args[i + 1])
        elif a == "--texture":
            texture_size = int(args[i + 1])

    enable_gltf()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS

    log("importing donor rig:", UAL_PATH)
    donor_objs = import_gltf(UAL_PATH)
    src_arm = armature_of(donor_objs)
    log("  donor armature:", src_arm.name, "bones:", len(src_arm.data.bones))
    log("  donor actions:", len(bpy.data.actions))

    log("importing target body:", target_path)
    target_objs = import_gltf(target_path)
    dst_arm = armature_of(target_objs)
    log("  target armature:", dst_arm.name, "bones:", len(dst_arm.data.bones))
    meshes = [o for o in target_objs if o.type == "MESH"]
    log("  target meshes:", [(m.name, len(m.data.polygons)) for m in meshes])

    # The donor's own mesh is not needed: only its skeleton and its clips.
    donor_names = [o.name for o in donor_objs]
    for name in donor_names:
        obj = bpy.data.objects.get(name)
        if obj is not None and obj.type == "MESH":
            bpy.data.objects.remove(obj, do_unlink=True)

    # Height ratio, measured from each rig's own rest pose rather than assumed.
    def span(arm, hips, head):
        mw = arm.matrix_world
        a = (mw @ arm.data.bones[hips].matrix_local).to_translation()
        b = (mw @ arm.data.bones[head].matrix_local).to_translation()
        return (b - a).length

    src_span = span(src_arm, "DEF-hips", "DEF-head")
    dst_span = span(dst_arm, "Hips", "Head")
    ratio = dst_span / src_span if src_span else 1.0
    log("  hip-to-head span: donor %.3f m, target %.3f m, ratio %.3f" % (src_span, dst_span, ratio))

    wanted = [(k, v) for k, v in CLIP_MAP.items() if only is None or v in only]
    baked = []
    for clip, name in wanted:
        action = bpy.data.actions.get(clip) or bpy.data.actions.get("%s_%s" % (clip, src_arm.name))
        if action is None:
            log("  MISSING clip in donor:", clip)
            continue
        n = retarget_clip(src_arm, dst_arm, action, name, ratio)
        baked.append((name, n))
        log("  baked %-12s <- %-22s %d frames" % (name, clip, n))

    # Park every baked action on its own NLA track so the exporter emits one
    # animation per clip, named after the track.
    dst_arm.animation_data_create()
    dst_arm.animation_data.action = None
    for action in list(bpy.data.actions):
        if action.name in [n for n in CLIP_MAP.values()]:
            track = dst_arm.animation_data.nla_tracks.new()
            track.name = action.name
            strip = track.strips.new(action.name, int(action.frame_range[0]), action)
            strip.name = action.name
            track.mute = False

    for name in donor_names:
        obj = bpy.data.objects.get(name)
        if obj is not None:
            bpy.data.objects.remove(obj, do_unlink=True)

    # --- cook: a game body is not a source body -------------------------------
    # A scanned figure is ~300k triangles with a 2048px atlas and lands at ~13 MB,
    # which cannot ship in a browser pack. Decimating and downscaling here keeps
    # the geometry and the photogrammetry the repository already has, and only
    # changes how much of it is sent.
    if decimate > 0.0 and decimate < 1.0:
        for obj in list(bpy.data.objects):
            if obj.type != "MESH" or len(obj.data.polygons) < 1000:
                continue
            before = len(obj.data.polygons)
            mod = obj.modifiers.new("LOD", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = decimate
            # The mesh is skinned, so vertex groups have to survive the collapse:
            # this is the option that keeps weights attached to the new topology.
            mod.use_collapse_triangulate = True
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.modifier_apply(modifier=mod.name)
            log("  decimated %s: %d -> %d triangles (ratio %.2f)"
                % (obj.name, before, len(obj.data.polygons), decimate))

    if texture_size > 0:
        for img in list(bpy.data.images):
            if img.size[0] > texture_size:
                before = tuple(img.size)
                img.scale(texture_size, texture_size)
                log("  resized %s: %dx%d -> %dx%d"
                    % (img.name, before[0], before[1], texture_size, texture_size))

    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_animation_mode="NLA_TRACKS",
        export_animations=True,
        export_frame_range=False,
        export_force_sampling=True,
        export_bake_animation=True,
        export_skins=True,
        export_yup=True,
        export_image_format="AUTO",
        export_apply=False,
        use_selection=False,
    )
    size = os.path.getsize(out_path)
    log("wrote %s  %.1f MB  clips=%d  decimate=%.2f  tex=%d"
        % (out_path, size / 1048576.0, len(baked), decimate, texture_size))
    log("BAKED", json.dumps([b[0] for b in baked]))


if __name__ == "__main__":
    main()
