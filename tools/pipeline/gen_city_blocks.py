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
    """Material accessor keyed by name.

    Deliberately resolves through bpy.data every call instead of caching Python references: `reset()`
    clears the file, which invalidates any held Material pointer (ReferenceError: StructRNA removed).
    Resolving by name is cheap and survives a reset.
    """
    p = PALETTES[district]

    def m(key):
        if key not in p:
            raise KeyError(f"palette '{district}' has no key '{key}'")
        rgba, rough = p[key]
        return make_mat(f"{district}_{key}", rgba, rough)
    return m


def make_mat(name, rgba, rough, metal=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = rgba
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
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
        # recess box pushed into the mass, then frame and step
        parts.append(box(f"{name_prefix}_door_recess", (0.20, dw, dh),
                         (face_x + facing * 0.10, dy, dh / 2), m("wood")))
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

    # Downpipe on the party wall.
    parts.append(cyl(f"{name_prefix}_pipe", 0.07, height,
                     (face_x + facing * 0.06, y + width / 2 - 0.15, height / 2),
                     m("metal"), verts=8))

    return parts


def build_buildings(m, terrace_len=132.0, seed=11, district="ashfield"):
    """Two terraces facing each other across the street, shaped by the district profile."""
    rnd = random.Random(seed)
    profile = PROFILES.get(district, PROFILES["ashfield"])
    parts = []
    # Each side: a row of buildings of varied width, height and storey count.
    for side in (-1, 1):
        x = side * 9.6
        y = -terrace_len / 2
        idx = 0
        while y < terrace_len / 2 - 6:
            w = rnd.uniform(*profile["width"])
            h = rnd.uniform(*profile["height"])
            storeys = max(int(profile["storeys"]), int(h / 3.4))
            depth = rnd.choice([9.0, 11.0, 12.5])
            shop = rnd.random() < profile["shopfront"]
            door = rnd.choice([-w * 0.28, 0.0, w * 0.28])
            pf = f"{'L' if side < 0 else 'R'}{idx}"
            parts += building_face(m, pf, x, y + w / 2, depth, h, w, storeys,
                                  facing=(-1 if side < 0 else 1), door_slot=door,
                                  shopfront=shop, rnd=rnd)

            # Fire escape on roughly half the buildings: landings and ladders between storeys.
            if rnd.random() < profile["fire_escape"] and storeys >= 3:
                fx = x + (-1 if side < 0 else 1) * 0.6
                for s in range(1, storeys):
                    z = h * s / storeys
                    parts.append(box(f"{pf}_landing{s}", (1.1, w * 0.5, 0.08),
                                     (fx + (-1 if side < 0 else 1) * 0.5, y + w / 2, z), m("metal")))
                    parts.append(box(f"{pf}_rail{s}", (1.1, 0.06, 0.9),
                                     (fx + (-1 if side < 0 else 1) * 0.5, y + w / 2 - w * 0.25, z + 0.45),
                                     m("metal")))
                    parts.append(box(f"{pf}_ladder{s}", (0.5, 0.08, h / storeys),
                                     (fx, y + w / 2 + w * 0.2, z - h / storeys / 2), m("metal"),
                                     rot=(math.radians(18), 0, 0)))
            district_extras(m, profile, parts, x, y + w / 2, w, h,
                            (-1 if side < 0 else 1), rnd, pf)
            y += w + 0.6
            idx += 1

    # A cross-street building block closing the far end, so the street has a destination.
    parts.append(box("end_block", (22.0, 13.0, 15.0), (0, -terrace_len / 2 - 5.0, 7.5), m("brick_c")))
    parts.append(box("end_block_band", (22.4, 13.4, 0.3), (0, -terrace_len / 2 - 5.0, 15.2),
                     m("concrete")))

    # Street lamps, both sides, staggered.
    for side in (-1, 1):
        for k in range(9):
            yy = -terrace_len / 2 + 7.0 + k * 15.5
            xx = side * 7.4
            parts.append(cyl(f"lamp_post_{side}_{k}", 0.09, 7.0, (xx, yy, 3.5), m("metal"), verts=10))
            parts.append(box(f"lamp_arm_{side}_{k}", (1.5, 0.10, 0.10), (xx - side * 0.7, yy, 6.9),
                             m("metal")))
            parts.append(box(f"lamp_head_{side}_{k}", (0.62, 0.26, 0.14), (xx - side * 1.35, yy, 6.82),
                             m("metaL") if False else m("metal")))
            parts.append(box(f"lamp_glow_{side}_{k}", (0.50, 0.20, 0.05),
                             (xx - side * 1.35, yy, 6.74), m("lit")))

    return join(parts, "Ashfield_Buildings")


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


def build_interiors(m):
    """Three interior variants, so entering different buildings is not always the same room."""
    objs = [
        build_interior_room(m, "A", width=7.0, depth=6.5, seed=3),
        build_interior_room(m, "B", width=9.0, depth=7.5, seed=5),
        build_interior_room(m, "C", width=5.5, depth=8.5, seed=8),
    ]
    # Offset them along +Y so they export as one file without coincident geometry.
    for i, o in enumerate(objs):
        o.location.y += i * 20.0
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = "Ashfield_Interiors"
    return ob


# --------------------------------------------------------------------------- props

def build_props(m, seed=21):
    rnd = random.Random(seed)
    parts = []
    # Bins, crates, bollards, a dumped mattress, pallets, a chain fence, sacks, a skip.
    for k in range(10):
        x = rnd.uniform(-5.0, 5.0)
        y = -60.0 + k * 13.0 + rnd.uniform(-3, 3)
        parts.append(cyl(f"bin_{k}", 0.32, 0.95, (x, y, 0.48), m("metal"), verts=12))
        parts.append(cyl(f"bin_lid_{k}", 0.34, 0.06, (x, y, 0.98), m("metal"), verts=12))

    for k in range(8):
        x = rnd.choice([-6.6, 6.6]) + rnd.uniform(-0.4, 0.4)
        y = -55.0 + k * 15.0
        parts.append(box(f"crate_{k}", (0.62, 0.62, 0.62), (x, y, 0.31), m("wood"),
                         rot=(0, 0, math.radians(rnd.uniform(0, 90)))))
        parts.append(box(f"crate_b_{k}", (0.5, 0.5, 0.5), (x + 0.1, y + 0.2, 0.86), m("wood"),
                         rot=(0, 0, math.radians(rnd.uniform(0, 90)))))

    for k in range(18):
        y = -62.0 + k * 7.2
        for s in (-1, 1):
            parts.append(cyl(f"bollard_{s}_{k}", 0.09, 1.0, (s * 6.5, y, 0.5), m("metal"), verts=8))
            parts.append(cyl(f"bollard_cap_{s}_{k}", 0.11, 0.07, (s * 6.5, y, 1.02), m("paint"),
                             verts=8))

    # A dumped mattress and a skip, the sort of thing that says nobody maintains this street.
    parts.append(box("mattress", (0.35, 1.9, 1.4), (5.4, 8.0, 0.18), m("tarp"),
                     rot=(0, 0, math.radians(14))))
    parts.append(box("skip", (2.2, 4.0, 1.3), (-5.6, 22.0, 0.65), m("rust")))
    parts.append(box("skip_lip", (2.3, 4.1, 0.12), (-5.6, 22.0, 1.33), m("metal")))

    # Chain-link fence along one side, panels with posts.
    for k in range(12):
        y = -66.0 + k * 6.0
        parts.append(cyl(f"fence_post_{k}", 0.055, 2.1, (8.4, y, 1.05), m("metal"), verts=8))
        parts.append(box(f"fence_panel_{k}", (0.03, 6.0, 2.0), (8.4, y + 3.0, 1.05), m("metal")))
        parts.append(box(f"fence_rail_{k}", (0.05, 6.0, 0.06), (8.4, y + 3.0, 2.02), m("metal")))

    # Sacks by a doorway and scattered litter.
    for k in range(6):
        parts.append(cyl(f"sack_{k}", 0.24, 0.5, (-6.2 + rnd.uniform(-0.2, 0.2),
                                                  30.0 + k * 0.55, 0.25), m("tarp"), verts=9))
    for k in range(20):
        parts.append(box(f"litter_{k}", (0.10, 0.14, 0.01),
                         (rnd.uniform(-6, 6), rnd.uniform(-65, 65), 0.02), m("paint"),
                         rot=(0, 0, math.radians(rnd.uniform(0, 360)))))

    return join(parts, "Ashfield_Props")


# --------------------------------------------------------------------------- main

def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="game/assets/models")
    ap.add_argument("--district", default="ashfield")
    ap.add_argument("--only", default=None)
    args = ap.parse_args(argv[1:])

    m = palette(args.district)
    d = args.out
    report = []

    jobs = [
        ("street", lambda: build_street(m)),
        ("buildings", lambda: build_buildings(m, district=args.district)),
        ("interiors", lambda: build_interiors(m)),
        ("props", lambda: build_props(m)),
    ]
    for name, fn in jobs:
        if args.only and args.only != name:
            continue
        reset()
        ob = fn()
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
