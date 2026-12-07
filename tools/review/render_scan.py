"""Render a scanned head with its own colour and detail maps, close enough to judge skin.

A head scan is only worth having if the skin survives the trip into a renderer. This imports the
scan, binds its colour map and its high-resolution detail map as a bump/displacement, and shoots a
face close-up plus a three-quarter view — the framing you need to judge pores, lips and eyelids.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_scan.py --glb F --col COLOR.jpg --disp DISP.jpg \
        --out DIR --name STEM
"""

import argparse
import json
import math
import os
import struct

import bpy
import addon_utils
from mathutils import Vector


def image_size(path):
    ext = os.path.splitext(path)[1].lower()
    if ext == ".png":
        with open(path, "rb") as f:
            f.read(16)
            return struct.unpack(">II", f.read(8))
    if ext in (".jpg", ".jpeg"):
        d = open(path, "rb").read()
        i = 2
        while i < len(d) - 9:
            if d[i] != 0xFF:
                i += 1
                continue
            m = d[i + 1]
            if m in (0xC0, 0xC1, 0xC2):
                h, w = struct.unpack(">HH", d[i + 5:i + 9])
                return w, h
            i += 2 + struct.unpack(">H", d[i + 2:i + 4])[0]
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--glb", required=True)
    ap.add_argument("--col", default="")
    ap.add_argument("--disp", default="")
    ap.add_argument("--normal", dest="nrm", default="")
    ap.add_argument("--out", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--res", type=int, default=600)
    ap.add_argument("--samples", type=int, default=32)
    args = ap.parse_args()

    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("cycles", default_set=True, persistent=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.glb))

    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        raise SystemExit("render_scan: no mesh imported")

    # deterministic transform so the face reads upright and fills the frame
    for ob in meshes:
        ob.rotation_mode = "XYZ"
        ob.rotation_euler = (math.radians(-10), 0, math.radians(0))

    ob = meshes[0]
    mat = bpy.data.materials.new("scan_skin")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.42
    bsdf.inputs["Subsurface Weight"].default_value = 0.06

    maps = {}
    if args.col and os.path.isfile(args.col):
        img = bpy.data.images.load(os.path.abspath(args.col))
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        maps["colour"] = {"file": os.path.basename(args.col), "size": image_size(args.col)}
    if args.nrm and os.path.isfile(args.nrm):
        img = bpy.data.images.load(os.path.abspath(args.nrm))
        img.colorspace_settings.name = "Non-Color"
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        maps["normal"] = {"file": os.path.basename(args.nrm), "size": image_size(args.nrm)}
    if args.disp and os.path.isfile(args.disp):
        img = bpy.data.images.load(os.path.abspath(args.disp))
        img.colorspace_settings.name = "Non-Color"
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.35
        bump.inputs["Distance"].default_value = 0.004
        nt.links.new(tex.outputs["Color"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
        maps["displacement_as_bump"] = {"file": os.path.basename(args.disp),
                                        "size": image_size(args.disp)}

    ob.data.materials.clear()
    ob.data.materials.append(mat)

    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for c in ob.bound_box:
        w = ob.matrix_world @ Vector(c)
        for i in range(3):
            lo[i] = min(lo[i], w[i])
            hi[i] = max(hi[i], w[i])
    center = (lo + hi) * 0.5
    dims = hi - lo
    radius = max(dims.length * 0.5, 0.05)

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.2

    world = bpy.data.worlds.new("scan_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.045, 0.05, 0.06, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.9

    for nm, dv, power in [("key", Vector((0.7, -1.0, 0.75)), 190.0),
                          ("fill", Vector((-1.0, -0.6, 0.25)), 60.0),
                          ("rim", Vector((0.1, 1.0, 0.85)), 150.0)]:
        data = bpy.data.lights.new(nm, type="AREA")
        data.energy = power * radius * radius
        data.size = radius * 0.9
        o = bpy.data.objects.new(nm, data)
        o.location = center + dv.normalized() * radius * 2.2
        o.rotation_euler = (center - o.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(o)

    lens = 65.0
    half = math.atan(18.0 / lens)
    cd = bpy.data.cameras.new("cam")
    cd.lens = lens
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam

    os.makedirs(args.out, exist_ok=True)
    shots = []
    for tag, az, el, fill in (("front", 0, 4, 0.95), ("threequarter", 38, 6, 0.95),
                              ("profile", 78, 2, 0.95), ("skin_detail", 18, 2, 2.1)):
        dist = (max(dims.x, dims.y, dims.z) * 0.5) / math.tan(half) / fill
        a, e = math.radians(az), math.radians(el)
        cam.location = center + Vector((math.cos(e) * math.sin(a),
                                        -math.cos(e) * math.cos(a),
                                        math.sin(e))) * dist
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        path = os.path.join(args.out, "%s_%s.png" % (args.name, tag))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
        shots.append(os.path.basename(path))

    sidecar = {
        "asset": args.name,
        "source_file": os.path.abspath(args.glb),
        "bytes": os.path.getsize(args.glb),
        "triangles": sum(len(o.data.loop_triangles) if o.data.loop_triangles else 0
                         for o in meshes) or None,
        "maps": maps,
        "previews": shots,
        "note": ("Head scan rendered with its own colour map, and its 4096 detail map applied as a "
                 "bump so skin texture is visible. Not retopologised and not rigged."),
    }
    with open(os.path.join(args.out, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("SCAN %s maps=%d shots=%d" % (args.name, len(maps), len(shots)))


main()
