"""Render genuine previews of acquired assets.

Every preview produced here comes from an actual import of the acquired file by Blender's own
glTF/FBX/OBJ importer. Nothing is drawn from a thumbnail, a vendor product shot or a placeholder:
the harness imports the file, reports what the importer actually found (mesh count, triangles,
material count, image count, armature/bone/animation counts), then photographs that imported scene.

The JSON sidecar written next to every PNG is the evidence: it records the source file, its bytes
and sha256, what the importer reported, and the exact camera/light rig used. A preview without a
sidecar is not evidence and should be treated as missing.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_asset.py --in FILE --out DIR --name STEM

Views are rendered by orbiting the object's own bounding box, so the same rig works for a chair,
a car, a building or a 2 m human without per-asset framing.
"""

import argparse
import hashlib
import json
import math
import os
import sys
import time

import bpy
import addon_utils
from mathutils import Vector


# --- scene reset -----------------------------------------------------------------------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def enable_cycles():
    addon_utils.enable("cycles", default_set=True, persistent=True)


# --- import ----------------------------------------------------------------------------

def import_any(path):
    """Import a file with whichever importer owns its extension. Returns importer name."""
    ext = os.path.splitext(path)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=path)
        return "gltf"
    if ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=path)
        return "fbx"
    if ext == ".obj":
        bpy.ops.wm.obj_import(filepath=path)
        return "obj"
    if ext == ".blend":
        with bpy.data.libraries.load(path) as (src, dst):
            dst.objects = list(src.objects)
        for ob in dst.objects:
            if ob is not None:
                bpy.context.scene.collection.objects.link(ob)
        return "blend"
    raise SystemExit("render_asset: no importer for %s" % ext)


def scene_facts():
    """What the importer actually put in the scene. This is the evidence, not a guess."""
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    armatures = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    tris = 0
    verts = 0
    for o in meshes:
        me = o.data
        verts += len(me.vertices)
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
    bones = sum(len(a.data.bones) for a in armatures)
    actions = sorted({a.name for a in bpy.data.actions})
    images = sorted({i.name for i in bpy.data.images if i.name != "Render Result"})
    mats = sorted({m.name for m in bpy.data.materials})
    return {
        "mesh_objects": len(meshes),
        "armature_objects": len(armatures),
        "vertices": verts,
        "triangles": tris,
        "bones": bones,
        "animations": actions,
        "animation_count": len(actions),
        "materials": mats,
        "material_count": len(mats),
        "images": images,
        "image_count": len(images),
        "skinned_meshes": sum(1 for o in meshes if any(m.type == "ARMATURE" for m in o.modifiers)),
    }


# --- rig -------------------------------------------------------------------------------

def world_bbox():
    """Bounding box of every mesh in the scene, in world space."""
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    found = False
    for o in bpy.context.scene.objects:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            for i in range(3):
                lo[i] = min(lo[i], w[i])
                hi[i] = max(hi[i], w[i])
            found = True
    if not found:
        raise SystemExit("render_asset: scene has no mesh geometry to frame")
    return lo, hi


def setup_world(strength=1.0):
    sc = bpy.context.scene
    world = bpy.data.worlds.new("review_world")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.055, 0.062, 0.075, 1.0)
    bg.inputs[1].default_value = strength


def add_lights(center, radius):
    """Three-point rig scaled to the object, so small props and buildings are both lit."""
    specs = [
        ("key", Vector((1.0, -1.3, 1.15)), 260.0, (1.0, 0.96, 0.90)),
        ("fill", Vector((-1.35, -0.75, 0.55)), 85.0, (0.82, 0.88, 1.0)),
        ("rim", Vector((-0.35, 1.5, 1.1)), 190.0, (1.0, 1.0, 1.0)),
    ]
    for name, direction, power, colour in specs:
        data = bpy.data.lights.new(name, type="AREA")
        data.energy = power * radius * radius
        data.size = radius * 1.4
        data.color = colour
        ob = bpy.data.objects.new(name, data)
        ob.location = center + direction.normalized() * radius * 2.6
        direction_quat = (center - ob.location).to_track_quat("-Z", "Y")
        ob.rotation_euler = direction_quat.to_euler()
        bpy.context.scene.collection.objects.link(ob)


def frame_distance(dims, lens, margin=0.62):
    """Distance at which a box of `dims` fits the square frame for `lens`.

    Framing off the bbox half-diagonal overestimates distance for squat objects and wildly
    under-estimates it for tall ones (a 1.7 m human is 17 units in MakeHuman's decimetres, and a
    diagonal-based rig crops the head clean off). Fit the two larger axes separately instead.
    """
    sensor = 18.0  # half of Blender's 36 mm default sensor
    half_angle = math.atan(sensor / lens)
    biggest = max(dims.x, dims.y, dims.z)
    return (biggest * 0.5) / math.tan(half_angle) / margin


def add_camera(center, dims, azimuth_deg, elevation_deg, lens=50.0):
    cam_data = bpy.data.cameras.new("review_cam")
    cam_data.lens = lens
    cam = bpy.data.objects.new("review_cam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    az = math.radians(azimuth_deg)
    el = math.radians(elevation_deg)
    distance = frame_distance(dims, lens)
    offset = Vector((math.cos(el) * math.sin(az), -math.cos(el) * math.cos(az), math.sin(el)))
    cam.location = center + offset * distance
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    return cam


def add_floor(center, radius, z):
    bpy.ops.mesh.primitive_plane_add(size=radius * 14, location=(center.x, center.y, z))
    floor = bpy.context.active_object
    mat = bpy.data.materials.new("review_floor")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.16, 0.165, 0.18, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.75
    floor.data.materials.append(mat)
    return floor


# --- render ----------------------------------------------------------------------------

def render_view(out_path, res, samples):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = out_path
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.exposure = -0.35
    t0 = time.time()
    bpy.ops.render.render(write_still=True)
    return time.time() - t0


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--views", default="38,140,255")
    ap.add_argument("--elev", default="12")
    ap.add_argument("--res", default="640")
    ap.add_argument("--samples", type=int, default=24)
    ap.add_argument("--floor", action="store_true")
    args = ap.parse_args()

    src = os.path.abspath(args.src)
    if not os.path.isfile(src):
        raise SystemExit("render_asset: no such file %s" % src)
    os.makedirs(args.outdir, exist_ok=True)

    reset_scene()
    enable_cycles()

    t0 = time.time()
    importer = import_any(src)
    import_seconds = time.time() - t0
    facts = scene_facts()

    if facts["mesh_objects"] == 0:
        raise SystemExit("render_asset: importer %s produced no mesh objects" % importer)

    lo, hi = world_bbox()
    center = (lo + hi) * 0.5
    radius = max((hi - lo).length * 0.5, 0.05)

    setup_world()
    add_lights(center, radius)
    if args.floor:
        add_floor(center, radius, lo.z)

    res = int(args.res)
    views = [float(v) for v in args.views.split(",")]
    elev = float(args.elev)
    rendered = []
    for i, az in enumerate(views):
        add_camera(center, hi - lo, az, elev)
        path = os.path.join(args.outdir, "%s_v%d.png" % (args.name, i))
        secs = render_view(path, (res, res), args.samples)
        rendered.append({"file": os.path.basename(path), "azimuth_deg": az,
                         "elevation_deg": elev, "seconds": round(secs, 2)})

    sidecar = {
        "asset": args.name,
        "source_file": src,
        "source_bytes": os.path.getsize(src),
        "source_sha256": sha256(src),
        "importer": importer,
        "import_seconds": round(import_seconds, 2),
        "bpy_version": bpy.app.version_string,
        "engine": "CYCLES (CPU)",
        "samples": args.samples,
        "resolution": res,
        "bbox_min": [round(v, 4) for v in lo],
        "bbox_max": [round(v, 4) for v in hi],
        "facts": facts,
        "views": rendered,
        "note": ("Geometry, materials, textures and skeletal data in this render come from the "
                 "imported source file above. This is a Blender render and says nothing about "
                 "Godot import, mobile performance or device behaviour."),
    }
    with open(os.path.join(args.outdir, "%s.json" % args.name), "w") as fh:
        json.dump(sidecar, fh, indent=2)

    print("RENDERED %s  tris=%d meshes=%d mats=%d imgs=%d bones=%d anims=%d"
          % (args.name, facts["triangles"], facts["mesh_objects"], facts["material_count"],
             facts["image_count"], facts["bones"], facts["animation_count"]))


main()
