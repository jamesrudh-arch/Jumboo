"""Render a texture card: the actual PNG, shown flat and unlit, labelled with its real size.

A texture review needs to see the pixels and the resolution. The image is mapped onto an unlit
plane at 1:1 aspect so nothing is re-sampled or tinted, and a text object beside it prints the
filename and the dimensions read from the PNG header.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_texture.py --in FILE.png --out DIR --name STEM
"""

import argparse
import json
import os
import struct

import bpy


def png_size(path):
    with open(path, "rb") as f:
        f.read(16)
        return struct.unpack(">II", f.read(8))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--res", type=int, default=560)
    ap.add_argument("--samples", type=int, default=8)
    args = ap.parse_args()

    w, h = png_size(args.src)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "Standard"  # show the texture as stored, no tone mapping

    world = bpy.data.worlds.new("tex_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.10, 0.11, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0

    img = bpy.data.images.load(os.path.abspath(args.src))
    mat = bpy.data.materials.new("texture_card")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], emit.inputs["Color"])
    nt.links.new(emit.outputs["Emission"], out.inputs["Surface"])

    aspect = w / float(h)
    bpy.ops.mesh.primitive_plane_add(size=1.0, location=(0, 0, 0))
    plane = bpy.context.active_object
    plane.scale = (aspect, 1.0, 1.0)
    plane.data.materials.append(mat)

    bpy.ops.object.text_add(location=(0, -0.78, 0.01))
    txt = bpy.context.active_object
    txt.data.body = "%s   %d x %d px" % (os.path.basename(args.src), w, h)
    txt.data.size = 0.062
    txt.data.align_x = "CENTER"
    tmat = bpy.data.materials.new("label")
    tmat.use_nodes = True
    tbsdf = tmat.node_tree.nodes["Principled BSDF"]
    tbsdf.inputs["Base Color"].default_value = (0.92, 0.92, 0.94, 1)
    tbsdf.inputs["Emission Color"].default_value = (0.92, 0.92, 0.94, 1)
    tbsdf.inputs["Emission Strength"].default_value = 1.0
    txt.data.materials.append(tmat)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = max(aspect, 1.0) * 1.28
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    cam.location = (0, 0, 5)
    sc.camera = cam

    os.makedirs(args.outdir, exist_ok=True)
    path = os.path.join(args.outdir, "%s.png" % args.name)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

    sidecar = {
        "asset": args.name,
        "source_file": os.path.abspath(args.src),
        "width": w, "height": h,
        "bytes": os.path.getsize(args.src),
        "aspect": round(aspect, 4),
        "note": "Flat unlit reproduction of the source PNG at its stored resolution.",
    }
    with open(os.path.join(args.outdir, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("TEXTURE %s %dx%d" % (args.name, w, h))


main()
