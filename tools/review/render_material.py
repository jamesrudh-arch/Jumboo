"""Render a PBR material set onto a sphere, and record the real resolution of every map.

A "material" preview has to show the material, not the file list: this imports the set's own
colour, roughness and normal maps into a Principled BSDF, lights a sphere and a floor with it, and
photographs the result. The sidecar records the actual pixel dimensions of each map as read from
the image headers, because "2K" in a folder name is a claim the files do not always honour.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_material.py --set DIR --name NAME --out DIR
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
    """Real pixel dimensions, read from the file header rather than trusted from the name."""
    ext = os.path.splitext(path)[1].lower()
    if ext == ".png":
        with open(path, "rb") as f:
            f.read(16)
            w, h = struct.unpack(">II", f.read(8))
        return w, h
    if ext in (".jpg", ".jpeg"):
        with open(path, "rb") as f:
            f.read(2)
            while True:
                b = f.read(1)
                if not b:
                    return None
                if b != b"\xff":
                    continue
                m = f.read(1)
                while m == b"\xff":
                    m = f.read(1)
                if m in (b"\xc0", b"\xc1", b"\xc2"):
                    f.read(3)
                    h, w = struct.unpack(">HH", f.read(4))
                    return w, h
                ln = struct.unpack(">H", f.read(2))[0]
                f.read(ln - 2)
    return None


def find(set_dir, needle):
    for f in sorted(os.listdir(set_dir)):
        if needle in f and f.lower().endswith((".jpg", ".png")):
            return os.path.join(set_dir, f)
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--set", dest="setdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--res", type=int, default=560)
    ap.add_argument("--samples", type=int, default=28)
    args = ap.parse_args()

    colour = find(args.setdir, "_Color")
    rough = find(args.setdir, "_Roughness")
    normal = find(args.setdir, "_NormalGL")
    if not colour:
        raise SystemExit("render_material: no colour map in %s" % args.setdir)

    maps = {}
    for label, path in (("colour", colour), ("roughness", rough), ("normal_gl", normal)):
        if path:
            w, h = image_size(path) or (None, None)
            maps[label] = {"file": os.path.basename(path), "width": w, "height": h,
                           "bytes": os.path.getsize(path)}

    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("cycles", default_set=True, persistent=True)

    mat = bpy.data.materials.new("review_material")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.8, 0.8, 0.8, 1)

    img = bpy.data.images.load(colour)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])

    if rough:
        rimg = bpy.data.images.load(rough)
        rimg.colorspace_settings.name = "Non-Color"
        rtex = nt.nodes.new("ShaderNodeTexImage")
        rtex.image = rimg
        nt.links.new(rtex.outputs["Color"], bsdf.inputs["Roughness"])

    if normal:
        nimg = bpy.data.images.load(normal)
        nimg.colorspace_settings.name = "Non-Color"
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = nimg
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, segments=64, ring_count=32, location=(0, 0, 1.0))
    ball = bpy.context.active_object
    bpy.ops.object.shade_smooth()
    ball.data.materials.append(mat)

    bpy.ops.mesh.primitive_plane_add(size=14, location=(0, 0, 0))
    floor = bpy.context.active_object
    floor.data.materials.append(mat)

    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = args.samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = args.res
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.2

    world = bpy.data.worlds.new("mat_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.06, 0.07, 0.085, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.4

    for name, dv, power in [("key", Vector((1.0, -1.2, 1.3)), 320.0),
                            ("rim", Vector((-0.8, 1.4, 0.9)), 220.0)]:
        data = bpy.data.lights.new(name, type="AREA")
        data.energy = power
        data.size = 3.0
        ob = bpy.data.objects.new(name, data)
        ob.location = dv.normalized() * 5.0 + Vector((0, 0, 2.0))
        ob.rotation_euler = (Vector((0, 0, 1)) - ob.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 55
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    target = Vector((0, 0, 1.0))
    az = math.radians(28)
    cam.location = target + Vector((math.sin(az), -math.cos(az), 0.28)).normalized() * 4.6
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(args.outdir, exist_ok=True)
    path = os.path.join(args.outdir, "%s.png" % args.name)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)

    sidecar = {
        "asset": args.name,
        "set_dir": args.setdir,
        "maps": maps,
        "render": {"engine": "CYCLES CPU", "samples": args.samples, "resolution": args.res},
        "godot_material": next((os.path.basename(f) for f in os.listdir(args.setdir)
                                if f.endswith(".tres")), None),
        "note": ("Colour/roughness/normal maps applied to a Principled BSDF and photographed on a "
                 "sphere and floor. Resolution is read from the file headers, not the folder name."),
    }
    with open(os.path.join(args.outdir, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("MATERIAL %s maps=%d colour=%s" % (args.name, len(maps),
                                             maps.get("colour", {}).get("file")))


main()
