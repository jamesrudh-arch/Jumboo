"""Photograph the inside of an acquired vehicle from explicit eye/target points.

A vehicle preview from outside proves the body shell exists. It says nothing about whether the
cabin, dashboard, seats, steering wheel or door cards are modelled, which is exactly what the
brief asks to see. This tool therefore ignores the object bounding box and places the camera at
caller-supplied eye and target coordinates (metres, glTF Y-up converted to Blender Z-up), so a
shot can be placed *inside* the cabin looking forward over the dash.

Shots are given as  eye_x,eye_y,eye_z:target_x,target_y,target_z:name  with a `|` separator, in
glTF axes (Y up, +Z forward). Every shot is rendered with the interior lights left on and a
fill light attached to the camera so the cabin is not a black box.

    source tools/blender/blender_env.sh
    "$BLENDER_PY" tools/review/render_interior.py --in CAR.glb --out DIR --name ferrari \\
        --shots "0.35,1.2,0.95:0.1,-1.2,0.6:dash|..."
"""

import argparse
import hashlib
import json
import math
import os

import bpy
from mathutils import Vector


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def unhide_all():
    for o in bpy.context.scene.objects:
        o.hide_render = False


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def setup_render(res, samples):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Filmic"
    scene.view_settings.look = "Medium High Contrast"


def setup_world(strength=0.35):
    world = bpy.data.worlds.new("interior_world")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.32, 0.36, 0.42, 1.0)
    bg.inputs[1].default_value = strength


def scene_bounds():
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


def add_sun(lo, hi, energy=3.0):
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", type="SUN"))
    sun.data.energy = energy
    sun.data.angle = math.radians(12)
    sun.rotation_euler = (math.radians(52), 0.0, math.radians(35))
    bpy.context.scene.collection.objects.link(sun)
    return sun


def add_camera(eye, target, lens=24.0):
    """A camera at `eye` (glTF coords) aimed at `target`, plus a fill light riding along with it."""
    # glTF Y-up -> Blender Z-up:  (x, y, z) -> (x, -z, y)
    e = Vector((eye[0], -eye[2], eye[1]))
    t = Vector((target[0], -target[2], target[1]))
    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = lens
    cam_data.clip_start = 0.02
    cam = bpy.data.objects.new("cam", cam_data)
    cam.location = e
    direction = t - e
    rot = direction.to_track_quat("-Z", "Y").to_euler()
    cam.rotation_euler = rot
    bpy.context.scene.collection.objects.link(cam)
    bpy.context.scene.camera = cam

    fill_data = bpy.data.lights.new("fill", type="AREA")
    fill_data.energy = 30.0
    fill_data.size = 1.2
    fill = bpy.data.objects.new("fill", fill_data)
    fill.location = e + Vector((0, 0, 0.05))
    fill.rotation_euler = rot
    bpy.context.scene.collection.objects.link(fill)
    return cam, fill


def parse_shot(text):
    """eye:target:name[:hide1+hide2]  — the 4th field names objects hidden for that shot only."""
    parts = text.split(":")
    if len(parts) < 3:
        raise SystemExit("render_interior: bad shot %r" % text)
    eye = tuple(float(v) for v in parts[0].split(","))
    target = tuple(float(v) for v in parts[1].split(","))
    name = parts[2].strip()
    hide = [h for h in (parts[3].split("+") if len(parts) > 3 else []) if h]
    return eye, target, name, hide


def set_hidden(names, hide, facts):
    """Hide objects by name. Hidden objects are named in the sidecar — this is never silent."""
    want = set(hide)
    found = []
    for o in bpy.context.scene.objects:
        if o.name in want or o.name.split(".")[0] in want:
            o.hide_render = True
            found.append(o.name)
    facts["hidden_for_shot"][names] = sorted(found)
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="outdir", required=True)
    ap.add_argument("--name", required=True)
    ap.add_argument("--shots", required=True, help="eye:target:name  separated by |")
    ap.add_argument("--lens", type=float, default=24.0)
    ap.add_argument("--sun", type=float, default=3.0, help="sun strength; lower it for shell-hidden interior shots")
    ap.add_argument("--exposure", type=float, default=0.0)
    ap.add_argument("--res", type=int, default=760)
    ap.add_argument("--samples", type=int, default=48)
    args = ap.parse_args()

    src = os.path.abspath(args.src)
    if not os.path.isfile(src):
        raise SystemExit("render_interior: no such file %s" % src)
    os.makedirs(args.outdir, exist_ok=True)

    reset()
    setup_render(args.res, args.samples)
    bpy.context.scene.view_settings.exposure = args.exposure
    setup_world()

    bpy.ops.import_scene.gltf(filepath=src)
    lo, hi = scene_bounds()
    add_sun(lo, hi, args.sun)

    facts = {
        "source": os.path.basename(src),
        "bytes": os.path.getsize(src),
        "sha256": sha256(src),
        "meshes": len([o for o in bpy.context.scene.objects if o.type == "MESH"]),
        "triangles": sum(len(o.data.loop_triangles) or 0
                         for o in bpy.context.scene.objects if o.type == "MESH"),
        "materials": len(bpy.data.materials),
        "bounds_gltf": [[round(v, 3) for v in (lo.x, -hi.z, lo.y)],
                        [round(v, 3) for v in (hi.x, -lo.z, hi.y)]],
        "sun_energy": args.sun,
        "exposure": args.exposure,
        "shots": [],
        "hidden_for_shot": {},
    }

    for text in args.shots.split("|"):
        text = text.strip()
        if not text:
            continue
        eye, target, name, hide = parse_shot(text)
        unhide_all()
        if hide:
            set_hidden(name, hide, facts)
        add_camera(eye, target, args.lens)
        path = os.path.join(args.outdir, "%s_%s.png" % (args.name, name))
        bpy.context.scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        facts["shots"].append({"file": os.path.basename(path), "eye": list(eye),
                               "target": list(target), "lens_mm": args.lens})
        print("SHOT %s eye=%s target=%s" % (name, eye, target))
        # only one camera should be live in the scene
        cam = bpy.context.scene.camera
        for o in [o for o in bpy.context.scene.objects if o.type in {"CAMERA", "LIGHT"}
                  and o.name.startswith("fill") and o is not cam]:
            bpy.data.objects.remove(o, do_unlink=True)
        for o in [o for o in bpy.context.scene.objects
                  if o.type == "CAMERA" and o is not bpy.context.scene.camera]:
            bpy.data.objects.remove(o, do_unlink=True)

    side = os.path.join(args.outdir, "%s_interior.json" % args.name)
    with open(side, "w") as fh:
        json.dump(facts, fh, indent=2)
    print("INTERIOR %s shots=%d" % (args.name, len(facts["shots"])))


main()
