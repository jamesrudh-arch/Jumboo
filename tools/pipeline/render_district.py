"""Render a produced district block as an art-direction image.

This is inspection, not decoration. The point is to look at what the generator actually made: a district
that reads well in a vertex count can still be a street of identical brown boxes, and the only way to find
that out is to put a camera in it and light it.

The lighting here is deliberately *not* a flat three-point studio. It follows the district's own colour
story - moonlight colour and energy, practical lamp colour, fog colour and density, exposure - so the image
shows the atmosphere the district is authored for rather than a neutral product shot that flatters every
asset equally.

Run:
    LD_LIBRARY_PATH=/tmp/bpylibs525 PYTHONPATH=/tmp/site313 \
      /tmp/py313inst/bin/python3.13 tools/pipeline/render_district.py --district ashfield --out docs/evidence
"""
from __future__ import annotations

import argparse
import math
import os
import sys

import bpy
from mathutils import Euler, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import art_palettes  # noqa: E402


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def add_camera(location, look_at, lens=32.0):
    bpy.ops.object.camera_add(location=location)
    cam = bpy.context.object
    cam.data.lens = lens
    d = Vector(look_at) - Vector(location)
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam
    return cam


def add_area(name, location, look_at, colour, energy, size=6.0):
    bpy.ops.object.light_add(type="AREA", location=location)
    ob = bpy.context.object
    ob.name = name
    ob.data.energy = energy
    ob.data.color = colour
    ob.data.size = size
    d = Vector(look_at) - Vector(location)
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return ob


def add_point(name, location, colour, energy, radius=0.35):
    bpy.ops.object.light_add(type="POINT", location=location)
    ob = bpy.context.object
    ob.name = name
    ob.data.energy = energy
    ob.data.color = colour
    ob.data.shadow_soft_size = radius
    return ob


def setup(d, street_len=150.0, samples=64, res=(1280, 720), engine="CYCLES"):
    st = art_palettes.get(d)
    sc = bpy.context.scene

    # Sky: the district's fog colour, so the background is atmosphere rather than a white void.
    world = bpy.data.worlds.new("W")
    sc.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (st["light_colour"][0] * 0.10, st["light_colour"][1] * 0.13,
                                  st["light_colour"][2] * 0.22, 1.0)
    bg.inputs[1].default_value = 1.0

    # Key: the district's authored moon/sky colour.
    bpy.ops.object.light_add(type="SUN", location=(0, 0, 40))
    sun = bpy.context.object
    sun.data.color = st["light_colour"]
    sun.data.energy = st["light_energy"] * 7.0
    sun.data.angle = math.radians(3.0)
    sun.rotation_euler = Euler((math.radians(58), math.radians(8), math.radians(-34)))

    # Practicals: sodium/LED/mercury pools along the street, at the district's colour and energy.
    pcol = st["practical"]
    # Energy is a physical quantity in Cycles: a street lamp is not a stadium floodlight. The first pass
    # multiplied this by 24, which blew the practicals out until every surface in the district read as one
    # flat colour - the exact criticism this work exists to fix.
    p_energy = st["practical_energy"] * 0.85
    for k in range(7):
        y = -street_len / 2 + 14 + k * (street_len / 7.0)
        for side in (-1, 1):
            add_point(f"prac_{side}_{k}", (side * 7.0, y, 6.6), pcol, p_energy, radius=0.5)

    # A soft fill from the street so the glow reads on wet ground without flattening the geometry.
    # A single soft sky-fill, deliberately weak. Everything below this line is the district's own practicals:
    # if the fill dominates, the district's authored light colour stops mattering and all six look alike.
    add_area("fill", (0, -10.0, 6.0), (0, 10.0, 2.0), st["light_colour"], 55.0, size=30.0)

    sc.render.engine = engine
    if engine == "CYCLES":
        sc.cycles.device = "CPU"
        sc.cycles.samples = samples
        sc.cycles.use_denoising = True
        sc.cycles.max_bounces = 6
        # Volumetric fog is what makes the practicals read as light in air rather than as bright spots.
        sc.cycles.volume_step_rate = 1.0
        try:
            sc.cycles.volume_bounces = 1
        except Exception:
            pass
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Punchy"
    sc.view_settings.exposure = math.log2(max(0.05, st["exposure"]))

    # Atmosphere: a cube of the district's fog density around the street.
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, 30))
    fog = bpy.context.object
    fog.name = "FogVolume"
    fog.scale = (90.0, street_len + 40.0, 60.0)
    fm = bpy.data.materials.new("fogmat")
    fm.use_nodes = True
    nt = fm.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = nt.nodes["Material Output"]
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    # The first pass multiplied by 0.22 over a 190 m fog cube, giving an optical depth around 0.75: every
    # surface in the district dissolved into one flat tone. 0.045 keeps the practicals reading as light in
    # air while still letting the material and geometry detail through.
    vol.inputs["Density"].default_value = st["fog_density"] * 0.045
    vol.inputs["Color"].default_value = (st["fog"][0], st["fog"][1], st["fog"][2], 1.0)
    vol.inputs["Anisotropy"].default_value = 0.35
    nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])
    fog.data.materials.append(fm)
    return st


def render(path):
    sc = bpy.context.scene
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sc.render.filepath = path
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    return os.path.getsize(path) if os.path.exists(path) else 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--district", default="ashfield")
    ap.add_argument("--out", default="docs/evidence/districts")
    ap.add_argument("--samples", type=int, default=64)
    ap.add_argument("--width", type=int, default=1280)
    ap.add_argument("--height", type=int, default=720)
    ap.add_argument("--shots", default="street")
    args = ap.parse_args(argv[1:])

    clear()
    st = setup(args.district, samples=args.samples, res=(args.width, args.height))

    # Load the produced blocks the way the game does: as the shipped GLB, not from Blender internals. If the
    # import is wrong, the render is wrong, which is the point.
    models = "game/assets/models"
    for block in ("street", "buildings", "props", "interiors"):
        p = os.path.join(models, f"{args.district}_{block}.glb")
        if os.path.exists(p):
            bpy.ops.import_scene.gltf(filepath=p)
            print(f"IMPORTED {p}")

    results = []
    shots = {
        # Eye-level, looking down the street: what the player sees when they spawn.
        "street": ((3.2, -26.0, 1.65), (0.0, 14.0, 3.2), 30.0),
        # Close on the facade: reveals windows, bars, AC units, materials.
        "facade": ((1.5, -6.0, 2.2), (-9.5, 2.0, 6.0), 42.0),
        # Low angle up: roofline, skyline identity, signs, chimneys, towers.
        "skyline": ((0.0, -30.0, 1.2), (0.0, 6.0, 14.0), 22.0),
        # Elevated three-quarter: the block as an object, for layout and repetition defects.
        "aerial": ((34.0, -40.0, 26.0), (0.0, 4.0, 6.0), 34.0),
    }
    for name in args.shots.split(","):
        name = name.strip()
        if name not in shots:
            continue
        loc, look, lens = shots[name]
        add_camera(loc, look, lens)
        path = os.path.join(args.out, f"{args.district}_{name}.png")
        size = render(path)
        results.append((name, path, size))
        print(f"SHOT {args.district}_{name} bytes={size}")

    for name, path, size in results:
        if size < 5000:
            print(f"RENDER WARN {path} only {size} bytes - probably empty")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
