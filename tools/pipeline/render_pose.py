"""Renders the rigged Marcus in a chosen clip at gameplay distance, day and night.

A displacement measurement shows a clip is bound; only an image shows whether the skinning is right. R1.6
1.7 step 7 requires the asset proven at three distances under two lighting states, so this renders the
posed character rather than the rest pose.
"""
import argparse
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def setup_world(night):
    w = bpy.data.worlds.new("W")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    if night:
        bg.inputs[0].default_value = (0.012, 0.016, 0.030, 1)
        bg.inputs[1].default_value = 0.9
    else:
        bg.inputs[0].default_value = (0.44, 0.50, 0.60, 1)
        bg.inputs[1].default_value = 0.9


def add_lights(night):
    key = bpy.data.lights.new("key", "AREA")
    key.energy = 220.0 if night else 900.0
    key.size = 2.2
    ko = bpy.data.objects.new("key", key)
    bpy.context.scene.collection.objects.link(ko)
    ko.location = (2.4, -2.6, 3.0)
    ko.rotation_euler = (math.radians(58), 0, math.radians(42))
    if night:
        key.color = (0.62, 0.74, 1.0)
    fill = bpy.data.lights.new("fill", "AREA")
    fill.energy = 60.0 if night else 260.0
    fill.size = 3.4
    fo = bpy.data.objects.new("fill", fill)
    bpy.context.scene.collection.objects.link(fo)
    fo.location = (-2.6, -1.8, 1.9)
    fo.rotation_euler = (math.radians(74), 0, math.radians(-52))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--asset", default="game/assets/models/marcus_ual.glb",
                    help="GLB or Blender source file to render (supports isolated candidates)")
    ap.add_argument("--clip", default="Walk_Loop")
    ap.add_argument("--bind-pose", action="store_true", help="render neutral armature transforms without playing an animation")
    ap.add_argument("--show-only", default="", help="comma-separated mesh object names to render; other meshes are hidden")
    ap.add_argument("--hide-mesh", action="append", default=[], help="mesh object name to hide (repeatable)")
    ap.add_argument("--disable-armature", action="store_true", help="disable Armature modifiers for mesh-deformation isolation")
    ap.add_argument("--disable-armature-mesh", action="append", default=[],
                    help="disable only a named mesh's Armature modifier (repeatable; keeps mesh visible)")
    ap.add_argument("--frame", type=float, default=0.35, help="fraction of clip length")
    ap.add_argument("--out", default="docs/evidence/character")
    ap.add_argument("--samples", type=int, default=40)
    ap.add_argument("--lighting", choices=("day", "night", "both"), default="both")
    ap.add_argument("--views", default="gameplay,close", help="comma-separated subset of gameplay,close")
    ap.add_argument("--resolution", type=int, default=900)
    ap.add_argument("--tag", default="")
    args = ap.parse_args(sys.argv[1:])

    bpy.ops.wm.read_factory_settings(use_empty=True)
    rigged = os.path.abspath(os.path.join(ROOT, args.asset))
    if rigged.lower().endswith(".blend"):
        bpy.ops.wm.open_mainfile(filepath=rigged)
    else:
        bpy.ops.import_scene.gltf(filepath=rigged)
    arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not arms or not meshes:
        raise RuntimeError(f"asset has no armature or meshes: {rigged}")
    arm = arms[0]
    wanted = {name.strip() for name in args.show_only.split(",") if name.strip()}
    unknown_isolation = set(args.disable_armature_mesh) - {o.name for o in meshes}
    if unknown_isolation:
        raise RuntimeError(f"unknown meshes for armature isolation: {sorted(unknown_isolation)}")
    for mesh_obj in meshes:
        hidden = (bool(wanted) and mesh_obj.name not in wanted) or mesh_obj.name in args.hide_mesh
        mesh_obj.hide_render = hidden
        if args.disable_armature or mesh_obj.name in args.disable_armature_mesh:
            for modifier in mesh_obj.modifiers:
                if modifier.type == "ARMATURE":
                    modifier.show_render = False
                    modifier.show_viewport = False
    visible_meshes = [o for o in meshes if not o.hide_render]
    if not visible_meshes:
        raise RuntimeError("mesh isolation selected no visible mesh")
    body = max(visible_meshes, key=lambda o: len(o.data.polygons))

    act = None
    if not args.bind_pose:
        for a in bpy.data.actions:
            if args.clip in a.name:
                act = a
                break
        if act is None:
            print(f"POSE FAIL: clip {args.clip} not found")
            return 2
    if not arm.animation_data:
        arm.animation_data_create()
    # GLB imports may leave an earlier action's unkeyed transforms in Blender's pose state. Mute all imported
    # NLA tracks and explicitly restore neutral transforms before applying exactly one requested action.
    for track in arm.animation_data.nla_tracks:
        track.mute = True
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.location = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    if args.bind_pose:
        frame = 0
        description = "neutral bind-pose"
    else:
        arm.animation_data.action = act
        if act.slots:
            arm.animation_data.action_slot = act.slots[0]
        fr = act.frame_range
        frame = int(fr[0] + (fr[1] - fr[0]) * args.frame)
        description = f"clip={act.name} frame={frame} of {fr[0]:.0f}-{fr[1]:.0f}"
    bpy.context.scene.frame_set(frame)
    bpy.context.view_layer.update()
    print(f"POSE {description}")

    # Use the union of every actual character mesh. The old renderer framed only Human_export (skin), whose
    # bounds stop around the waist; that cropped the clothed legs and made close shots appear empty.
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for mesh_obj in visible_meshes:
        if mesh_obj.name == "Icosphere":
            continue
        ev = mesh_obj.evaluated_get(dg)
        me = ev.to_mesh()
        pts.extend(ev.matrix_world @ v.co for v in me.vertices)
        ev.to_mesh_clear()
    if len(pts) < 1000:
        raise RuntimeError(f"render bounds invalid: only {len(pts)} evaluated character vertices")
    zmin = min(p.z for p in pts)
    zmax = max(p.z for p in pts)
    h = zmax - zmin
    minimum_h = 0.25 if wanted else 0.8
    if h < minimum_h:
        raise RuntimeError(f"render bounds invalid: visible mesh height only {h:.3f} m (< {minimum_h:.2f})")
    cx = (max(p.x for p in pts) + min(p.x for p in pts)) / 2
    cy = (max(p.y for p in pts) + min(p.y for p in pts)) / 2

    # Ground plane so the feet have contact shadows.
    bpy.ops.mesh.primitive_plane_add(size=14, location=(cx, cy, zmin - 0.002))
    ground = bpy.context.active_object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.10, 0.105, 0.12, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.85
    ground.data.materials.append(gm)

    os.makedirs(os.path.join(ROOT, args.out), exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.render.resolution_x = args.resolution
    sc.render.resolution_y = args.resolution
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"

    tag = args.tag or args.clip
    all_shots = [("gameplay", max(3.2, h * 1.85), h * 0.76, h * 0.52, 50.0),
                 ("close", max(1.55, h * 0.88), h * 0.91, h * 0.86, 65.0)]
    requested_views = {x.strip() for x in args.views.split(",") if x.strip()}
    shots = [x for x in all_shots if x[0] in requested_views]
    if not shots:
        raise RuntimeError(f"no requested camera views matched: {requested_views}")
    lighting = [False, True] if args.lighting == "both" else [args.lighting == "night"]
    for night in lighting:
        add_lights(night)
        setup_world(night)
        for name, dist, cam_z, look_z, lens in shots:
            cam_data = bpy.data.cameras.new("cam")
            cam_data.lens = lens
            cam = bpy.data.objects.new("cam", cam_data)
            bpy.context.scene.collection.objects.link(cam)
            cam.location = (cx + dist * 0.62, cy - dist * 0.78, zmin + cam_z)
            d = Vector((cx, cy, zmin + look_z)) - cam.location
            cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
            print(f"POSECAM shot={name} resolution={args.resolution}x{args.resolution} position={tuple(round(v, 3) for v in cam.location)} "
                  f"target={tuple(round(v, 3) for v in (cx, cy, zmin + look_z))}")
            sc.camera = cam
            mode = "night" if night else "day"
            path = os.path.join(ROOT, args.out, f"marcus_{tag}_{name}_{mode}.png")
            sc.render.filepath = path
            bpy.ops.render.render(write_still=True)
            size = os.path.getsize(path) if os.path.exists(path) else 0
            print(f"POSESHOT {os.path.basename(path)} bytes={size}")
            bpy.data.objects.remove(cam, do_unlink=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
