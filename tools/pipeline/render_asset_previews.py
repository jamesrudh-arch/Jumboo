"""Render the game's own GLB assets to PNG with Cycles on CPU, so visual evidence exists.

The Godot runtime has no GL context in this sandbox (no display), so it cannot screenshot itself. Cycles
renders on the CPU and needs no display at all, which makes this the one route to a real image of the
actual shipped geometry. The GLB files are re-imported from `game/assets/models/`, so what is pictured is
exactly what the game loads - not a separate Blender scene that merely resembles it.

    LD_LIBRARY_PATH=/tmp/bpylibs python3 tools/pipeline/render_asset_previews.py \\
        --out docs/evidence/m01

Renders are small (640x400, 48 samples) and deliberately cheap: the point is to prove the geometry, the
materials and the composition are real, not to produce marketing art.
"""
from __future__ import annotations

import argparse
import math
import os
import sys

import bpy
from mathutils import Vector


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_glb(path: str):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def frame_objects(cam, objs, azimuth_deg: float, elevation_deg: float, pad: float = 1.5):
    """Point the camera at the bounding box of everything imported."""
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            mins = Vector((min(mins[i], w[i]) for i in range(3)))
            maxs = Vector((max(maxs[i], w[i]) for i in range(3)))
    centre = (mins + maxs) / 2.0
    size = (maxs - mins)
    radius = max(size.length / 2.0, 0.4) * pad

    az = math.radians(azimuth_deg)
    el = math.radians(elevation_deg)
    cam.location = centre + Vector((
        math.cos(az) * math.cos(el),
        math.sin(az) * math.cos(el),
        math.sin(el),
    )) * radius
    direction = centre - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    return centre, radius


def setup_world(strength: float = 0.35):
    world = bpy.data.worlds.new("W")
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.04, 0.05, 0.07, 1.0)
    bg.inputs[1].default_value = strength


def add_lights(centre: Vector, radius: float):
    """Key and fill sized to the subject.

    Energy scales with the square of the radius because irradiance falls off as 1/d^2. An earlier version
    scaled linearly and over-lit the scene by roughly 4x, which washed every surface to a flat beige and
    made the authored material colours invisible. Brightness is now chosen so the mid-tones land in range.
    """
    r = max(radius, 1.0)
    bpy.ops.object.light_add(type="AREA", location=centre + Vector((r, -r, r * 1.4)))
    key = bpy.context.active_object
    key.data.energy = 45.0 * r * r
    key.data.size = r * 1.2
    key.data.color = (1.0, 0.96, 0.90)
    key.rotation_euler = (centre - key.location).to_track_quat("-Z", "Y").to_euler()

    bpy.ops.object.light_add(type="AREA", location=centre + Vector((-r * 1.3, -r * 0.6, r)))
    fill = bpy.context.active_object
    fill.data.energy = 14.0 * r * r
    fill.data.size = r * 1.6
    fill.data.color = (0.62, 0.74, 1.0)
    fill.rotation_euler = (centre - fill.location).to_track_quat("-Z", "Y").to_euler()

    # A dim rim from behind separates the subject from the background.
    bpy.ops.object.light_add(type="AREA", location=centre + Vector((-r * 0.4, r * 1.4, r * 1.1)))
    rim = bpy.context.active_object
    rim.data.energy = 10.0 * r * r
    rim.data.size = r
    rim.data.color = (0.75, 0.82, 1.0)
    rim.rotation_euler = (centre - rim.location).to_track_quat("-Z", "Y").to_euler()


def render(path: str, res=(640, 400), samples=48):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    # Film exposure keeps highlights from clipping; AgX is Blender 5's default view transform.
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    sc.view_settings.exposure = 0.0
    sc.render.filepath = path
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.render.render(write_still=True)
    if not os.path.exists(path):
        raise SystemExit(f"RENDER FAIL: {path} was not written")
    return os.path.getsize(path)


def shot(glb: str, out: str, az: float, el: float, pad: float = 1.5,
         res=(640, 400), samples=48):
    clear()
    setup_world()
    objs = import_glb(glb)
    if not objs:
        raise SystemExit(f"RENDER FAIL: nothing imported from {glb}")
    bpy.ops.object.camera_add()
    cam = bpy.context.active_object
    bpy.context.scene.camera = cam
    centre, radius = frame_objects(cam, objs, az, el, pad)
    add_lights(centre, radius)
    size = render(out, res, samples)
    meshes = [o for o in objs if o.type == "MESH"]
    verts = sum(len(o.data.vertices) for o in meshes)
    print(f"RENDER {os.path.basename(out):28s} bytes={size:7d} meshes={len(meshes):2d} verts={verts:5d}")
    return size


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="docs/evidence/m01")
    ap.add_argument("--models", default="game/assets/models")
    args = ap.parse_args(argv[1:])

    m = args.models
    o = args.out
    made = 0
    made += shot(os.path.join(m, "m01_room.glb"), os.path.join(o, "room_wide.png"),
                 az=-58, el=26, pad=0.95)
    made += shot(os.path.join(m, "m01_room.glb"), os.path.join(o, "room_corner.png"),
                 az=-135, el=14, pad=0.9)
    made += shot(os.path.join(m, "m01_yard.glb"), os.path.join(o, "yard_footprints.png"),
                 az=-70, el=32, pad=0.85)
    made += shot(os.path.join(m, "marcus_rigged.glb"), os.path.join(o, "marcus_front.png"),
                 az=-90, el=6, pad=1.45, res=(420, 640))
    print(f"RENDER wrote {made} previews to {o}")
    print("RENDER RESULT PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
