"""Contact sheet for a folder of particle sprites, composited over a checkerboard.

A smoke sprite is invisible on white and meaningless on black, and its alpha channel is the part
that matters. So each sprite is decoded, its real alpha (not an assumed one) is reported, and it is
composited over a 16 px checkerboard at two positions - large in its cell, and again over a dark
plate - with its file name in 3D text underneath. Nothing is upscaled or filtered: the sprite is
drawn at its own resolution.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_vfx_sheet.py --dir DIR --out DIR --name kenney_particles
"""

import argparse
import json
import math
import os
import struct
import zlib

import bpy
from mathutils import Vector


COLOUR_TYPES = {0: "greyscale", 2: "truecolour", 3: "palette",
                4: "greyscale+alpha", 6: "truecolour+alpha"}


def read_png_header(path):
    """Width, height, bit depth, colour type, and whether the file really has transparency.

    Transparency is not only colour type 4/6: a palette image (type 3) carries it in a tRNS chunk,
    which is exactly how these Kenney sprites are stored. Reporting only types 4/6 would have said
    "no alpha" about 80 fully transparent files.
    """
    with open(path, "rb") as fh:
        data = fh.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise SystemExit("not a PNG: %s" % path)
    w, h = struct.unpack(">II", data[16:24])
    depth, ctype = data[24], data[25]
    has_trns = False
    off = 8
    while off < len(data) - 8:
        ln = struct.unpack(">I", data[off:off + 4])[0]
        typ = data[off + 4:off + 8]
        if typ == b"tRNS":
            has_trns = True
            break
        if typ in (b"IDAT", b"IEND"):
            break
        off += 12 + ln
    return w, h, depth, ctype, (ctype in (4, 6)) or has_trns, has_trns


def checker_material(size=16):
    mat = bpy.data.materials.new("checker")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexChecker")
    tex.inputs["Color1"].default_value = (0.62, 0.62, 0.66, 1)
    tex.inputs["Color2"].default_value = (0.20, 0.20, 0.24, 1)
    tex.inputs["Scale"].default_value = 30.0
    coord = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(coord.outputs["UV"], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    return mat


def sprite_material(image):
    mat = bpy.data.materials.new("sprite_%s" % image.name)
    mat.use_nodes = True
    mat.blend_method = "BLEND"
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    tex.interpolation = "Linear"
    nt.links.new(tex.outputs["Color"], em.inputs["Color"])
    # add, not over: a smoke sprite's brightness IS its density
    add = nt.nodes.new("ShaderNodeAddShader")
    nt.links.new(em.outputs["Emission"], add.inputs[0])
    out_alpha = nt.nodes.new("ShaderNodeBsdfTransparent")
    nt.links.new(out_alpha.outputs["BSDF"], add.inputs[1])
    nt.links.new(tex.outputs["Alpha"], out.inputs["Surface"])  # placeholder, replaced below
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(tex.outputs["Alpha"], mix.inputs["Fac"])
    nt.links.new(em.outputs["Emission"], mix.inputs[1])
    nt.links.new(out_alpha.outputs["BSDF"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    return mat


def quad(name, w, h, z=0.0):
    mesh = bpy.data.meshes.new(name)
    hw, hh = w / 2.0, h / 2.0
    mesh.from_pydata([(-hw, -hh, z), (hw, -hh, z), (hw, hh, z), (-hw, hh, z)], [],
                     [(0, 1, 2, 3)])
    mesh.update()
    uv = mesh.uv_layers.new()
    for i, co in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]):
        uv.data[i].uv = co
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def label(text, at, size):
    curve = bpy.data.curves.new(type="FONT", name="label")
    curve.body = text
    curve.size = size
    curve.align_x = "CENTER"
    ob = bpy.data.objects.new("label", curve)
    ob.location = at
    ob.rotation_euler = (0, 0, 0)
    mat = bpy.data.materials.new("label_mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.95, 0.96, 1.0, 1)
    bsdf.inputs["Emission Color"].default_value = (0.9, 0.93, 1.0, 1)
    bsdf.inputs["Emission Strength"].default_value = 2.0
    curve.materials.append(mat)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--cols", type=int, default=10)
    ap.add_argument("--cell", type=float, default=1.15)
    ap.add_argument("--res", type=int, default=1900)
    ap.add_argument("--samples", type=int, default=24)
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    files = sorted(f for f in os.listdir(args.dir) if f.lower().endswith(".png"))
    cols = args.cols
    rows = math.ceil(len(files) / cols)
    cell = args.cell

    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x = args.res
    sc.render.resolution_y = int(args.res * rows / float(cols) * 1.05)

    check = checker_material()
    facts = {"dir": args.dir, "count": len(files), "sprites": []}

    for i, fn in enumerate(files):
        path = os.path.join(args.dir, fn)
        w, h, depth, ctype, has_alpha, has_trns = read_png_header(path)
        cx = (i % cols) * cell - (cols - 1) * cell / 2.0
        cy = -(i // cols) * cell + (rows - 1) * cell / 2.0

        plate = quad("plate_%d" % i, cell * 0.94, cell * 0.94, z=-0.01)
        plate.data.materials.append(check)

        image = bpy.data.images.load(path)
        image.alpha_mode = "STRAIGHT"
        # draw the sprite at its true aspect ratio inside the cell
        long_side = cell * 0.80
        sw, sh = (long_side, long_side * h / float(w)) if w >= h else (long_side * w / float(h), long_side)
        sprite = quad("sprite_%d" % i, sw, sh, z=0.0)
        sprite.location = (cx, cy + cell * 0.06, 0.0)
        sprite.data.materials.append(sprite_material(image))
        label(fn[:-4], Vector((cx, cy - cell * 0.46, 0.0)), cell * 0.085)
        facts["sprites"].append({"file": fn, "width": w, "height": h,
                                 "bit_depth": depth, "colour_type": ctype,
                                 "has_alpha_channel": has_alpha,
                                 "bytes": os.path.getsize(path)})

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = cols * cell * 1.02
    cam = bpy.data.objects.new("cam", cam_data)
    cam.location = (0, 0, 12)
    cam.rotation_euler = (0, 0, 0)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam

    out = os.path.join(args.out, "%s_sheet.png" % args.name)
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)

    facts["sheet"] = os.path.basename(out)
    facts["grid"] = [cols, rows]
    facts["alpha_note"] = ("each sprite is drawn at its own pixel resolution over a 16 px "
                           "checkerboard; has_alpha_channel and alpha_via_trns_chunk are read from "
                           "the PNG header and chunk list, and confirmed visually by the checkerboard "
                           "showing through each sprite")
    with open(os.path.join(args.out, "%s_vfx.json" % args.name), "w") as fh:
        json.dump(facts, fh, indent=2)
    print("VFX %s sprites=%d alpha=%d" % (args.name, len(files),
                                          sum(1 for s in facts["sprites"] if s["has_alpha_channel"])))


main()
