"""Author Marcus's animation set in Blender and export it with the rig.

V10 needs a character that can walk, run, idle, attack and react. Rather than shipping a character whose
"animation" is a sliding mesh, this script keys the actual armature: every clip is real bone rotation over
time, baked as glTF animation so Godot's AnimationPlayer drives the skeleton.

Clips authored:
  Idle       breathing loop, weight shift, small head turn
  Walk       two-step cycle with opposing arm swing and hip rotation
  Run        longer stride, forward lean, bigger arm swing
  Attack     wind-up, strike across the body, recovery
  Hit        recoil from the spine, head snap
  Death      collapse to the ground

Each clip is built from the same 17-bone rig the game already imports, so the animation names match what
`player_controller.gd` looks for and what `enemy.gd` can drive.

    LD_LIBRARY_PATH=/tmp/bpylibs python3 tools/pipeline/gen_marcus_animations.py --out game/assets/models
"""
from __future__ import annotations

import argparse
import json
import math
import os
import struct
import sys

import bpy
from mathutils import Euler, Vector

FPS = 24

# The rig's bone names, matching build_rig() in gen_ashfield_assets.py.
BONES = ["root", "pelvis", "spine", "chest", "head",
         "thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r",
         "upperarm_l", "forearm_l", "hand_l", "upperarm_r", "forearm_r", "hand_r"]


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(name, rgba, rough=0.85):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Roughness"].default_value = rough
    return m


def box(name, size, loc, material):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    ob.data.materials.append(material)
    return ob


def build_mesh():
    """Marcus's body, matching the proportions of the rig below."""
    coat = make_material("m_coat", (0.15, 0.18, 0.23, 1.0), 0.85)
    skin = make_material("m_skin", (0.52, 0.39, 0.32, 1.0), 0.7)
    hair = make_material("m_hair", (0.10, 0.09, 0.08, 1.0), 0.9)
    jeans = make_material("m_jeans", (0.19, 0.21, 0.27, 1.0), 0.9)
    boot = make_material("m_boot", (0.08, 0.07, 0.07, 1.0), 0.8)

    parts = []
    parts.append(box("torso", (0.42, 0.24, 0.62), (0, 0, 1.22), coat))
    parts.append(box("hips", (0.34, 0.22, 0.22), (0, 0, 0.90), jeans))
    parts.append(box("neck", (0.12, 0.12, 0.10), (0, 0, 1.58), skin))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.135, location=(0, 0, 1.72), segments=16, ring_count=10)
    head = bpy.context.active_object
    head.name = "head"
    head.data.materials.append(skin)
    parts.append(head)
    parts.append(box("hair", (0.26, 0.26, 0.11), (0, 0.012, 1.80), hair))
    for s, side in ((-1, "l"), (1, "r")):
        parts.append(box(f"upperarm_{side}", (0.12, 0.14, 0.34), (s * 0.27, 0, 1.33), coat))
        parts.append(box(f"forearm_{side}", (0.11, 0.12, 0.32), (s * 0.27, 0.0, 1.00), coat))
        parts.append(box(f"hand_{side}", (0.10, 0.09, 0.13), (s * 0.27, 0.0, 0.80), skin))
        parts.append(box(f"thigh_{side}", (0.16, 0.17, 0.40), (s * 0.10, 0, 0.66), jeans))
        parts.append(box(f"shin_{side}", (0.14, 0.15, 0.36), (s * 0.10, 0, 0.28), jeans))
        parts.append(box(f"boot_{side}", (0.15, 0.26, 0.13), (s * 0.10, 0.045, 0.065), boot))

    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = "MarcusBody"
    return ob


def build_rig():
    """The same 17-bone humanoid the game already imports."""
    bpy.ops.object.armature_add(enter_editmode=True, location=(0, 0, 0))
    arm = bpy.context.active_object
    arm.name = "MarcusRig"
    eb = arm.data.edit_bones
    root = eb[0]
    root.name = "root"
    root.head = (0, 0, 0.0)
    root.tail = (0, 0, 0.12)

    chain = [
        ("pelvis", (0, 0, 0.90), (0, 0, 1.04), "root"),
        ("spine", (0, 0, 1.04), (0, 0, 1.40), "pelvis"),
        ("chest", (0, 0, 1.40), (0, 0, 1.58), "spine"),
        ("head", (0, 0, 1.58), (0, 0, 1.86), "chest"),
    ]
    for side, s in (("l", -1), ("r", 1)):
        chain += [
            (f"thigh_{side}", (s * 0.10, 0, 0.90), (s * 0.10, 0, 0.48), "pelvis"),
            (f"shin_{side}", (s * 0.10, 0, 0.48), (s * 0.10, 0, 0.13), f"thigh_{side}"),
            (f"foot_{side}", (s * 0.10, 0, 0.13), (s * 0.10, 0.21, 0.07), f"shin_{side}"),
            (f"upperarm_{side}", (s * 0.27, 0, 1.52), (s * 0.27, 0, 1.16), "chest"),
            (f"forearm_{side}", (s * 0.27, 0, 1.16), (s * 0.27, 0, 0.84), f"upperarm_{side}"),
            (f"hand_{side}", (s * 0.27, 0, 0.84), (s * 0.27, 0, 0.72), f"forearm_{side}"),
        ]
    for nm, h, t, parent in chain:
        b = eb.new(nm)
        b.head = Vector(h)
        b.tail = Vector(t)
        b.parent = eb[parent]
        b.use_connect = nm not in ("thigh_l", "thigh_r", "upperarm_l", "upperarm_r")
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def new_action(rig, name, frame_end):
    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    if rig.animation_data is None:
        rig.animation_data_create()
    rig.animation_data.action = action
    bpy.context.scene.frame_start = 1
    bpy.context.scene.frame_end = frame_end
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return action


def key(rig, bone, frame, rx=0.0, ry=0.0, rz=0.0, loc=None):
    """Key a bone's rotation (degrees, XYZ) and optionally its location."""
    pb = rig.pose.bones.get(bone)
    if pb is None:
        raise SystemExit(f"KEY FAIL: no bone '{bone}'")
    pb.rotation_mode = "QUATERNION"
    e = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")
    pb.rotation_quaternion = e.to_quaternion()
    pb.keyframe_insert("rotation_quaternion", frame=frame)
    if loc is not None:
        pb.location = Vector(loc)
        pb.keyframe_insert("location", frame=frame)


def clear_pose(rig):
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)


# --------------------------------------------------------------------------- clips

def clip_idle(rig):
    """Breathing loop with a weight shift: 48 frames at 24 fps."""
    new_action(rig, "Idle", 48)
    for f, br in ((1, 0.0), (12, 1.6), (24, 0.0), (36, -1.2), (48, 0.0)):
        key(rig, "spine", f, rx=br)
        key(rig, "chest", f, rx=br * 0.6)
        key(rig, "head", f, rx=-br * 0.4, rz=br * 1.2)
        key(rig, "upperarm_l", f, rx=br * 0.5, rz=3.0)
        key(rig, "upperarm_r", f, rx=br * 0.5, rz=-3.0)
        key(rig, "pelvis", f, rz=br * 0.3)
    for f, sh in ((1, 0.0), (24, 0.012), (48, 0.0)):
        key(rig, "pelvis", f, loc=(sh, 0, 0))
    return "Idle", 48


def clip_walk(rig):
    """Two-step cycle, 32 frames. Legs swing opposite, arms counter-swing."""
    new_action(rig, "Walk", 32)
    # Four pose keys: contact, passing, contact (mirrored), passing (mirrored).
    poses = [
        (1,   {"thigh_l": 24, "shin_l": -8, "thigh_r": -22, "shin_r": -30,
               "upperarm_l": -20, "upperarm_r": 20, "forearm_l": -10, "forearm_r": -12},
             0.0, 3.0),
        (9,   {"thigh_l": 0, "shin_l": -18, "thigh_r": 0, "shin_r": -6,
               "upperarm_l": 0, "upperarm_r": 0, "forearm_l": -14, "forearm_r": -14},
             0.02, 0.0),
        (17,  {"thigh_l": -22, "shin_l": -30, "thigh_r": 24, "shin_r": -8,
               "upperarm_l": 20, "upperarm_r": -20, "forearm_l": -12, "forearm_r": -10},
             0.0, -3.0),
        (25,  {"thigh_l": 0, "shin_l": -6, "thigh_r": 0, "shin_r": -18,
               "upperarm_l": 0, "upperarm_r": 0, "forearm_l": -14, "forearm_r": -14},
             0.02, 0.0),
        (33,  {"thigh_l": 24, "shin_l": -8, "thigh_r": -22, "shin_r": -30,
               "upperarm_l": -20, "upperarm_r": 20, "forearm_l": -10, "forearm_r": -12},
             0.0, 3.0),
    ]
    for f, rots, lift, hip in poses:
        for bone, deg in rots.items():
            key(rig, bone, f, rx=deg)
        key(rig, "pelvis", f, rz=hip, loc=(0, 0, lift))
        key(rig, "chest", f, rz=-hip * 0.5)
        key(rig, "spine", f, rx=2.0)
        key(rig, "head", f, rz=-hip * 0.3)
        # Feet follow the shin so the boot does not stay flat.
        key(rig, "foot_l", f, rx=-rots.get("shin_l", 0) * 0.3)
        key(rig, "foot_r", f, rx=-rots.get("shin_r", 0) * 0.3)
    bpy.context.scene.frame_end = 32
    return "Walk", 32


def clip_run(rig):
    new_action(rig, "Run", 24)
    poses = [
        (1,  {"thigh_l": 42, "shin_l": -16, "thigh_r": -34, "shin_r": -62,
              "upperarm_l": -46, "upperarm_r": 46, "forearm_l": -62, "forearm_r": -70}, 0.0, 5.0),
        (7,  {"thigh_l": 6, "shin_l": -46, "thigh_r": -6, "shin_r": -20,
              "upperarm_l": -8, "upperarm_r": 8, "forearm_l": -74, "forearm_r": -74}, 0.05, 0.0),
        (13, {"thigh_l": -34, "shin_l": -62, "thigh_r": 42, "shin_r": -16,
              "upperarm_l": 46, "upperarm_r": -46, "forearm_l": -70, "forearm_r": -62}, 0.0, -5.0),
        (19, {"thigh_l": -6, "shin_l": -20, "thigh_r": 6, "shin_r": -46,
              "upperarm_l": 8, "upperarm_r": -8, "forearm_l": -74, "forearm_r": -74}, 0.05, 0.0),
        (25, {"thigh_l": 42, "shin_l": -16, "thigh_r": -34, "shin_r": -62,
              "upperarm_l": -46, "upperarm_r": 46, "forearm_l": -62, "forearm_r": -70}, 0.0, 5.0),
    ]
    for f, rots, lift, hip in poses:
        for bone, deg in rots.items():
            key(rig, bone, f, rx=deg)
        key(rig, "pelvis", f, rz=hip, loc=(0, 0, lift))
        key(rig, "spine", f, rx=10.0)          # forward lean
        key(rig, "chest", f, rx=6.0, rz=-hip * 0.6)
        key(rig, "head", f, rx=-8.0)
    bpy.context.scene.frame_end = 24
    return "Run", 24


def clip_attack(rig):
    """Wind-up, strike across the body, recovery: 18 frames."""
    new_action(rig, "Attack", 18)
    # ready
    key(rig, "spine", 1, rz=0)
    key(rig, "upperarm_r", 1, rx=10, rz=-10)
    key(rig, "forearm_r", 1, rx=-40)
    # wind-up: twist away, arm back
    key(rig, "spine", 5, rz=-26)
    key(rig, "chest", 5, rz=-18)
    key(rig, "upperarm_r", 5, rx=-30, rz=-40)
    key(rig, "forearm_r", 5, rx=-80)
    key(rig, "upperarm_l", 5, rx=20, rz=18)
    key(rig, "pelvis", 5, rz=-10)
    key(rig, "head", 5, rz=-14)
    # strike: drive through
    key(rig, "spine", 9, rz=30)
    key(rig, "chest", 9, rz=24)
    key(rig, "upperarm_r", 9, rx=48, rz=34)
    key(rig, "forearm_r", 9, rx=-16)
    key(rig, "upperarm_l", 9, rx=-16, rz=-10)
    key(rig, "pelvis", 9, rz=14)
    key(rig, "head", 9, rz=16)
    # recovery
    key(rig, "spine", 18, rz=0)
    key(rig, "chest", 18, rz=0)
    key(rig, "upperarm_r", 18, rx=10, rz=-10)
    key(rig, "forearm_r", 18, rx=-40)
    key(rig, "upperarm_l", 18, rx=0, rz=0)
    key(rig, "pelvis", 18, rz=0)
    key(rig, "head", 18, rz=0)
    bpy.context.scene.frame_end = 18
    return "Attack", 18


def clip_hit(rig):
    new_action(rig, "Hit", 14)
    key(rig, "spine", 1, rx=0)
    key(rig, "spine", 4, rx=-22, rz=8)
    key(rig, "chest", 4, rx=-14)
    key(rig, "head", 4, rx=18, rz=-10)
    key(rig, "upperarm_l", 4, rx=-24)
    key(rig, "upperarm_r", 4, rx=-18)
    key(rig, "pelvis", 4, rx=8)
    for b in ("spine", "chest", "head", "pelvis"):
        key(rig, b, 14, rx=0, rz=0)
    for b in ("upperarm_l", "upperarm_r"):
        key(rig, b, 14, rx=0)
    bpy.context.scene.frame_end = 14
    return "Hit", 14


def clip_death(rig):
    new_action(rig, "Death", 40)
    key(rig, "root", 1, loc=(0, 0, 0))
    key(rig, "root", 40, loc=(0, 0, -0.75))
    key(rig, "spine", 1, rx=0)
    key(rig, "spine", 20, rx=46)
    key(rig, "spine", 40, rx=78)
    key(rig, "head", 20, rx=30)
    key(rig, "head", 40, rx=44)
    key(rig, "thigh_l", 40, rx=-40)
    key(rig, "thigh_r", 40, rx=-32)
    key(rig, "shin_l", 40, rx=70)
    key(rig, "shin_r", 40, rx=64)
    key(rig, "upperarm_l", 40, rx=30, rz=40)
    key(rig, "upperarm_r", 40, rx=26, rz=-36)
    for pb_name in ("pelvis",):
        key(rig, pb_name, 1)
        key(rig, pb_name, 40, rx=72)
    bpy.context.scene.frame_end = 40
    return "Death", 40


CLIPS = [clip_idle, clip_walk, clip_run, clip_attack, clip_hit, clip_death]


def export(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    # Every action is stashed as an NLA strip so the glTF exporter emits each one as a named animation.
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_apply=True,
        export_yup=True,
        export_skins=True,
        export_bake_animation=True,
    )
    size = os.path.getsize(path) if os.path.exists(path) else 0
    if size < 1024:
        raise SystemExit(f"EXPORT FAIL: {path} only {size} bytes")
    with open(path, "rb") as fh:
        magic, version, total = struct.unpack("<4sII", fh.read(12))
    if magic != b"glTF" or total != size:
        raise SystemExit("EXPORT FAIL: bad GLB header")
    return size


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="game/assets/models")
    args = ap.parse_args(argv[1:])

    reset()
    body = build_mesh()
    rig = build_rig()

    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")

    vgroups = len(body.vertex_groups)
    if vgroups < 8:
        raise SystemExit(f"SKIN FAIL: only {vgroups} vertex groups")

    # Author every clip; each becomes its own Action, and the exporter emits one animation per action.
    made = []
    for fn in CLIPS:
        clear_pose(rig)
        name, end = fn(rig)
        made.append({"name": name, "frames": end, "seconds": round(end / FPS, 3)})

    # Return to the rest pose before export so the bind pose is neutral.
    rig.animation_data.action = None
    clear_pose(rig)
    bpy.context.scene.frame_set(1)

    path = os.path.join(args.out, "marcus_animated.glb")
    size = export(path)

    print(f"ANIM bones={len(rig.data.bones)} vgroups={vgroups} actions={len(made)} bytes={size}")
    for a in made:
        print(f"  CLIP {a['name']:8s} frames={a['frames']:3d} ({a['seconds']}s)")
    man = os.path.join(args.out, "animations_manifest.json")
    with open(man, "w") as fh:
        json.dump({"generated_by": "tools/pipeline/gen_marcus_animations.py",
                   "blender": bpy.app.version_string, "fps": FPS,
                   "bones": len(rig.data.bones), "vertex_groups": vgroups,
                   "clips": made}, fh, indent=2)
    print(f"ANIM wrote {path} and {man}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
