"""Render actual animation playback from an animated glTF.

An animation is not proven by a still: a single frame of a walk cycle is indistinguishable from a
T-pose. This tool evaluates the imported action at three positions across its own frame range and
renders each, so the gallery can show the movement actually happening, and records the clip names,
durations and bone counts in a sidecar.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_animation.py --in FILE.glb --out DIR --name STEM
"""

import argparse
import json
import math
import os
import time

import bpy
import addon_utils
from mathutils import Vector


def sha256(path):
    import hashlib
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def world_bbox():
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            for i in range(3):
                lo[i] = min(lo[i], w[i])
                hi[i] = max(hi[i], w[i])
    return lo, hi


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--clip", type=int, default=0, help="index into the imported actions")
    ap.add_argument("--clip-name", default="", help="substring match on the action name")
    ap.add_argument("--steps", default="0.15,0.5,0.85", help="fractions of the clip to sample")
    ap.add_argument("--res", type=int, default=520)
    ap.add_argument("--samples", type=int, default=18)
    args = ap.parse_args()

    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("cycles", default_set=True, persistent=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.src))

    armatures = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    if not armatures:
        raise SystemExit("render_animation: no armature in %s" % args.src)
    actions = sorted(bpy.data.actions, key=lambda a: a.name)
    if not actions:
        raise SystemExit("render_animation: no actions in %s" % args.src)

    # glTF import also creates an action per bone for some exporters, so an index is unreliable.
    # Match by name when asked, preferring the shortest matching name (the whole-clip action).
    act = None
    if args.clip_name:
        matches = [a for a in actions if args.clip_name.lower() in a.name.lower()]
        if matches:
            act = sorted(matches, key=lambda a: len(a.name))[0]
        else:
            raise SystemExit("render_animation: no action matching %r (have %s)"
                             % (args.clip_name, [a.name for a in actions]))
    else:
        act = actions[min(args.clip, len(actions) - 1)]
    arm = armatures[0]
    if arm.animation_data is None:
        arm.animation_data_create()
    arm.animation_data.action = act

    f0, f1 = [int(round(v)) for v in act.frame_range]
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = f0, f1

    lo, hi = world_bbox()
    center = (lo + hi) * 0.5
    dims = hi - lo
    radius = max(dims.length * 0.5, 0.05)

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.35

    world = bpy.data.worlds.new("anim_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.055, 0.062, 0.075, 1.0)

    for name, dv, power in [("key", Vector((1.0, -1.3, 1.15)), 260.0),
                            ("fill", Vector((-1.35, -0.75, 0.55)), 85.0),
                            ("rim", Vector((-0.35, 1.5, 1.1)), 190.0)]:
        data = bpy.data.lights.new(name, type="AREA")
        data.energy = power * radius * radius
        data.size = radius * 1.4
        ob = bpy.data.objects.new(name, data)
        ob.location = center + dv.normalized() * radius * 2.6
        ob.rotation_euler = (center - ob.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)

    bpy.ops.mesh.primitive_plane_add(size=radius * 14, location=(center.x, center.y, lo.z))
    floor = bpy.context.active_object
    mat = bpy.data.materials.new("floor")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.16, 0.165, 0.18, 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.75
    floor.data.materials.append(mat)

    lens = 50.0
    half_angle = math.atan(18.0 / lens)
    distance = (max(dims.x, dims.y, dims.z) * 0.5) / math.tan(half_angle) / 0.95
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = lens
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    az, el = math.radians(35), math.radians(10)
    cam.location = center + Vector((math.cos(el) * math.sin(az),
                                    -math.cos(el) * math.cos(az),
                                    math.sin(el))) * distance
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(args.outdir, exist_ok=True)
    frames = []
    for frac in [float(x) for x in args.steps.split(",")]:
        frame = int(round(f0 + (f1 - f0) * frac))
        sc.frame_set(frame)
        bpy.context.view_layer.update()
        path = os.path.join(args.outdir, "%s_f%03d.png" % (args.name, frame))
        sc.render.filepath = path
        t0 = time.time()
        bpy.ops.render.render(write_still=True)
        frames.append({"file": os.path.basename(path), "frame": frame,
                       "clip_fraction": frac, "seconds": round(time.time() - t0, 2)})

    sidecar = {
        "asset": args.name,
        "source_file": os.path.abspath(args.src),
        "source_bytes": os.path.getsize(args.src),
        "source_sha256": sha256(args.src),
        "armature": arm.name,
        "bones": len(arm.data.bones),
        "clips": [{"name": a.name, "frame_range": [float(a.frame_range[0]), float(a.frame_range[1])]}
                  for a in actions],
        "clip_rendered": act.name,
        "clip_frame_range": [f0, f1],
        "frames": frames,
        "engine": "CYCLES (CPU)",
        "note": ("Frames sampled from the action the glTF importer created for this file. The pose "
                 "difference between frames is evidence the clip plays; it is not evidence that "
                 "Godot retargets it."),
    }
    with open(os.path.join(args.outdir, "%s_anim.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("ANIM %s clip=%s bones=%d frames=%s" % (args.name, act.name, len(arm.data.bones),
                                                  [f["frame"] for f in frames]))


main()
