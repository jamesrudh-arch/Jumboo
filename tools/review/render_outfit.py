"""Render a VRM/glTF character's whole body, at several angles, with clothing and textures visible.

The expression renderer proves the face rig exists; it deliberately frames the head, so it cannot
show a single garment. The brief asks a character entry to show its actual clothing, so this tool
frames the whole figure from four angles, then adds a torso close-up and a hands/feet detail, and
reports the garments as the importer split them (one mesh object or material per garment piece).

VRM uses KHR_materials_unlit (MToon). Blender imports that as emission+transparent, which ignores
lights and renders as flat cardboard, so each material is rebuilt as a lit Principled BSDF that
keeps the original base-colour texture. Alpha-clipped pieces (hair cards, lashes, brows) stay
clipped rather than becoming solid slabs.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_outfit.py --in FILE.vrm --out DIR --name vroid_female
"""

import argparse
import json
import math
import os

import bpy
from mathutils import Vector

ANGLES = [("front", 0), ("three_quarter", 40), ("side", 90), ("back", 180)]


def convert_materials():
    """Rebuild unlit VRM materials as lit Principled BSDF, keeping textures and alpha clip."""
    converted = []
    for mat in list(bpy.data.materials):
        if not mat.use_nodes:
            continue
        nt = mat.node_tree
        tex_img = None
        uv_name = None
        for n in nt.nodes:
            if n.bl_idname == "ShaderNodeUVMap" and n.uv_map:
                uv_name = n.uv_map
            if n.bl_idname == "ShaderNodeTexImage" and n.image and tex_img is None:
                tex_img = n.image
        colour = (1, 1, 1, 1)
        emit = next((n for n in nt.nodes if n.bl_idname == "ShaderNodeEmission"), None)
        if emit is not None:
            try:
                colour = tuple(emit.inputs["Color"].default_value)
            except Exception:
                pass
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = 0.62
        bsdf.inputs["Specular IOR Level"].default_value = 0.35
        if tex_img is not None:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = tex_img
            if uv_name:
                uvn = nt.nodes.new("ShaderNodeUVMap")
                uvn.uv_map = uv_name
                nt.links.new(uvn.outputs["UV"], tx.inputs["Vector"])
            nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
            nt.links.new(tx.outputs["Alpha"], bsdf.inputs["Alpha"])
            mat.blend_method = "CLIP"
            mat.shadow_method = "CLIP"
        else:
            bsdf.inputs["Base Color"].default_value = colour
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
        converted.append(mat.name)
    return converted


def drop_non_exported():
    """VRM/glTF files can carry a `glTF_not_exported` collection: helper geometry the exporter was
    told to skip. This VRoid pair ships a radius-1 Icosphere there, which wrecks any bounding-box
    framing of the character. Hide it, and record that it was hidden."""
    dropped = []
    for coll in list(bpy.data.collections):
        if coll.name.startswith("glTF_not_exported"):
            for o in coll.objects:
                o.hide_render = True
                o.hide_set(True)
                dropped.append(o.name)
    return dropped


def skinned_meshes():
    """Meshes that are actually the character: armature-modified, visible."""
    return [o for o in bpy.context.scene.objects
            if o.type == "MESH" and not o.hide_render
            and any(m.type == "ARMATURE" for m in o.modifiers)]


def bounds_of_meshes():
    """Evaluated world bounds — skinned meshes do not follow their object origin."""
    dg = bpy.context.evaluated_depsgraph_get()
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    for o in skinned_meshes():
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        for v in me.vertices:
            w = ev.matrix_world @ v.co
            for i in range(3):
                lo[i] = min(lo[i], w[i])
                hi[i] = max(hi[i], w[i])
        ev.to_mesh_clear()
    return lo, hi


def setup_render(res, samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x = res
    sc.render.resolution_y = int(res * 1.45)
    sc.render.resolution_percentage = 100
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.1
    return sc


def add_lights(height):
    world = bpy.data.worlds.new("body_world")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.22, 0.24, 0.28, 1)
    bg.inputs[1].default_value = 0.9

    key = bpy.data.lights.new("key", type="AREA")
    key.energy = 900.0
    key.size = 2.2
    ko = bpy.data.objects.new("key", key)
    ko.location = (-2.0, -2.6, height * 0.85)
    ko.rotation_euler = (math.radians(72), 0, math.radians(-38))
    bpy.context.scene.collection.objects.link(ko)

    rim = bpy.data.lights.new("rim", type="AREA")
    rim.energy = 700.0
    rim.size = 2.0
    ro = bpy.data.objects.new("rim", rim)
    ro.location = (2.4, 2.2, height * 0.9)
    ro.rotation_euler = (math.radians(70), 0, math.radians(140))
    bpy.context.scene.collection.objects.link(ro)


def add_floor(lo):
    mesh = bpy.data.meshes.new("floor")
    mesh.from_pydata([(-6, -6, lo.z), (6, -6, lo.z), (6, 6, lo.z), (-6, 6, lo.z)], [], [(0, 1, 2, 3)])
    mesh.update()
    mat = bpy.data.materials.new("floor_mat")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.16, 0.17, 0.19, 1)
    bsdf.inputs["Roughness"].default_value = 0.75
    mesh.materials.append(mat)
    ob = bpy.data.objects.new("floor", mesh)
    bpy.context.scene.collection.objects.link(ob)


def camera(res):
    cam_data = bpy.data.cameras.new("cam")
    cam_data.sensor_fit = "VERTICAL"
    cam_data.sensor_height = 36.0
    cam_data.lens = 85.0
    cam = bpy.data.objects.new("cam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam
    return cam


def shoot(cam, target, distance, azimuth, path):
    az = math.radians(azimuth)
    cam.location = target + Vector((math.sin(az), -math.cos(az), 0.02)) * distance
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def garment_report():
    """What the importer actually produced: one entry per mesh object, with its materials."""
    out = []
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.hide_render:
            continue
        out.append({
            "object": o.name,
            "vertices": len(o.data.vertices),
            "polygons": len(o.data.polygons),
            "materials": [s.material.name for s in o.material_slots if s.material],
            "has_shape_keys": bool(o.data.shape_keys),
            "shape_key_count": len(o.data.shape_keys.key_blocks) if o.data.shape_keys else 0,
            "uv_layers": [uv.name for uv in o.data.uv_layers],
        })
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--res", type=int, default=460)
    ap.add_argument("--samples", type=int, default=20)
    args = ap.parse_args()

    src = os.path.abspath(args.src)
    if not os.path.isfile(src):
        raise SystemExit("render_outfit: no such file %s" % src)
    os.makedirs(args.outdir, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

    dropped = drop_non_exported()
    garments = garment_report()
    mats = convert_materials()

    # the model faces away from the default camera after import
    for o in bpy.context.scene.objects:
        if o.parent is None and o.type in ("MESH", "ARMATURE"):
            o.rotation_mode = "XYZ"
            o.rotation_euler = (o.rotation_euler.x, o.rotation_euler.y,
                                o.rotation_euler.z + math.radians(180))

    bpy.context.view_layer.update()
    lo, hi = bounds_of_meshes()
    height = hi.z - lo.z
    center = Vector(((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, lo.z + height * 0.52))
    radius = max(hi.x - lo.x, height) * 0.5

    sc = setup_render(args.res, args.samples)
    add_lights(height)
    add_floor(lo)
    cam = camera(args.res)

    # 85 mm on an explicitly vertical 36 mm sensor: the frame is portrait, so the thing that has to
    # fit is the figure's height. 1.10 leaves a small margin without wasting the frame.
    half_angle = math.atan(18.0 / cam.data.lens)
    dist = (height * 0.5) / math.tan(half_angle) * 1.10
    print("FRAME height=%.3f half_angle=%.4f dist=%.3f" % (height, half_angle, dist))

    shots = []
    for name, az in ANGLES:
        path = os.path.join(args.outdir, "%s_%s.png" % (args.name, name))
        shoot(cam, center, dist, az, path)
        shots.append(os.path.basename(path))
        print("SHOT %s az=%d" % (name, az))

    # torso close-up: proves the garment surface and its texture, not just its silhouette
    torso = Vector((center.x, center.y, lo.z + height * 0.70))
    cam.data.lens = 105.0
    path = os.path.join(args.outdir, "%s_torso.png" % args.name)
    shoot(cam, torso, dist * 0.46, 18, path)
    shots.append(os.path.basename(path))
    print("SHOT torso")

    # hands detail: fingers are where low-poly characters usually give themselves away
    hands = Vector((center.x, center.y, lo.z + height * 0.44))
    path = os.path.join(args.outdir, "%s_hands_hips.png" % args.name)
    shoot(cam, hands, dist * 0.40, 25, path)
    shots.append(os.path.basename(path))
    print("SHOT hands_hips")

    facts = {
        "source": os.path.basename(src),
        "bytes": os.path.getsize(src),
        "materials_rebuilt_as_principled": len(mats),
        "non_exported_helpers_hidden": dropped,
        "meshes": garments,
        "figure_height_m": round(height, 3),
        "shots": shots,
        "lens_mm": [85.0, 105.0],
        "render": {"engine": "CYCLES", "samples": args.samples,
                   "resolution": [args.res, int(args.res * 1.45)]},
    }
    with open(os.path.join(args.outdir, "%s_outfit.json" % args.name), "w") as fh:
        json.dump(facts, fh, indent=2)
    print("OUTFIT %s meshes=%d shots=%d trims=%.3fm" % (args.name, len(garments), len(shots), height))


main()
