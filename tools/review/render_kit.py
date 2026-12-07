"""Render every piece of a modular kit: one labelled sheet, plus one image per piece.

A modular kit is only usable if you can see the pieces and read their names, so this lays the whole
folder out on a grid, puts each piece's file name in front of it as real 3D text, and renders the
sheet. It also renders each piece on its own, so the gallery can show a named asset rather than a
crowd. Both come from the same imports: nothing is copied from a thumbnail.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_kit.py --dir DIR --out OUTDIR --name kenney_furniture
"""

import argparse
import json
import math
import os

import bpy
from mathutils import Vector


def reset(res, samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = 0.0
    world = bpy.data.worlds.new("kit_world")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.16, 0.18, 0.22, 1)
    bg.inputs[1].default_value = 1.25
    return sc


def bounds(objects):
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in objects:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            for i in range(3):
                lo[i] = min(lo[i], w[i])
                hi[i] = max(hi[i], w[i])
    return lo, hi


def import_piece(path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.context.scene.objects if o not in before]


def label(text, at, size):
    curve = bpy.data.curves.new(type="FONT", name="label")
    curve.body = text
    curve.size = size
    curve.align_x = "CENTER"
    ob = bpy.data.objects.new("label", curve)
    ob.location = at
    ob.rotation_euler = (math.radians(90), 0, 0)
    mat = bpy.data.materials.new("label_mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.85, 0.90, 1.0, 1)
    bsdf.inputs["Emission Color"].default_value = (0.85, 0.90, 1.0, 1)
    bsdf.inputs["Emission Strength"].default_value = 1.4
    curve.materials.append(mat)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def camera_at(center, radius, azimuth, elevation, lens=42.0):
    data = bpy.data.cameras.new("cam")
    data.lens = lens
    cam = bpy.data.objects.new("cam", data)
    bpy.context.scene.collection.objects.link(cam)
    az, el = math.radians(azimuth), math.radians(elevation)
    cam.location = center + Vector((math.cos(el) * math.sin(az),
                                    -math.cos(el) * math.cos(az),
                                    math.sin(el))) * radius
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    return cam


def key_lights(center, radius):
    # Area-light power has to follow distance squared, or a 0.15 m speaker and an 8 m kit sheet
    # cannot share one rig: at radius r the lamps sit ~0.9r away, so scale power by r^2.
    scale = max(radius, 0.25) ** 2
    for (dx, dy, dz, power) in ((-1.1, -1.0, 1.4, 130), (1.2, 0.4, 1.1, 80), (0.0, -1.3, 0.5, 45)):
        light = bpy.data.lights.new("key", type="AREA")
        light.energy = power * scale
        light.size = radius * 1.6
        ob = bpy.data.objects.new("key", light)
        ob.location = center + Vector((dx, dy, dz)) * radius * 0.9
        ob.rotation_euler = (center - ob.location).to_track_quat("-Z", "Y").to_euler()
        bpy.context.scene.collection.objects.link(ob)


def render_sheet(files, dirpath, outdir, name, res, samples, cols):
    sc = reset(res, samples)
    sc.render.resolution_x = res
    sc.render.resolution_y = int(res * 0.70)
    rows = math.ceil(len(files) / cols)
    cell = 2.05
    placed = []
    normalised = []
    for i, fn in enumerate(files):
        cx = (i % cols - (cols - 1) / 2.0) * cell
        cy = -(i // cols - (rows - 1) / 2.0) * cell
        objs = import_piece(os.path.join(dirpath, fn))
        bpy.context.view_layer.update()
        lo, hi = bounds(objs)
        # Identification sheet: every piece is normalised to a 0.72 m footprint so a 1 m wall cube
        # and a 0.15 m speaker are both legible. The real size of each piece is measured and
        # printed on its own card; this sheet is only for recognising pieces.
        span = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, 0.05)
        k = 0.72 / span
        if abs(k - 1.0) > 0.01:
            normalised.append(fn[:-4])
        for o in objs:
            if o.parent is None:
                o.location = (cx, cy, 0.0)
                o.scale = (k, k, k)
        bpy.context.view_layer.update()  # matrix_world is stale until the view layer updates
        lo2, hi2 = bounds(objs)
        placed.append((fn, cx, cy, lo2, hi2))
        label(fn[:-4], Vector((cx, cy - 0.78, 0.01)), 0.115)

    lo = Vector((min(p[3].x for p in placed), min(p[3].y for p in placed), 0))
    hi = Vector((max(p[4].x for p in placed), max(p[4].y for p in placed), 0.9))
    center = (lo + hi) * 0.5
    radius = max(hi.x - lo.x, hi.y - lo.y) * 1.02
    print("SHEET-FRAME lo=%s hi=%s center=%s radius=%.3f"
          % ([round(v, 2) for v in lo], [round(v, 2) for v in hi],
             [round(v, 2) for v in center], radius))
    key_lights(center, radius)
    camera_at(center, radius, 0, 52, lens=30.0)
    path = os.path.join(outdir, "%s_sheet.png" % name)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("SHEET %s pieces=%d" % (name, len(files)))
    return {
        "sheet": os.path.basename(path),
        "pieces": len(files),
        "grid": [cols, rows],
        "labels": "file name under each piece (3D text, not an overlay)",
        "scale_note": "pieces normalised to a 0.72 m footprint for legibility; per-piece size_m on "
                      "each piece record is the real measured size",
        "normalised_pieces": len(normalised) if 'normalised' in dir() else None,
    }


def render_piece(path, outdir, name, res, samples):
    sc = reset(res, samples)
    sc.render.resolution_x = res
    sc.render.resolution_y = int(res * 0.78)
    objs = import_piece(path)
    bpy.context.view_layer.update()
    lo, hi = bounds(objs)
    center = (lo + hi) * 0.5
    size = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z, 0.1)
    key_lights(center, size)
    camera_at(center, size * 2.35, 34, 20, lens=52.0)
    out = os.path.join(outdir, "%s.png" % name)
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    tris = 0
    for o in objs:
        if o.type == "MESH":
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
    return {"file": os.path.basename(out),
            "size_m": [round(hi.x - lo.x, 3), round(hi.y - lo.y, 3), round(hi.z - lo.z, 3)],
            "triangles": tris,
            "meshes": len([o for o in objs if o.type == "MESH"])}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--res", type=int, default=320)
    ap.add_argument("--samples", type=int, default=14)
    ap.add_argument("--cols", type=int, default=8)
    ap.add_argument("--sheet-res", type=int, default=1500)
    ap.add_argument("--sheet-samples", type=int, default=28)
    ap.add_argument("--skip-pieces", action="store_true")
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    files = sorted(f for f in os.listdir(args.dir) if f.endswith(".glb"))
    facts = {"kit": args.name, "dir": args.dir, "piece_count": len(files), "pieces": []}

    if not args.skip_pieces:
        for fn in files:
            stem = "%s_%s" % (args.name, fn[:-4].lower().replace(" ", "_"))
            facts["pieces"].append(dict(render_piece(os.path.join(args.dir, fn), args.out,
                                                     stem, args.res, args.samples), **{"name": stem}))
            print("PIECE %s" % stem)

    sc = reset(args.sheet_res, args.sheet_samples)
    facts["sheet_facts"] = render_sheet(files, args.dir, args.out, args.name,
                                        args.sheet_res, args.sheet_samples, args.cols)

    with open(os.path.join(args.out, "%s_kit.json" % args.name), "w") as fh:
        json.dump(facts, fh, indent=2)
    print("KIT %s pieces=%d" % (args.name, len(files)))


main()
