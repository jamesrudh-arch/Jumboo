"""Generate the Ashfield district shell: streets, buildings with interiors, and street furniture.

M01 does not happen in a test room. V10 places it in "Warehouse home, Ashfield backstreets", and the
mission's own asset note asks for "a functional yard" reachable from the window. A playable mission needs
the streets that yard opens onto, the buildings that frame them, and interiors the player can enter.

This generator therefore emits a district block rather than a single set:

  ashfield_street.glb    road, kerbs, pavements, gutters, drain covers, lane paint, utility cabinets
  ashfield_buildings.glb a terrace of buildings with modelled doorways, windows, sills, fire escapes,
                         downpipes, shopfronts and roof clutter - each doorway leads to an interior
  ashfield_interiors.glb room shells with four walls, floor, ceiling, skirting and door openings, so
                         entering a building puts the player in a real space rather than a box
  ashfield_props.glb     the street-side detail: bins, crates, bollards, lamp posts, chain fence,
                         pallets, a dumped mattress, puddles

Everything is generated from numeric parameters, so a district's look is data, not hand placement. The
same functions are reused for the other five districts with a different palette and seed.

Run through tools/pipeline/blender_env.sh's library path:

    LD_LIBRARY_PATH=/tmp/bpylibs python3 tools/pipeline/gen_city_blocks.py --out game/assets/models
"""
from __future__ import annotations

import argparse
import json
import math
import os
import random
import struct
import sys

import bpy
from mathutils import Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import art_palettes  # noqa: E402
import art_architecture
import build_detail  # noqa: E402
import art_surfaces  # noqa: E402
import art_props  # noqa: E402
import art_bake  # noqa: E402
import district_tiles  # noqa: E402


# --------------------------------------------------------------------------- palette

# Ashfield is the poor outer district: wet concrete, brick, sodium light, rust. Deliberately desaturated
# so the district reads as worn without needing textures, which are a later pass.
PALETTES = {
    "ashfield": {
        "road":    ((0.055, 0.058, 0.062, 1.0), 0.92),
        "kerb":    ((0.30, 0.30, 0.29, 1.0), 0.88),
        "pavement": ((0.24, 0.235, 0.225, 1.0), 0.94),
        "brick_a": ((0.26, 0.16, 0.13, 1.0), 0.90),
        "brick_b": ((0.21, 0.145, 0.125, 1.0), 0.90),
        "brick_c": ((0.30, 0.21, 0.17, 1.0), 0.90),
        "concrete": ((0.31, 0.30, 0.28, 1.0), 0.95),
        "metal":   ((0.34, 0.35, 0.36, 1.0), 0.45),
        "rust":    ((0.31, 0.18, 0.12, 1.0), 0.85),
        "glass":   ((0.20, 0.26, 0.30, 1.0), 0.15),
        "lit":     ((0.85, 0.72, 0.42, 1.0), 0.60),
        "wood":    ((0.30, 0.21, 0.13, 1.0), 0.85),
        "paint":   ((0.62, 0.60, 0.52, 1.0), 0.80),
        "tarp":    ((0.16, 0.20, 0.24, 1.0), 0.95),
        "interior_wall": ((0.33, 0.31, 0.29, 1.0), 0.95),
        "interior_floor": ((0.22, 0.19, 0.16, 1.0), 0.90),
        "ceiling": ((0.38, 0.37, 0.35, 1.0), 0.95),
    },
    # Harbor Row: working docks. Wet timber, container steel, salt-bleached paint, cold blue light.
    "harbor": {
        "road":    ((0.050, 0.055, 0.060, 1.0), 0.90),
        "kerb":    ((0.26, 0.27, 0.27, 1.0), 0.90),
        "pavement": ((0.21, 0.22, 0.22, 1.0), 0.95),
        "brick_a": ((0.20, 0.22, 0.24, 1.0), 0.88),
        "brick_b": ((0.17, 0.19, 0.21, 1.0), 0.88),
        "brick_c": ((0.24, 0.26, 0.27, 1.0), 0.88),
        "concrete": ((0.28, 0.29, 0.29, 1.0), 0.95),
        "metal":   ((0.32, 0.34, 0.36, 1.0), 0.40),
        "rust":    ((0.28, 0.17, 0.11, 1.0), 0.85),
        "glass":   ((0.16, 0.22, 0.28, 1.0), 0.15),
        "lit":     ((0.72, 0.82, 0.95, 1.0), 0.60),
        "wood":    ((0.24, 0.19, 0.14, 1.0), 0.88),
        "paint":   ((0.55, 0.57, 0.55, 1.0), 0.82),
        "tarp":    ((0.13, 0.17, 0.21, 1.0), 0.95),
        "interior_wall": ((0.26, 0.27, 0.27, 1.0), 0.95),
        "interior_floor": ((0.18, 0.16, 0.14, 1.0), 0.90),
        "ceiling": ((0.30, 0.31, 0.31, 1.0), 0.95),
    },
    # Neon Mile: commercial strip. Dark glass, coloured signage light, clean asphalt.
    "neon": {
        "road":    ((0.045, 0.045, 0.052, 1.0), 0.88),
        "kerb":    ((0.32, 0.31, 0.33, 1.0), 0.85),
        "pavement": ((0.26, 0.25, 0.27, 1.0), 0.90),
        "brick_a": ((0.17, 0.16, 0.20, 1.0), 0.80),
        "brick_b": ((0.14, 0.14, 0.18, 1.0), 0.80),
        "brick_c": ((0.21, 0.19, 0.24, 1.0), 0.80),
        "concrete": ((0.30, 0.29, 0.33, 1.0), 0.92),
        "metal":   ((0.40, 0.40, 0.44, 1.0), 0.30),
        "rust":    ((0.30, 0.16, 0.20, 1.0), 0.80),
        "glass":   ((0.14, 0.12, 0.24, 1.0), 0.10),
        "lit":     ((0.95, 0.35, 0.72, 1.0), 0.55),
        "wood":    ((0.22, 0.17, 0.19, 1.0), 0.85),
        "paint":   ((0.70, 0.68, 0.72, 1.0), 0.78),
        "tarp":    ((0.15, 0.13, 0.22, 1.0), 0.92),
        "interior_wall": ((0.29, 0.27, 0.31, 1.0), 0.93),
        "interior_floor": ((0.17, 0.15, 0.19, 1.0), 0.88),
        "ceiling": ((0.34, 0.32, 0.36, 1.0), 0.94),
    },
    # Hollows: institutional housing. Stained concrete, dead windows, sodium amber.
    "hollows": {
        "road":    ((0.060, 0.058, 0.055, 1.0), 0.94),
        "kerb":    ((0.29, 0.28, 0.26, 1.0), 0.90),
        "pavement": ((0.23, 0.22, 0.20, 1.0), 0.95),
        "brick_a": ((0.25, 0.24, 0.21, 1.0), 0.92),
        "brick_b": ((0.21, 0.20, 0.18, 1.0), 0.92),
        "brick_c": ((0.28, 0.27, 0.24, 1.0), 0.92),
        "concrete": ((0.32, 0.31, 0.28, 1.0), 0.96),
        "metal":   ((0.30, 0.30, 0.29, 1.0), 0.55),
        "rust":    ((0.33, 0.22, 0.13, 1.0), 0.90),
        "glass":   ((0.18, 0.18, 0.17, 1.0), 0.20),
        "lit":     ((0.92, 0.68, 0.30, 1.0), 0.62),
        "wood":    ((0.26, 0.21, 0.15, 1.0), 0.90),
        "paint":   ((0.60, 0.58, 0.50, 1.0), 0.84),
        "tarp":    ((0.17, 0.18, 0.17, 1.0), 0.96),
        "interior_wall": ((0.32, 0.31, 0.28, 1.0), 0.96),
        "interior_floor": ((0.20, 0.18, 0.15, 1.0), 0.92),
        "ceiling": ((0.36, 0.35, 0.32, 1.0), 0.96),
    },
    # Foundry: heavy industry. Soot, furnace orange, bare steel.
    "foundry": {
        "road":    ((0.045, 0.042, 0.040, 1.0), 0.95),
        "kerb":    ((0.24, 0.23, 0.21, 1.0), 0.92),
        "pavement": ((0.19, 0.18, 0.17, 1.0), 0.96),
        "brick_a": ((0.20, 0.17, 0.15, 1.0), 0.94),
        "brick_b": ((0.16, 0.14, 0.13, 1.0), 0.94),
        "brick_c": ((0.23, 0.20, 0.17, 1.0), 0.94),
        "concrete": ((0.26, 0.25, 0.23, 1.0), 0.97),
        "metal":   ((0.28, 0.27, 0.26, 1.0), 0.50),
        "rust":    ((0.36, 0.19, 0.09, 1.0), 0.92),
        "glass":   ((0.16, 0.14, 0.12, 1.0), 0.25),
        "lit":     ((1.00, 0.48, 0.14, 1.0), 0.58),
        "wood":    ((0.22, 0.18, 0.13, 1.0), 0.92),
        "paint":   ((0.58, 0.55, 0.44, 1.0), 0.86),
        "tarp":    ((0.15, 0.14, 0.13, 1.0), 0.96),
        "interior_wall": ((0.24, 0.22, 0.20, 1.0), 0.97),
        "interior_floor": ((0.16, 0.14, 0.12, 1.0), 0.94),
        "ceiling": ((0.22, 0.21, 0.19, 1.0), 0.97),
    },
    # Crown Square: the seat of power. Pale stone, glass towers, cold white light.
    "crown": {
        "road":    ((0.055, 0.055, 0.060, 1.0), 0.86),
        "kerb":    ((0.36, 0.35, 0.34, 1.0), 0.82),
        "pavement": ((0.33, 0.32, 0.31, 1.0), 0.88),
        "brick_a": ((0.32, 0.31, 0.29, 1.0), 0.82),
        "brick_b": ((0.28, 0.27, 0.26, 1.0), 0.82),
        "brick_c": ((0.36, 0.35, 0.33, 1.0), 0.82),
        "concrete": ((0.40, 0.39, 0.37, 1.0), 0.90),
        "metal":   ((0.46, 0.46, 0.48, 1.0), 0.25),
        "rust":    ((0.28, 0.22, 0.18, 1.0), 0.85),
        "glass":   ((0.20, 0.26, 0.32, 1.0), 0.08),
        "lit":     ((0.88, 0.94, 1.00, 1.0), 0.50),
        "wood":    ((0.26, 0.20, 0.15, 1.0), 0.84),
        "paint":   ((0.76, 0.75, 0.72, 1.0), 0.76),
        "tarp":    ((0.18, 0.19, 0.21, 1.0), 0.94),
        "interior_wall": ((0.40, 0.39, 0.37, 1.0), 0.90),
        "interior_floor": ((0.24, 0.22, 0.20, 1.0), 0.86),
        "ceiling": ((0.44, 0.43, 0.41, 1.0), 0.92),
    },
}


def palette(district: str):
    """Material accessor keyed by colour-story name.

    Surfaces come from art_surfaces, which gives every family three scales of noise, edge wear and a
    wetness response. The first generation returned a flat Principled BSDF with one base colour, which is
    why the rendered districts read as flat-coloured boxes.

    Materials are created **on demand, never cached**. main() calls palette() before reset(), and reset()
    wipes bpy.data; a table built up front therefore hands back dead pointers
    (ReferenceError: StructRNA of type Material has been removed). Building inside the return call means
    every material always belongs to the file that is currently open, and make_surface() reuses an existing
    material of the same name, so repeated calls are free.
    """
    story = art_palettes.get(district)
    specs = {k: {"name": v["name"], "rgba": v["rgba"], "rough": v["rough"],
                 "metal": v.get("metal", 0.0), "emission": v.get("emission"),
                 "emission_strength": v.get("emission_strength", 3.0)}
             for k, v in story["colours"].items()}

    def m(key):
        if key not in specs:
            raise KeyError(f"district '{district}' has no surface '{key}'")
        return art_surfaces.surface_for(key, specs[key])
    return m


# --------------------------------------------------------------------------- primitives

def box(name, size, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    ob.data.materials.append(material)
    return ob


def cyl(name, radius, depth, loc, material, rot=(0, 0, 0), verts=12):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=verts, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    ob.data.materials.append(material)
    return ob


def plane(name, size_x, size_y, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_plane_add(size=1, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = (size_x, size_y, 1.0)
    ob.rotation_euler = Euler(rot)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    ob.data.materials.append(material)
    return ob


def join(objs, name):
    objs = [o for o in objs if o and o.name in bpy.data.objects]
    if not objs:
        raise SystemExit(f"JOIN FAIL: nothing to join for {name}")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    return ob


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def export(path, apply_modifiers=True):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=False,
        export_apply=apply_modifiers, export_yup=True,
    )
    size = os.path.getsize(path) if os.path.exists(path) else 0
    if size < 1024:
        raise SystemExit(f"EXPORT FAIL: {path} only {size} bytes")
    with open(path, "rb") as fh:
        magic, version, total = struct.unpack("<4sII", fh.read(12))
    if magic != b"glTF" or version != 2 or total != size:
        raise SystemExit(f"EXPORT FAIL: {path} bad GLB header")
    return size


# District silhouettes. A palette alone makes six recolours of one street; these profiles change the
# built form so each district is a different place. Consumed by build_buildings().
PROFILES = {
    "ashfield": {"height": [8.5, 16.0], "width": [10.0, 14.0], "storeys": 2,
                 "fire_escape": 0.5, "shopfront": 0.45, "extras": []},
    "harbor": {"height": [7.0, 22.0], "width": [12.0, 18.0], "storeys": 2,
               "fire_escape": 0.25, "shopfront": 0.2, "extras": ["crane", "containers"]},
    "neon": {"height": [12.0, 30.0], "width": [8.0, 14.0], "storeys": 3,
             "fire_escape": 0.15, "shopfront": 0.85, "extras": ["signage"]},
    "hollows": {"height": [18.0, 34.0], "width": [14.0, 20.0], "storeys": 4,
                "fire_escape": 0.7, "shopfront": 0.1, "extras": ["balconies"]},
    "foundry": {"height": [10.0, 26.0], "width": [16.0, 24.0], "storeys": 2,
                "fire_escape": 0.3, "shopfront": 0.05, "extras": ["chimney", "pipes"]},
    "crown": {"height": [20.0, 42.0], "width": [14.0, 22.0], "storeys": 5,
              "fire_escape": 0.0, "shopfront": 0.3, "extras": ["glass_tower", "plaza"]},
}


def district_extras(m, profile, parts, x, y, w, h, facing, rnd, pf):
    """Silhouette features that make each district structurally distinct."""
    ex = profile.get("extras", [])
    if "crane" in ex and rnd.random() < 0.35:
        # Dockside gantry crane: two legs, a beam and a hanging hook block.
        bx = x + facing * 6.0
        for s2 in (-1, 1):
            parts.append(box(f"{pf}_craneleg{s2}", (0.5, 0.5, h + 8.0),
                             (bx, y + s2 * 5.0, (h + 8.0) / 2), m("metal")))
        parts.append(box(f"{pf}_cranebeam", (9.0, 0.7, 0.7), (bx + facing * 3.0, y, h + 8.2),
                         m("metal")))
        parts.append(cyl(f"{pf}_cranecable", 0.06, 5.0, (bx + facing * 6.5, y, h + 5.5),
                         m("metal"), verts=6))
        parts.append(box(f"{pf}_cranehook", (0.9, 0.9, 0.7), (bx + facing * 6.5, y, h + 2.9),
                         m("rust")))
    if "containers" in ex and rnd.random() < 0.6:
        for k in range(rnd.randint(1, 3)):
            parts.append(box(f"{pf}_cont{k}", (2.4, 6.0, 2.6),
                             (x + facing * 4.0, y + (k - 1) * 6.4, 1.3 + k * 0.0),
                             m("rust") if k % 2 else m("metal")))
    if "signage" in ex:
        # Vertical neon blade sign projecting from the facade, stacked in segments.
        sx = x + facing * 1.6
        for k in range(rnd.randint(2, 4)):
            z = h * 0.45 + k * 1.6
            parts.append(box(f"{pf}_sign{k}", (0.16, 1.0, 1.3), (sx, y + w * 0.3, z), m("lit")))
            parts.append(box(f"{pf}_signback{k}", (0.10, 1.1, 1.4), (sx - facing * 0.06,
                                                                     y + w * 0.3, z), m("metal")))
    if "balconies" in ex:
        for st in range(2, max(2, int(h / 3.0))):
            z = h * st / max(2, int(h / 3.0))
            parts.append(box(f"{pf}_balc{st}", (1.0, w * 0.7, 0.10),
                             (x + facing * 0.55, y, z), m("concrete")))
            parts.append(box(f"{pf}_balcrail{st}", (1.0, 0.06, 0.85),
                             (x + facing * 1.0, y, z + 0.45), m("metal")))
    if "chimney" in ex and rnd.random() < 0.5:
        ch = h + rnd.uniform(6.0, 14.0)
        parts.append(cyl(f"{pf}_chimney", rnd.uniform(0.9, 1.5), ch,
                         (x + facing * 6.0, y, ch / 2), m("brick_c"), verts=14))
        parts.append(cyl(f"{pf}_chimneyband", 1.6, 0.4, (x + facing * 6.0, y, ch * 0.92),
                         m("metal"), verts=14))
    if "pipes" in ex:
        for k in range(3):
            py = y + (k - 1) * w * 0.3
            parts.append(cyl(f"{pf}_pipe{k}", 0.16, h, (x + facing * 0.9, py, h / 2),
                             m("rust"), verts=8))
    if "glass_tower" in ex and rnd.random() < 0.5:
        # A setback tower on top: the Crown Square skyline.
        t = h * 0.55
        parts.append(box(f"{pf}_tower", (w * 0.55, w * 0.55, t),
                         (x + facing * 3.0, y, h + t / 2), m("glass")))
        parts.append(box(f"{pf}_towercap", (w * 0.6, w * 0.6, 0.4),
                         (x + facing * 3.0, y, h + t), m("concrete")))
    if "plaza" in ex and rnd.random() < 0.5:
        # Ground-level colonnade: columns and a lintel in front of the facade.
        for k in range(4):
            parts.append(cyl(f"{pf}_col{k}", 0.35, 5.0,
                             (x + facing * 2.2, y + (k - 1.5) * 2.6, 2.5), m("concrete"),
                             verts=12))
        parts.append(box(f"{pf}_colonnade", (2.6, 11.0, 0.5), (x + facing * 2.2, y, 5.2),
                         m("concrete")))


# --------------------------------------------------------------------------- street

def build_street(m, length=140.0, width=11.0, seed=7):
    """A run of road with kerbs, pavements, gutters, drains and lane paint."""
    rnd = random.Random(seed)
    parts = []

    parts.append(plane("road", width, length, (0, 0, 0.0), m("road")))
    # Pavements both sides, raised, with a kerb face.
    for s in (-1, 1):
        px = s * (width / 2 + 1.8)
        parts.append(box(f"pavement_{s}", (3.6, length, 0.16), (px, 0, 0.08), m("pavement")))
        parts.append(box(f"kerb_{s}", (0.18, length, 0.20),
                         (s * (width / 2 + 0.09), 0, 0.10), m("kerb")))
        # Gutter channel just inside the kerb.
        parts.append(box(f"gutter_{s}", (0.30, length, 0.03),
                         (s * (width / 2 - 0.20), 0, 0.015), m("kerb")))

    # Lane paint: a broken centre line, plus a solid edge line each side.
    y = -length / 2 + 1.0
    i = 0
    while y < length / 2 - 1.0:
        parts.append(plane(f"centre_{i}", 0.14, 2.6, (0, y, 0.012), m("paint")))
        y += 5.4
        i += 1
    for s in (-1, 1):
        parts.append(plane(f"edge_{s}", 0.10, length - 0.5,
                           (s * (width / 2 - 0.55), 0, 0.012), m("paint")))

    # Drain covers along both gutters.
    for s in (-1, 1):
        for k in range(8):
            yy = -length / 2 + 9.0 + k * 17.0
            parts.append(box(f"drain_{s}_{k}", (0.34, 0.52, 0.04),
                             (s * (width / 2 - 0.22), yy, 0.02), m("metal")))

    # Utility cabinets and a couple of manholes, so the pavement is not bare.
    for s in (-1, 1):
        for k in range(3):
            yy = -length / 2 + 24.0 + k * 42.0
            parts.append(box(f"cabinet_{s}_{k}", (0.55, 0.42, 1.0),
                             (s * (width / 2 + 2.6), yy, 0.66), m("metal")))
    for k in range(5):
        yy = -length / 2 + 13.0 + k * 28.0
        parts.append(cyl(f"manhole_{k}", 0.34, 0.04, (rnd.uniform(-2, 2), yy, 0.02),
                         m("metal"), verts=14))

    # Street trees and lamps in the verge, so the road is a street and not a corridor between two walls.
    # Trees are modelled (tapered trunk plus three ico-sphere canopies) rather than billboarded, because the
    # player walks past them at kerb distance where a billboard falls apart.
    for s_side in (-1, 1):
        for k in range(6):
            yy = -length / 2 + 12.0 + k * 22.0
            tx = s_side * (width / 2 + 2.5)
            parts.extend(build_detail.verge_tree(f"tree_{s_side}_{k}", tx, yy,
                                                  rnd.uniform(0.85, 1.15),
                                                  m("wood"), m("leaf"), rnd))
    for s_side in (-1, 1):
        for k in range(4):
            yy = -length / 2 + 20.0 + k * 34.0
            parts.extend(build_detail.flood_lamp(f"lamp_{s_side}_{k}",
                                                 s_side * (width / 2 + 1.15), yy, 6.2,
                                                 m("metal"), m("lit"), arm=0.9 * -s_side))

    # Puddles: flat patches that catch light and read as wet asphalt.
    for k in range(9):
        px = rnd.uniform(-width / 2 + 0.8, width / 2 - 0.8)
        py = rnd.uniform(-length / 2 + 3, length / 2 - 3)
        parts.append(cyl(f"puddle_{k}", rnd.uniform(0.5, 1.5), 0.01,
                         (px, py, 0.006), m("glass"), verts=16))

    return join(parts, "Ashfield_Street")


# --------------------------------------------------------------------------- buildings

def building_face(m, name_prefix, x, y, depth, height, width, storeys, facing,
                  door_slot=None, shopfront=False, rnd=None):
    """One building's street-facing facade plus its mass.

    `facing` is -1 when the facade looks along -X, +1 along +X. Doorways are punched as recesses with a
    frame and a step, because a doorway the player can walk to must look like one.
    """
    rnd = rnd or random.Random(0)
    parts = []
    brick = [m("brick_a"), m("brick_b"), m("brick_c")][rnd.randrange(3)]

    # Main mass, set back from the facade line.
    # The sign here is load-bearing: `facing` points from the building toward the street, so the mass has
    # to grow in the OPPOSITE direction (x + facing * depth/2 with facing=-1 puts it at x - depth/2, away
    # from the road). An earlier version negated this and pushed every terrace block into the middle of
    # the street, which buried the play space inside solid geometry.
    parts.append(box(f"{name_prefix}_mass", (depth, width, height),
                     (x + facing * depth / 2, y, height / 2), brick))

    face_x = x + facing * 0.03   # just outside the facade, toward the street

    # --- REAL APERTURES -------------------------------------------------------------------------------
    # Everything below replaces the old approach of sticking a thin dark box on a solid wall, which reads
    # as a painted-on window at any angle. The wall is cut instead, so each opening has a reveal you can
    # see into and the sky/interior behind it. Cost: the boolean doubles the wall's triangle count, which
    # glb_stats.py lets us measure against the budget rather than guess.
    bays = 2 if width < 9.0 else 3
    storey_h = height / float(storeys)
    openings = build_detail.window_grid(storeys, height, width, bays, facing, face_x,
                                        sill=0.95, head=min(2.05, storey_h - 0.45))
    # Ground-floor opening is a doorway or a shopfront recess, cut separately so it can be wider.
    if door_slot is not None or shopfront:
        openings = [o for o in openings if o["loc"][2] > storey_h + 0.2]
    if openings:
        build_detail.punch_openings(parts[0], openings)

    # Glazing and sills sit in the holes that were just cut.
    for s_i in range(storeys):
        zc = height * (s_i + 0.55) / storeys
        if (door_slot is not None or shopfront) and s_i == 0:
            continue
        for b in range(bays):
            wy = y + (b - (bays - 1) / 2.0) * (width / float(bays))
            parts.extend(build_detail.sill_and_reveal(
                f"{name_prefix}_w{s_i}_{b}", facing, face_x, wy,
                min(zc, height * (s_i + 1) / storeys - 0.35 - 0.55),
                max(0.55, width / float(bays) * 0.42), m("glass"), m("concrete")))
            if rnd.random() < 0.35:
                parts.append(box(f"{name_prefix}_lit{s_i}_{b}", (0.04, width / float(bays) * 0.34, 0.9),
                                 (face_x - facing * 0.19, wy, height * (s_i + 0.55) / storeys), m("lit")))

    # Recessed shopfront: cut back into the mass, then glaze it. This is what makes a ground floor read as
    # a business rather than a decal on a wall.
    if shopfront:
        z0 = 0.12
        z1 = min(2.9, storey_h - 0.5)
        build_detail.recess_face(parts[0], 0.45, width * 0.80, facing, face_x, y, z0, z1)
        parts.extend(build_detail.shopfront(f"{name_prefix}_shop", 0.45, width * 0.80, facing,
                                            face_x, y, z0, z1, m("glass"), m("metal"), m("rust")))

    # Storey bands as projecting string courses rather than thin flush strips.
    for s_i in range(1, storeys):
        parts.append(build_detail.string_course(f"{name_prefix}_course{s_i}", width, facing, face_x,
                                                height * s_i / storeys, m("concrete")))
    # Damp course at the base.
    parts.append(build_detail.plinth(f"{name_prefix}_plinth", width, facing, face_x, 0.35, m("concrete")))
    # Floor band lines.
    for s in range(1, storeys):
        z = height * s / storeys
        parts.append(box(f"{name_prefix}_band{s}", (0.12, width, 0.16),
                         (face_x + facing * 0.05, y, z), m("concrete")))

    # Windows: two per storey, recessed with a sill and a lintel.
    for s in range(storeys):
        zc = height * (s + 0.55) / storeys
        for w in range(2):
            wy = y + (w - 0.5) * width * 0.42
            parts.append(box(f"{name_prefix}_win{s}_{w}", (0.10, width * 0.22, height / storeys * 0.42),
                             (face_x, wy, zc), m("glass")))
            parts.append(box(f"{name_prefix}_sill{s}_{w}", (0.22, width * 0.26, 0.07),
                             (face_x + facing * 0.08, wy, zc - height / storeys * 0.24),
                             m("concrete")))
            parts.append(box(f"{name_prefix}_lintel{s}_{w}", (0.20, width * 0.26, 0.08),
                             (face_x + facing * 0.07, wy, zc + height / storeys * 0.24),
                             m("concrete")))
            # A few windows are lit, which is what makes a street read as inhabited at night.
            if rnd.random() < 0.35:
                parts.append(box(f"{name_prefix}_lit{s}_{w}", (0.04, width * 0.20, height / storeys * 0.36),
                                 (face_x + facing * 0.06, wy, zc), m("lit")))

    # Ground floor: either a shopfront or a doorway.
    if shopfront:
        parts.append(box(f"{name_prefix}_shop_glass", (0.09, width * 0.62, height / storeys * 0.62),
                         (face_x, y, height / storeys * 0.42), m("glass")))
        parts.append(box(f"{name_prefix}_shop_frame", (0.14, width * 0.66, 0.12),
                         (face_x + facing * 0.04, y, height / storeys * 0.74), m("metal")))
        parts.append(box(f"{name_prefix}_shutter", (0.10, width * 0.64, height / storeys * 0.30),
                         (face_x + facing * 0.02, y, height / storeys * 0.16), m("rust")))
    if door_slot is not None:
        dw = 1.05
        dh = 2.15
        dy = y + door_slot
        # A doorway the player can walk to must be a hole, not a panel. Cut it through and line it.
        build_detail.doorway(parts[0], f"{name_prefix}_door", facing, face_x, dy, dw, dh, wall_depth=0.6)
        parts.append(box(f"{name_prefix}_door_leaf", (0.08, dw - 0.14, dh - 0.10),
                         (face_x + facing * 0.30, dy, dh / 2), m("wood")))
        parts.append(box(f"{name_prefix}_door_frame_l", (0.16, 0.10, dh + 0.12),
                         (face_x + facing * 0.08, dy - dw / 2, (dh + 0.12) / 2), m("concrete")))
        parts.append(box(f"{name_prefix}_door_frame_r", (0.16, 0.10, dh + 0.12),
                         (face_x + facing * 0.08, dy + dw / 2, (dh + 0.12) / 2), m("concrete")))
        parts.append(box(f"{name_prefix}_door_head", (0.16, dw + 0.20, 0.12),
                         (face_x + facing * 0.08, dy, dh + 0.06), m("concrete")))
        parts.append(box(f"{name_prefix}_step", (0.55, dw + 0.5, 0.12),
                         (face_x + facing * 0.30, dy, 0.06), m("concrete")))

    # Roof clutter: parapet, a couple of vents and a water tank.
    mass_cx = x + facing * depth / 2
    parts.append(box(f"{name_prefix}_parapet", (depth, width, 0.45),
                     (mass_cx, y, height + 0.22), m("concrete")))
    for k in range(2):
        parts.append(box(f"{name_prefix}_vent{k}", (0.5, 0.5, 0.7),
                         (mass_cx + facing * 1.0 + k * facing * 2.0, y + (k - 0.5) * 2.0,
                          height + 0.55), m("metal")))
    parts.append(cyl(f"{name_prefix}_tank", 0.8, 1.6,
                     (mass_cx + facing * 3.0, y + 2.0, height + 0.8), m("wood"), verts=14))
    parts.extend(build_detail.roof_ac(f"{name_prefix}_ac", facing, mass_cx, depth,
                                      y - width * 0.22, height + 0.45, m("metal"), rnd))

    # Downpipe on the party wall.
    parts.append(cyl(f"{name_prefix}_pipe", 0.07, height,
                     (face_x + facing * 0.06, y + width / 2 - 0.15, height / 2),
                     m("metal"), verts=8))

    return parts


def build_buildings(m, terrace_len=150.0, seed=11, district="ashfield"):
    """The district's own built form, from art_architecture.

    The previous version built one box per plot with two windows stamped on it, in every district. Six of
    those is one street recoloured six times. art_architecture.BUILDERS holds a different construction for
    each district: Ashfield's lean-to terraces, Harbor's container stacks and wharf sheds, Neon's glazed
    shopfronts under blade signs, Hollows' balcony slabs, Foundry's sawtooth factories and chimneys, Crown's
    curtain-wall towers. The roofline alone identifies the district.
    """
    parts, rnd = art_architecture.build_terrace(m, district, terrace_len=terrace_len, seed=seed)

    # Street lamps: the practical light that makes a night street legible. Spaced by the district's own
    # rhythm rather than a fixed 15.5 m, because a container terminal is not a residential terrace.
    spacing = {"ashfield": 13.0, "harbor": 19.0, "neon": 11.0,
               "hollows": 16.0, "foundry": 22.0, "crown": 15.0}[district]
    lamp_h = {"ashfield": 6.4, "harbor": 8.2, "neon": 5.6,
              "hollows": 5.0, "foundry": 7.6, "crown": 6.0}[district]
    n = max(4, int(terrace_len / spacing))
    for side in (-1, 1):
        for k in range(n):
            yy = -terrace_len / 2 + spacing * 0.6 + k * spacing
            xx = side * 7.4
            parts.append(cyl(f"lamp_post_{side}_{k}", 0.09, lamp_h, (xx, yy, lamp_h / 2),
                             m("metal"), verts=10))
            parts.append(box(f"lamp_arm_{side}_{k}", (1.5, 0.10, 0.10),
                             (xx - side * 0.7, yy, lamp_h - 0.1), m("metal")))
            parts.append(box(f"lamp_head_{side}_{k}", (0.62, 0.26, 0.14),
                             (xx - side * 1.35, yy, lamp_h - 0.18), m("metal")))
            parts.append(box(f"lamp_glow_{side}_{k}", (0.50, 0.20, 0.06),
                             (xx - side * 1.35, yy, lamp_h - 0.26), m("lit")))

    return join(parts, f"{district.capitalize()}_Buildings")


# --------------------------------------------------------------------------- interiors

def build_interior_room(m, name, width=7.0, depth=6.5, height=3.0, seed=3, doorway=True):
    """A furnished-shape interior shell: four walls, floor, ceiling, skirting, door opening.

    The room is built around the origin with the doorway in the -X wall, matching how the building
    doorway is placed, so a scene can position one at the other.
    """
    rnd = random.Random(seed)
    parts = []
    wall = m("interior_wall")
    parts.append(plane("floor", width, depth, (0, 0, 0.0), m("interior_floor")))
    parts.append(plane("ceiling", width, depth, (0, 0, height), m("ceiling")))

    t = 0.18
    # -X wall with a door gap
    if doorway:
        gap = 1.15
        seg = (depth - gap) / 2
        parts.append(box("wall_wm_a", (t, seg, height), (-width / 2, -(gap / 2 + seg / 2), height / 2), wall))
        parts.append(box("wall_wm_b", (t, seg, height), (-width / 2, (gap / 2 + seg / 2), height / 2), wall))
        parts.append(box("wall_wm_head", (t, gap, height - 2.15),
                         (-width / 2, 0, 2.15 + (height - 2.15) / 2), wall))
        parts.append(box("door_jamb_a", (t + 0.06, 0.09, 2.2), (-width / 2, -gap / 2, 1.1), m("wood")))
        parts.append(box("door_jamb_b", (t + 0.06, 0.09, 2.2), (-width / 2, gap / 2, 1.1), m("wood")))
    else:
        parts.append(box("wall_wm", (t, depth, height), (-width / 2, 0, height / 2), wall))

    parts.append(box("wall_em", (t, depth, height), (width / 2, 0, height / 2), wall))
    parts.append(box("wall_nm", (width, t, height), (0, -depth / 2, height / 2), wall))
    parts.append(box("wall_sm", (width, t, height), (0, depth / 2, height / 2), wall))

    # Skirting, so wall-floor junctions read as built rather than intersecting planes.
    for nm, sz, lc in (("sk_e", (t + 0.05, depth, 0.12), (width / 2, 0, 0.06)),
                       ("sk_n", (width, t + 0.05, 0.12), (0, -depth / 2, 0.06)),
                       ("sk_s", (width, t + 0.05, 0.12), (0, depth / 2, 0.06))):
        parts.append(box(nm, sz, lc, m("wood")))

    # A window in the +X wall, matching the exterior window position.
    parts.append(box("win_i_glass", (0.06, 1.8, 1.35), (width / 2 - 0.02, 0, 1.55), m("glass")))
    parts.append(box("win_i_frame_t", (0.14, 1.95, 0.09), (width / 2 - 0.02, 0, 2.26), m("wood")))
    parts.append(box("win_i_frame_b", (0.14, 1.95, 0.09), (width / 2 - 0.02, 0, 0.84), m("wood")))

    # A hanging bulb, the only light source modelled, which reads immediately as an inhabited room.
    parts.append(cyl("bulb_cord", 0.012, 0.7, (0, 0, height - 0.35), m("metal"), verts=6))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.075, location=(0, 0, height - 0.72))
    bulb = bpy.context.active_object
    bulb.name = "bulb"
    bulb.data.materials.append(m("lit"))
    parts.append(bulb)

    return join(parts, f"Interior_{name}")


def build_interiors(m, district="ashfield"):
    """Three interior variants, exported where the player will walk into them - not in the road.

    An earlier version offset the variants along Y by 20 m and joined them, which put three fully modelled
    rooms in the middle of the carriageway. Rendered from a street camera they read as a blank wall across
    the road. They are now parked behind the building line, off the road entirely, so the exported block
    cannot obstruct the play space even before a scene decides where to place a room.
    """
    objs = [
        build_interior_room(m, "A", width=7.0, depth=6.5, seed=3),
        build_interior_room(m, "B", width=9.0, depth=7.5, seed=5),
        build_interior_room(m, "C", width=5.5, depth=8.5, seed=8),
    ]
    for i, o in enumerate(objs):
        # +X is behind the right-hand terrace (facades sit at x = +/-9.6, masses extend outward), so 26 m
        # clears the building, and the Y offsets keep the three variants from overlapping each other.
        o.location.x += 26.0
        o.location.y += -30.0 + i * 20.0
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = f"{district.capitalize()}_Interiors"
    return ob


# --------------------------------------------------------------------------- props

def build_props(m, seed=21, district="ashfield", length=140.0, width=11.0):
    """Street furniture, per district.

    The previous version put the same bins, bollards, crates and skip on all six streets, which is the
    props half of the "every district is one street recoloured" problem. art_props.SETS holds a different
    set for each economy.
    """
    parts = art_props.build(m, district, length=length, width=width, seed=seed)
    return join(parts, f"{district.capitalize()}_Props")


# --------------------------------------------------------------------------- main

def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="game/assets/models")
    ap.add_argument("--district", default="ashfield")
    ap.add_argument("--only", default=None)
    ap.add_argument("--bake", action="store_true",
                    help="bake procedural surfaces to textures so they survive glTF export")
    ap.add_argument("--bake-size", type=int, default=1024)
    ap.add_argument("--tile", action="store_true",
                    help="export with per-material TILING textures (world-proportional UVs) instead of a "
                         "whole-block atlas; the atlas path is retained only for comparison")
    ap.add_argument("--tile-size", type=int, default=1024)
    ap.add_argument("--cube-size", type=float, default=0.85,
                    help="metres per UV tile; smaller = finer texel density")
    args = ap.parse_args(argv[1:])

    m = palette(args.district)
    d = args.out
    report = []

    jobs = [
        ("street", lambda: build_street(m)),
        ("buildings", lambda: build_buildings(m, district=args.district)),
        ("interiors", lambda: build_interiors(m, district=args.district)),
        ("props", lambda: build_props(m, district=args.district)),
    ]
    for name, fn in jobs:
        if args.only and args.only != name:
            continue
        reset()
        ob = fn()
        if args.tile:
            tex_dir = os.path.join(os.path.dirname(d.rstrip("/")), "textures", args.district)
            rep = district_tiles.tile_block(ob, tex_dir, f"{args.district}_{name}",
                                           size=args.tile_size, cube_size=args.cube_size)
            for r in rep:
                print("TILEMAT %-14s recipe=%-9s img=%s tiled=%s emissive=%s" %
                      (r["material"], r["recipe"], r["image"], r["tiled"], r["emissive"]))
        if args.bake:
            # Without this the GLB carries no base colour or roughness at all: the glTF exporter cannot
            # represent a procedural node network and omits the factors instead of approximating them.
            tex_dir = os.path.join(os.path.dirname(d.rstrip("/")), "textures", args.district)
            rep = art_bake.bake_block(ob, tex_dir, f"{args.district}_{name}",
                                      size=args.bake_size, samples=6)
            baked = [r for r in rep if not r.get("skipped")]
            print(f"BAKE {args.district}_{name} materials={len(rep)} baked={len(baked)}")
        path = os.path.join(d, f"{args.district}_{name}.glb")
        size = export(path)
        verts = len(ob.data.vertices)
        ob.data.calc_loop_triangles()
        tris = len(ob.data.loop_triangles)
        bb = [tuple(round(c, 2) for c in v) for v in ob.bound_box]
        report.append({"name": f"{args.district}_{name}", "bytes": size, "verts": verts,
                       "tris": tris, "objects": 1})
        print(f"BLOCK {args.district}_{name:12s} bytes={size:8d} verts={verts:6d} tris={tris:6d}")

    if not args.only:
        man = os.path.join(d, "blocks_manifest.json")
        existing = {}
        if os.path.exists(man):
            existing = json.load(open(man))
        existing[args.district] = report
        with open(man, "w") as fh:
            json.dump(existing, fh, indent=2)
        print(f"BLOCK wrote {len(report)} district files for '{args.district}'")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
