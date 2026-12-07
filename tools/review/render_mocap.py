"""Render a BVH motion capture clip as a skeleton that exactly follows the captured motion.

A BVH file is text; a render of it is only evidence if the geometry you see is driven by the
captured data. Two ways to do that are tempting and both lie:

  * render the imported armature in the viewport — armatures do not render in Cycles at all;
  * re-parent a body mesh with automatic weights — on a captured skeleton whose bones sit outside
    the mesh, most vertices get no weight and the body tears apart.

So this builds a bone-shaped solid for every imported bone and, for each sampled frame, copies that
bone's *posed world-space head and tail* straight onto it, then renders. Segment positions are the
mocap's own joint positions, with no weighting, no IK and no smoothing in between.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_mocap.py --bvh FILE.bvh --out DIR --name STEM
"""

import argparse
import json
import math
import os

import bpy
import addon_utils
from mathutils import Vector


def build_bone_solids(arm):
    """One tapered solid per bone, sized to the bone's own rest length."""
    solids = []
    mat = bpy.data.materials.new("bone_material")
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.78, 0.80, 0.85, 1)
    b.inputs["Roughness"].default_value = 0.4

    for bone in arm.data.bones:
        length = bone.length
        if length <= 0.0005:
            continue
        r = max(min(length * 0.16, 0.035), 0.008)
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r * 0.72, depth=length, vertices=8)
        ob = bpy.context.active_object
        ob.name = "solid_" + bone.name
        ob.data.materials.append(mat)
        solids.append((bone.name, ob))

    # a joint ball at the root so the pelvis reads as a body, not a floating stick
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.09, segments=16, ring_count=10)
    root = bpy.context.active_object
    root.name = "solid_joint_root"
    root.data.materials.append(mat)
    solids.append(("__root__", root))
    return solids


def place(arm, name, ob):
    """Copy a bone's posed world-space segment onto its solid."""
    pb = arm.pose.bones.get(name)
    if pb is None:
        return False
    head = arm.matrix_world @ pb.head
    tail = arm.matrix_world @ pb.tail
    d = tail - head
    length = d.length
    if length < 1e-5:
        return False
    ob.location = (head + tail) * 0.5
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = d.to_track_quat("Z", "Y")
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bvh", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--steps", default="0.05,0.2,0.35,0.5,0.65,0.8,0.95")
    ap.add_argument("--res", type=int, default=420)
    ap.add_argument("--samples", type=int, default=12)
    ap.add_argument("--azimuth", type=float, default=30.0)
    ap.add_argument("--scale", type=float, default=0.1, help="BVH units (cm) -> metres")
    args = ap.parse_args()

    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("cycles", default_set=True, persistent=True)

    bpy.ops.import_anim.bvh(filepath=os.path.abspath(args.bvh), global_scale=args.scale,
                            use_fps_scale=False)
    arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
    sc = bpy.context.scene

    # The scene range is NOT the clip range: the BVH importer leaves the scene at the default
    # 1..250 while the action it created can be thousands of frames long. Read the action.
    act = None
    if arm.animation_data and arm.animation_data.action:
        act = arm.animation_data.action
    elif bpy.data.actions:
        act = bpy.data.actions[0]
    if act is None:
        raise SystemExit("render_mocap: BVH import produced no action")
    f0, f1 = [int(round(v)) for v in act.frame_range]
    sc.frame_start, sc.frame_end = f0, f1
    fps = sc.render.fps
    duration = (f1 - f0 + 1) / fps if fps else 0.0

    solids = build_bone_solids(arm)
    bone_names = [b.name for b in arm.data.bones]

    # animated bounds over the whole clip, so the camera never clips a punch or a jump
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for f in range(f0, f1 + 1, max(1, (f1 - f0) // 20)):
        sc.frame_set(f)
        bpy.context.view_layer.update()
        for name, ob in solids:
            if name == "__root__":
                continue
            pb = arm.pose.bones.get(name)
            if pb is None:
                continue
            for p in (arm.matrix_world @ pb.head, arm.matrix_world @ pb.tail):
                for i in range(3):
                    lo[i] = min(lo[i], p[i])
                    hi[i] = max(hi[i], p[i])
    center = (lo + hi) * 0.5
    dims = hi - lo

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.25

    world = bpy.data.worlds.new("mocap_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.056, 0.066, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.15

    radius = max(dims.length * 0.5, 0.6)
    for nm, dv, power in [("key", Vector((1.0, -1.2, 1.15)), 260.0),
                          ("fill", Vector((-1.3, -0.7, 0.6)), 90.0),
                          ("rim", Vector((-0.3, 1.4, 1.05)), 190.0)]:
        data = bpy.data.lights.new(nm, type="AREA")
        data.energy = power * radius * radius
        data.size = radius * 1.1
        ob = bpy.data.objects.new(nm, data)
        ob.location = center + dv.normalized() * radius * 2.5
        ob.rotation_euler = (center - ob.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)

    bpy.ops.mesh.primitive_plane_add(size=radius * 18, location=(center.x, center.y, lo.z - 0.01))
    floor = bpy.context.active_object
    fm = bpy.data.materials.new("floor")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.145, 0.15, 0.165, 1)
    fm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    floor.data.materials.append(fm)

    lens = 50.0
    half_angle = math.atan(18.0 / lens)
    # A travelling clip (a walk crosses the room) makes a static frame either tiny or cropped.
    # Frame a fixed body-sized window instead and follow the pelvis per frame, so every pose
    # reads at the same scale and the ground still shows the travel.
    body_span = 2.1  # metres of world framed top to bottom
    dist = (body_span * 0.5) / math.tan(half_angle) / 0.95
    cd = bpy.data.cameras.new("cam")
    cd.lens = lens
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    az, el = math.radians(args.azimuth), math.radians(6)
    cam_dir = Vector((math.cos(el) * math.sin(az),
                      -math.cos(el) * math.cos(az),
                      math.sin(el)))

    def aim(at):
        cam.location = at + cam_dir * dist
        cam.rotation_euler = (at - cam.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(args.out, exist_ok=True)
    frames = []
    for frac in [float(x) for x in args.steps.split(",")]:
        frame = int(round(f0 + (f1 - f0) * frac))
        sc.frame_set(frame)
        bpy.context.view_layer.update()
        placed = 0
        for name, ob in solids:
            if name == "__root__":
                pb = arm.pose.bones.get("Hips")
                if pb is not None:
                    ob.location = arm.matrix_world @ pb.head
                    ob.scale = (1, 1, 1)
                continue
            if place(arm, name, ob):
                placed += 1
        # follow the pelvis, but keep the frame centred a little above it so the head is not cut
        hips = arm.pose.bones.get("Hips")
        if hips is not None:
            at = arm.matrix_world @ hips.head
            aim(Vector((at.x, at.y, at.z + 0.18)))
        else:
            aim(center)
        path = os.path.join(args.out, "%s_f%03d.png" % (args.name, frame))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        frames.append({"file": os.path.basename(path), "frame": frame,
                       "clip_fraction": frac, "segments_placed": placed})

    sidecar = {
        "asset": args.name,
        "source_file": os.path.abspath(args.bvh),
        "bytes": os.path.getsize(args.bvh),
        "frame_start": f0, "frame_end": f1,
        "frames_total": f1 - f0 + 1,
        "fps": fps,
        "duration_seconds": round(duration, 2),
        "bones": len(bone_names),
        "bone_names": bone_names,
        "segments_per_frame": frames[0]["segments_placed"] if frames else 0,
        "previews": [f["file"] for f in frames],
        "note": ("Every solid is positioned from the posed world-space head/tail of its bone on "
                 "that frame, so the figure is the captured joint motion. No skinning, no IK, no "
                 "smoothing. This proves the clip plays; it does not prove Godot retargets it."),
    }
    with open(os.path.join(args.out, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("MOCAP %s frames=%d duration=%.1fs bones=%d segments=%d rendered=%d"
          % (args.name, f1 - f0 + 1, duration, len(bone_names),
             frames[0]["segments_placed"] if frames else 0, len(frames)))


main()
