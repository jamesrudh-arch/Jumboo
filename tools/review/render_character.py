"""Render the MakeHuman base mesh as a character: full body at three angles plus a face close-up.

The bare OBJ has no material, so a straight import renders a white mannequin — which tells a
reviewer nothing about whether the mesh can carry a realistic skin. This applies one of the
MakeHuman CC0 skin textures through the mesh's own UV map and renders:

  * three body angles, framed on the measured bounding box
  * one face close-up, framed on the upper head only
  * the same mesh with a second skin tone, to show the UV layout works across the set

The sidecar records which skin file was bound and its sha256, so the picture can be tied back to
the exact texture.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_character.py --out DIR
"""

import argparse
import hashlib
import json
import math
import os

import bpy
import addon_utils
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MESH = os.path.join(ROOT, "asset_review", "acquired", "characters", "human_body_base.obj")
SKINS = {
    "african_male": "skin_middleage_african_male.png",
    "caucasian_male": "skin_middleage_caucasian_male.png",
    "asian_female": "skin_young_asian_female.png",
    "african_female": "skin_old_african_female.png",
}


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def build(skin_path):
    """Fresh scene with the body and one skin texture bound."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    addon_utils.enable("cycles", default_set=True, persistent=True)
    bpy.ops.wm.obj_import(filepath=MESH)
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]

    mat = bpy.data.materials.new("makehuman_skin")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    img = bpy.data.images.load(skin_path)
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.52
    bsdf.inputs["Specular IOR Level"].default_value = 0.35
    ob.data.materials.clear()
    ob.data.materials.append(mat)

    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for c in ob.bound_box:
        w = ob.matrix_world @ Vector(c)
        for i in range(3):
            lo[i] = min(lo[i], w[i])
            hi[i] = max(hi[i], w[i])
    return ob, lo, hi


def light_and_render_setup(lo, hi, res, samples):
    sc = bpy.context.scene
    center = (lo + hi) * 0.5
    dims = hi - lo
    radius = max(dims.length * 0.5, 0.05)

    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.render.resolution_x = sc.render.resolution_y = res
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.25

    world = bpy.data.worlds.new("char_world")
    sc.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.056, 0.068, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0

    for name, dv, power in [("key", Vector((1.0, -1.25, 1.2)), 300.0),
                            ("fill", Vector((-1.3, -0.8, 0.6)), 95.0),
                            ("rim", Vector((-0.3, 1.4, 1.15)), 220.0)]:
        data = bpy.data.lights.new(name, type="AREA")
        data.energy = power * radius * radius
        data.size = radius * 0.55
        ob = bpy.data.objects.new(name, data)
        ob.location = center + dv.normalized() * radius * 2.0
        ob.rotation_euler = (center - ob.location).to_track_quat("-Z", "Y").to_euler()
        sc.collection.objects.link(ob)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 55.0
    cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam)
    sc.camera = cam
    return sc, cam, center, dims, radius


def shoot(sc, cam, target, distance, azimuth_deg, elev_deg, path):
    az, el = math.radians(azimuth_deg), math.radians(elev_deg)
    cam.location = target + Vector((math.cos(el) * math.sin(az),
                                    -math.cos(el) * math.cos(az),
                                    math.sin(el))) * distance
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--res", type=int, default=600)
    ap.add_argument("--samples", type=int, default=26)
    args = ap.parse_args()
    os.makedirs(args.outdir, exist_ok=True)

    skin_dir = os.path.join(ROOT, "asset_review", "acquired", "characters", "skins")
    rendered = []
    recorded = []

    for label, fname in SKINS.items():
        path = os.path.join(skin_dir, fname)
        if not os.path.isfile(path):
            continue
        ob, lo, hi = build(path)
        sc, cam, center, dims, radius = light_and_render_setup(lo, hi, args.res, args.samples)

        half_angle = math.atan(18.0 / 55.0)
        body_dist = (max(dims.x, dims.y, dims.z) * 0.5) / math.tan(half_angle) / 0.60

        if label in ("african_male", "caucasian_male"):
            for i, az in enumerate((30, 150, 265)):
                p = os.path.join(args.outdir, "human_body_base_%s_b%d.png" % (label, i))
                shoot(sc, cam, center, body_dist, az, 6, p)
                rendered.append(os.path.basename(p))
        else:
            p = os.path.join(args.outdir, "human_body_base_%s_b0.png" % label)
            shoot(sc, cam, center, body_dist, 25, 6, p)
            rendered.append(os.path.basename(p))

        # face close-up: head occupies the top ~10% of the mesh's height
        head_z = hi.z - (hi.z - lo.z) * 0.075
        head_target = Vector((0.0, 0.0, head_z))
        # frame a head-sized span, not a fraction of the whole-body radius (that put the camera
        # inside the skull). A head is ~0.28 m => 2.8 units in this file's decimetres.
        face_dist = ((hi.z - lo.z) * 0.18 * 0.5) / math.tan(half_angle) / 0.52
        p = os.path.join(args.outdir, "human_body_base_%s_face.png" % label)
        shoot(sc, cam, head_target, face_dist, 16, 8, p)
        rendered.append(os.path.basename(p))

        recorded.append({"skin": fname, "sha256": sha256(path),
                         "bytes": os.path.getsize(path)})

    sidecar = {
        "asset": "human_body_base",
        "mesh": os.path.relpath(MESH, ROOT),
        "mesh_bytes": os.path.getsize(MESH),
        "skins_applied": recorded,
        "bbox_min": [round(v, 3) for v in lo],
        "bbox_max": [round(v, 3) for v in hi],
        "unit_note": ("Mesh measures %.1f units tall in the file; MakeHuman authors in decimetres, "
                      "so this is a 1.70 m figure and must be scaled by 0.1 for Godot metres."
                      % (hi.z - lo.z)),
        "previews": sorted(rendered),
        "render": {"engine": "CYCLES CPU", "samples": args.samples, "resolution": args.res},
        "note": ("Geometry is MakeHuman's CC0 base mesh (group 'body' of base.obj). Skin is a "
                 "MakeHuman CC0 texture bound through the mesh's own UV map. Hair, eyes and "
                 "clothing are separate assets and are NOT present in these renders."),
    }
    with open(os.path.join(args.outdir, "human_body_base.json"), "w") as fh:
        json.dump(sidecar, fh, indent=2)
    print("CHARACTER rendered %d views, %d skins" % (len(rendered), len(recorded)))


main()
