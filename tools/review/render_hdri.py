"""Render an HDRI as the sky it actually is: lit world, camera inside the dome.

An HDRI preview that shows a stretched latitude-longitude rectangle is not a lighting review.
This loads the .hdr into the world as the environment texture, points the camera along a chosen
azimuth, and renders a small ground plane so the horizon and the light direction are both visible.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_hdri.py --in FILE.hdr --out DIR --name STEM
"""

import argparse
import json
import math
import os
import struct

import bpy
from mathutils import Vector


def hdr_size(path):
    with open(path, "rb") as f:
        head = f.read(400).decode("ascii", "ignore")
    # last line of the header: "-Y 1024 +X 2048"
    for line in head.splitlines():
        if line.startswith("-Y"):
            parts = line.split()
            try:
                h = int(parts[1])
                w = int(parts[3])
                return w, h
            except (IndexError, ValueError):
                return None, None
    return None, None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--res", type=int, default=560)
    ap.add_argument("--samples", type=int, default=64)
    args = ap.parse_args()

    w, h = hdr_size(args.src)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = 0.6

    world = bpy.data.worlds.new("hdri_world")
    sc.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    env = nt.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(os.path.abspath(args.src))
    nt.links.new(env.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    bg.inputs["Strength"].default_value = 1.0

    # a wet-looking ground plane so the horizon reads
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    floor = bpy.context.active_object
    mat = bpy.data.materials.new("ground")
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.05, 0.05, 0.055, 1)
    b.inputs["Roughness"].default_value = 0.32
    floor.data.materials.append(mat)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 18  # wide, so the sky fills most of the frame
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.location = Vector((0, 0, 1.6))
    target = Vector((0, -12, 2.2))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(args.outdir, exist_ok=True)
    path = os.path.join(args.outdir, "%s.png" % args.name)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

    sidecar = {
        "asset": args.name,
        "source_file": os.path.abspath(args.src),
        "width": w, "height": h,
        "bytes": os.path.getsize(args.src),
        "format": "Radiance HDR (RGBE)",
        "render": {"engine": "CYCLES CPU", "samples": args.samples, "resolution": args.res},
        "note": ("The .hdr is the world environment for this render, so the lighting and horizon "
                 "shown come from the file itself."),
    }
    with open(os.path.join(args.outdir, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("HDRI %s %sx%s" % (args.name, w, h))


main()
