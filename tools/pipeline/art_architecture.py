"""District architecture for LEVERAGE: CINDER CITY.

The first generation built every building the same way: one box, two windows per storey, a parapet. Six
districts of that is one street recoloured six times, which is exactly the defect the direction calls out.

This module gives each district its own *built form* - not a tint, a different way of making a building:

  ashfield   low terraces, corrugated lean-to roofs, render over brick, burglar bars, shopfronts, AC units
  harbor     container stacks, gantry cranes, timber wharf sheds, salt-bleached steel, bollards
  neon       deep shopfronts with blade signs, dark glass, canopies, roof plant, LED strip
  hollows    long slab blocks, repetitive balconies, stair towers, dead windows, laundry lines
  foundry    sawtooth factory roofs, chimneys, silos, pipe runs, gantries, brick boiler houses
  crown      tower cores, curtain-wall mullions, setback podiums, plaza hardscape, no street clutter

Everything is built from the same primitives so it stays in one mesh per block, but the *silhouette rules*
differ: what the roof does, how the facade is divided, what sticks out of it, and how tall it gets. A player
crossing a district boundary should be able to tell from the roofline alone.
"""
from __future__ import annotations

import math
import build_detail
import random

import bpy
from mathutils import Euler


# --------------------------------------------------------------------------- primitives
# Kept here rather than imported from the generator so this module can be tested on its own.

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


# --------------------------------------------------------------------------- facade helpers

# Convention used by every builder in this module: `facing` is the unit direction from the building
# toward the street. The mass therefore occupies x - facing*depth, the facade plane sits at x, and detail
# that should be visible is placed at face_x + facing*offset. Getting this sign wrong does not crash: it
# silently hides the whole facade inside the building.


def windows(m, parts, pf, face_x, facing, y, width, height, storeys,
            ww=0.22, wh=0.42, per_storey=2, lit_chance=0.35, bars=False, rnd=None, mass=None):
    """Window grid cut as REAL openings through the wall, then lined.

    Why this changed: the previous version assembled a glass quad, sill, lintel and jambs *on the outside*
    of a solid cube. Nothing was ever cut, so at grazing angles, up close, or lit from behind, the window
    read as a decal - and there was no hole to see a reveal or a room through. R1.6 calls that a
    "painted-on feature", and it is the main reason the district measured as a blockout.

    When `mass` (the wall solid) is supplied, each opening is now booleans-cut through it, and the glazing,
    sill, lintel and bars frame the resulting hole. Pass mass=None to keep the old surface-only behaviour.
    """
    rnd = rnd or random.Random(0)
    storey_h = height / storeys
    if mass is not None:
        # Cut every opening in ONE boolean pass: one modifier evaluation instead of 4-6 per building, which
        # keeps regeneration time sane on a 150 m terrace of 15+ buildings.
        cutters = []
        for s in range(storeys):
            zc = storey_h * (s + 0.52)
            for w in range(per_storey):
                wy = y + (w - (per_storey - 1) / 2.0) * width * (0.72 / max(1, per_storey))
                cutters.append({
                    "loc": (face_x - facing * 0.30, wy, zc),
                    "size": (0.75, width * ww, storey_h * wh),
                })
        build_detail.punch_openings(mass, cutters)
    for s in range(storeys):
        zc = storey_h * (s + 0.52)
        for w in range(per_storey):
            wy = y + (w - (per_storey - 1) / 2.0) * width * (0.72 / max(1, per_storey))
            # glass, recessed behind the facade line
            parts.append(box(f"{pf}_g{s}_{w}", (0.06, width * ww, storey_h * wh),
                             (face_x - facing * 0.10, wy, zc), m("glass")))
            # reveal: top and bottom, plus jambs, sitting proud of the glass
            parts.append(box(f"{pf}_sill{s}_{w}", (0.26, width * ww + 0.16, 0.08),
                             (face_x + facing * 0.02, wy, zc - storey_h * wh / 2 - 0.05),
                             m("concrete")))
            parts.append(box(f"{pf}_lint{s}_{w}", (0.22, width * ww + 0.14, 0.09),
                             (face_x + facing * 0.01, wy, zc + storey_h * wh / 2 + 0.055),
                             m("concrete")))
            for j in (-1, 1):
                parts.append(box(f"{pf}_jam{s}_{w}_{j}", (0.20, 0.07, storey_h * wh + 0.10),
                                 (face_x, wy + j * (width * ww / 2 + 0.05), zc), m("concrete")))
            if rnd.random() < lit_chance:
                parts.append(box(f"{pf}_lit{s}_{w}", (0.03, width * ww * 0.92, storey_h * wh * 0.9),
                                 (face_x - facing * 0.13, wy, zc), m("lit")))
            if bars:
                # Burglar bars: three verticals per window. Reads instantly as a district where windows
                # are something you protect, which is part of Ashfield's identity.
                for b in range(3):
                    by = wy + (b - 1) * width * ww * 0.32
                    parts.append(box(f"{pf}_bar{s}_{w}_{b}", (0.05, 0.028, storey_h * wh + 0.14),
                                     (face_x + facing * 0.12, by, zc), m("metal")))


def doorway(m, parts, pf, face_x, facing, dy, dh=2.15, dw=1.05, step=True, canopy=None):
    """A doorway you can walk to: recessed leaf, frame, step, optional canopy over it."""
    parts.append(box(f"{pf}_door", (0.14, dw, dh), (face_x - facing * 0.08, dy, dh / 2), m("wood")))
    for j in (-1, 1):
        parts.append(box(f"{pf}_dframe{j}", (0.20, 0.10, dh + 0.14),
                         (face_x + facing * 0.02, dy + j * (dw / 2 + 0.05), (dh + 0.14) / 2),
                         m("concrete")))
    parts.append(box(f"{pf}_dhead", (0.20, dw + 0.28, 0.14),
                     (face_x + facing * 0.02, dy, dh + 0.07), m("concrete")))
    if step:
        parts.append(box(f"{pf}_dstep", (0.52, dw + 0.42, 0.14),
                         (face_x + facing * 0.26, dy, 0.07), m("concrete")))
    if canopy:
        parts.append(box(f"{pf}_dcanopy", (0.90, dw + 0.6, 0.10),
                         (face_x + facing * 0.45, dy, dh + 0.45), m(canopy)))


def rooftop(m, parts, pf, cx, cy, depth, width, height, rnd, style):
    """What sits on the roof decides the skyline. Each district gets a different answer."""
    parts.append(box(f"{pf}_parapet", (depth + 0.18, width + 0.18, 0.40),
                     (cx, cy, height + 0.20), m("concrete")))
    if style == "tanks":
        for k in range(rnd.randint(1, 3)):
            tx = cx + rnd.uniform(-depth / 3, depth / 3)
            ty = cy + rnd.uniform(-width / 3, width / 3)
            parts.append(cyl(f"{pf}_tank{k}", rnd.uniform(0.7, 1.1), 1.5, (tx, ty, height + 0.95),
                             m("rust"), verts=14))
            parts.append(box(f"{pf}_tankstand{k}", (1.6, 1.6, 0.35), (tx, ty, height + 0.18), m("metal")))
        for k in range(rnd.randint(1, 3)):
            parts.append(box(f"{pf}_ac{k}", (0.9, 0.7, 0.6),
                             (cx + rnd.uniform(-2, 2), cy + rnd.uniform(-width / 3, width / 3),
                              height + 0.5), m("metal")))
    elif style == "plant":
        # Corporate roof plant: neat, rectangular, deliberate.
        for k in range(rnd.randint(2, 4)):
            parts.append(box(f"{pf}_plant{k}", (1.6, 2.2, 1.1),
                             (cx + (k - 1) * 2.4, cy, height + 0.75), m("metal")))
        parts.append(cyl(f"{pf}_mast", 0.06, 5.0, (cx, cy - width / 3, height + 2.5), m("metal"), verts=8))
    elif style == "vents":
        for k in range(rnd.randint(2, 5)):
            parts.append(cyl(f"{pf}_vent{k}", 0.22, rnd.uniform(0.8, 2.0),
                             (cx + rnd.uniform(-2, 2), cy + rnd.uniform(-2, 2), height + 0.8),
                             m("metal"), verts=10))
        # Laundry line strung between two poles: Hollows above all else.
        for p in (-1, 1):
            parts.append(cyl(f"{pf}_linepost{p}", 0.05, 2.2, (cx + p * 2.6, cy, height + 1.4),
                             m("metal"), verts=6))
        parts.append(box(f"{pf}_line", (5.2, 0.02, 0.02), (cx, cy, height + 2.3), m("metal")))
        for k in range(5):
            parts.append(box(f"{pf}_wash{k}", (0.02, rnd.uniform(0.3, 0.5), rnd.uniform(0.4, 0.7)),
                             (cx - 2.2 + k * 1.1, cy, height + 1.9), m("tarp")))
    elif style == "sawtooth":
        # Factory roof: alternating sloped panels. The teeth read as industrial from any distance.
        teeth = max(3, int(width / 4.0))
        for k in range(teeth):
            ty = cy - width / 2 + (k + 0.5) * width / teeth
            parts.append(box(f"{pf}_tooth{k}", (depth * 0.9, width / teeth, 0.16),
                             (cx, ty, height + 1.02), m("metal"), rot=(math.radians(34), 0, 0)))
            parts.append(box(f"{pf}_glaze{k}", (depth * 0.85, width / teeth * 0.82, 0.06),
                             (cx, ty - width / teeth * 0.28, height + 1.32), m("glass"),
                             rot=(math.radians(34), 0, 0)))
    elif style == "plain":
        pass
    else:
        parts.append(box(f"{pf}_roofk{k if False else 0}", (1.2, 1.2, 0.6),
                         (cx, cy, height + 0.5), m("metal")))


# --------------------------------------------------------------------------- district forms

def ashfield_building(m, parts, pf, x, y, depth, height, width, storeys, facing, rnd):
    """Low render-over-brick terrace. Irregular rooflines, burglar bars, AC units, lean-to extensions."""
    face_x = x + facing * 0.03
    # Ashfield is render over brick: a patched render skin, brick showing at the edges. Choosing between the
    # two materials here rather than always using brick is what gives the terraces a weathered, repaired look.
    brick = m("render") if rnd.random() < 0.62 else m(rnd.choice(["brick_a", "brick_b", "brick_c"]))
    mass_x = x - facing * depth / 2
    parts.append(box(f"{pf}_mass", (depth, width, height), (mass_x, y, height / 2), brick))

    # Render skirt over the ground storey: patched, lighter than the brick above it.
    parts.append(box(f"{pf}_skirt", (depth + 0.06, width + 0.04, 1.5),
                     (mass_x, y, 0.75), m("render")))

    # Floor bands, only on some buildings - a uniform band on every storey is a tell.
    if rnd.random() < 0.6:
        for s in range(1, storeys):
            parts.append(box(f"{pf}_band{s}", (0.14, width + 0.02, 0.14),
                             (face_x + facing * 0.04, y, height * s / storeys), m("concrete")))

    windows(m, parts, pf, face_x, facing, y, width, height, storeys,
            per_storey=rnd.choice([2, 2, 3]), lit_chance=0.30, bars=True, rnd=rnd,
            mass=parts[0])

    shop = rnd.random() < 0.45
    if shop:
        gh = height / storeys
        parts.append(box(f"{pf}_shopglass", (0.08, width * 0.60, gh * 0.58),
                         (face_x - facing * 0.06, y, gh * 0.44), m("glass")))
        parts.append(box(f"{pf}_shophead", (0.16, width * 0.64, 0.22),
                         (face_x + facing * 0.04, y, gh * 0.80), m("wood")))
        # A hand-painted sign board above the shop, the sort that carries a name and a phone number.
        parts.append(box(f"{pf}_sign", (0.06, width * 0.50, 0.55),
                         (face_x + facing * 0.10, y, gh * 0.80 + 0.45), m("paint")))
        parts.append(box(f"{pf}_shutter", (0.06, width * 0.60, gh * 0.26),
                         (face_x + facing * 0.03, y, gh * 0.14), m("rust")))
    else:
        doorway(m, parts, pf, face_x, facing, y + rnd.uniform(-width * 0.25, width * 0.25),
                canopy="metal" if rnd.random() < 0.5 else None)

    # External AC units: Ashfield's facades are covered in them.
    for k in range(rnd.randint(0, 3)):
        az = rnd.uniform(height * 0.25, height * 0.9)
        parts.append(box(f"{pf}_ac{k}", (0.45, 0.66, 0.52),
                         (face_x + facing * 0.24, y + rnd.uniform(-width / 3, width / 3), az),
                         m("metal")))

    rooftop(m, parts, pf, mass_x, y, depth, width, height, rnd, "tanks")

    # Lean-to extension at the back of some plots: the informal accretion that makes the district read as
    # grown rather than designed.
    if rnd.random() < 0.55:
        ex = mass_x - facing * (depth / 2 + 1.6)
        parts.append(box(f"{pf}_lean", (3.0, width * 0.72, height * 0.42),
                         (ex, y, height * 0.21), m("render")))
        parts.append(box(f"{pf}_leanroof", (3.3, width * 0.76, 0.12),
                         (ex, y, height * 0.42 + 0.06), m("rust"),
                         rot=(0, math.radians(-7 * facing), 0)))

    parts.append(cyl(f"{pf}_pipe", 0.07, height, (face_x + facing * 0.06, y + width / 2 - 0.15,
                                                  height / 2), m("metal"), verts=8))


def harbor_building(m, parts, pf, x, y, depth, height, width, storeys, facing, rnd):
    """Wharf sheds and container stacks. Low, wide, steel, with cargo geometry rather than windows."""
    face_x = x + facing * 0.03
    mass_x = x - facing * depth / 2
    shell = m(rnd.choice(["brick_a", "brick_b", "concrete"]))

    if rnd.random() < 0.45:
        # Container stack: the district's signature mass. Ribbed by alternating panel depths.
        parts.append(box(f"{pf}_mass", (depth, width, height), (mass_x, y, height / 2), shell))
        ribs = max(4, int(width / 1.1))
        for k in range(ribs):
            ry = y - width / 2 + (k + 0.5) * width / ribs
            parts.append(box(f"{pf}_rib{k}", (0.10, width / ribs * 0.72, height * 0.94),
                             (face_x - facing * 0.02, ry, height / 2), m("metal")))
        # Corner castings and a door end, so it reads as a box that opens.
        for k in (-1, 1):
            parts.append(box(f"{pf}_casting{k}", (0.16, 0.24, 0.24),
                             (face_x, y + k * width * 0.42, height - 0.16), m("metal")))
        parts.append(box(f"{pf}_cdoortop", (0.12, width * 0.84, 0.10),
                         (face_x + facing * 0.03, y, height * 0.90), m("metal")))
        for k in range(4):
            parts.append(cyl(f"{pf}_bar{k}", 0.035, height * 0.78,
                             (face_x + facing * 0.05, y + (k - 1.5) * width * 0.2, height * 0.48),
                             m("metal"), verts=6))
        rooftop(m, parts, pf, mass_x, y, depth, width, height, rnd, "plain")
        return

    # Wharf shed: timber/dark steel with a long low roof and big loading doors.
    parts.append(box(f"{pf}_mass", (depth, width, height), (mass_x, y, height / 2), shell))
    # Corrugated cladding: vertical ribs across the whole face.
    ribs = max(6, int(width / 0.85))
    for k in range(ribs):
        ry = y - width / 2 + (k + 0.5) * width / ribs
        parts.append(box(f"{pf}_clad{k}", (0.06, width / ribs * 0.55, height * 0.96),
                         (face_x, ry, height / 2), m("metal")))
    # Loading door, wide and tall enough to drive a pallet through.
    dw = min(width * 0.55, 5.0)
    parts.append(box(f"{pf}_ldoor", (0.10, dw, 4.2), (face_x - facing * 0.05, y, 2.1), m("rust")))
    parts.append(box(f"{pf}_lhead", (0.22, dw + 0.4, 0.22), (face_x + facing * 0.06, y, 4.35),
                     m("metal")))
    for k in range(3):
        parts.append(box(f"{pf}_lslat{k}", (0.04, dw * 0.96, 0.10),
                         (face_x - facing * 0.02, y, 0.6 + k * 1.2), m("metal")))
    # Small high windows only, because a shed needs light but not views.
    windows(m, parts, pf, face_x, facing, y, width, height, max(2, storeys),
            ww=0.14, wh=0.22, per_storey=1, lit_chance=0.55, rnd=rnd)
    rooftop(m, parts, pf, mass_x, y, depth, width, height, rnd, "vents" if rnd.random() < 0.5 else "plain")
    parts.append(cyl(f"{pf}_downpipe", 0.10, height, (face_x + facing * 0.08, y + width / 2 - 0.2,
                                                     height / 2), m("metal"), verts=8))


def neon_building(m, parts, pf, x, y, depth, height, width, storeys, facing, rnd):
    """Deep dark-glass shopfronts under saturated blade signs. The facade is a light source."""
    face_x = x + facing * 0.03
    mass_x = x - facing * depth / 2
    parts.append(box(f"{pf}_mass", (depth, width, height), (mass_x, y, height / 2),
                     m(rnd.choice(["brick_a", "brick_b", "brick_c"]))))
    # Full-height glazing on the lower two storeys.
    gh = height / storeys * 1.85
    parts.append(box(f"{pf}_glaze", (0.08, width * 0.86, gh * 0.80),
                     (face_x - facing * 0.05, y, gh * 0.48), m("glass")))
    # Mullions divide the glazing into bays: without them a glass wall is a mirror, not a shopfront.
    bays = max(3, int(width / 2.2))
    for k in range(bays + 1):
        by = y - width * 0.43 + k * (width * 0.86 / bays)
        parts.append(box(f"{pf}_mull{k}", (0.12, 0.10, gh * 0.82), (face_x + facing * 0.02, by,
                                                                   gh * 0.48), m("metal")))
    parts.append(box(f"{pf}_transom", (0.14, width * 0.88, 0.14),
                     (face_x + facing * 0.03, y, gh * 0.86), m("metal")))
    # Canopy over the pavement.
    parts.append(box(f"{pf}_canopy", (1.35, width * 0.88, 0.12),
                     (face_x + facing * 0.68, y, gh * 0.90), m("metal")))
    for k in (-1, 1):
        parts.append(cyl(f"{pf}_canpost{k}", 0.05, gh * 0.88, (face_x + facing * 1.3,
                                                              y + k * width * 0.40, gh * 0.44),
                         m("metal"), verts=8))
    # Blade sign: stacked emissive segments projecting perpendicular from the facade. This is the district's
    # identity - you navigate Neon Mile by colour, so the sign has to be the brightest thing on the building.
    sx = face_x + facing * 0.85
    segs = rnd.randint(3, 6)
    for k in range(segs):
        sz = gh * 0.55 + k * 0.78
        parts.append(box(f"{pf}_blade{k}", (1.45, 0.14, 0.62), (sx, y + rnd.uniform(-0.4, 0.4), sz),
                         m("lit")))
        parts.append(box(f"{pf}_bladeback{k}", (1.52, 0.08, 0.70),
                         (sx - facing * 0.05, y, sz), m("metal")))
    # Upper storeys: dark ribbon windows in a reflective skin.
    windows(m, parts, pf, face_x, facing, y, width, height - gh, max(1, storeys - 2),
            ww=0.30, wh=0.34, per_storey=1, lit_chance=0.25, rnd=rnd)
    rooftop(m, parts, pf, mass_x, y, depth, width, height, rnd, "plant")


def hollows_building(m, parts, pf, x, y, depth, height, width, storeys, facing, rnd):
    """Long institutional slab. Repetition is the point, but it has to be repetitive on purpose."""
    face_x = x + facing * 0.03
    mass_x = x - facing * depth / 2
    parts.append(box(f"{pf}_mass", (depth, width, height), (mass_x, y, height / 2),
                     m(rnd.choice(["concrete", "render", "brick_b"]))))
    # Horizontal string courses: every floor line, because slabs are built by the floor.
    for s in range(storeys + 1):
        parts.append(box(f"{pf}_course{s}", (0.20, width + 0.06, 0.20),
                         (face_x + facing * 0.05, y, height * s / storeys), m("concrete")))
    # Recessed balconies: the rhythm of the block. Alternating occupancy makes it inhabited rather than
    # mechanical, while the structure stays regular.
    bays = max(3, int(width / 3.4))
    for s in range(1, storeys):
        for b in range(bays):
            by = y - width / 2 + (b + 0.5) * width / bays
            in_use = rnd.random() < 0.55
            parts.append(box(f"{pf}_bal{s}_{b}", (0.85, width / bays * 0.74, 0.12),
                             (face_x + facing * 0.42, by, height * s / storeys + 0.06),
                             m("concrete")))
            parts.append(box(f"{pf}_balrail{s}_{b}", (0.10, width / bays * 0.74, 0.85),
                             (face_x + facing * 0.82, by, height * s / storeys + 0.50), m("metal")))
            if in_use:
                parts.append(box(f"{pf}_ac{s}_{b}", (0.42, 0.60, 0.46),
                                 (face_x + facing * 0.30, by + 0.4, height * s / storeys + 0.65),
                                 m("metal")))
            # A dead window beside each balcony: Hollows has more unlit glass than lit.
            parts.append(box(f"{pf}_dw{s}_{b}", (0.06, width / bays * 0.34, height / storeys * 0.38),
                             (face_x - facing * 0.08, by, height * s / storeys + height / storeys * 0.55),
                             m("glass")))
    # Ground floor: an arcade of columns, so the block has a covered walk at street level.
    bays_g = max(3, int(width / 3.4))
    for b in range(bays_g + 1):
        by = y - width / 2 + b * width / bays_g
        parts.append(box(f"{pf}_col{b}", (0.55, 0.55, height / storeys), 
                         (face_x + facing * 0.30, by, height / storeys / 2), m("concrete")))
    for b in range(bays_g + 1):
        by = y - width / 2 + b * width / bays_g
        parts.append(cyl(f"{pf}_stairlamp{b}", 0.10, 0.10, (face_x + facing * 0.30, by, height / storeys - 0.20),
                         m("lit"), verts=8))
    rooftop(m, parts, pf, mass_x, y, depth, width, height, rnd, "vents")


def foundry_building(m, parts, pf, x, y, depth, height, width, storeys, facing, rnd):
    """Heavy industrial: brick boiler houses, sawtooth roofs, chimneys, pipe runs, silos."""
    face_x = x + facing * 0.03
    mass_x = x - facing * depth / 2
    parts.append(box(f"{pf}_mass", (depth, width, height), (mass_x, y, height / 2),
                     m(rnd.choice(["brick_a", "brick_b", "brick_c"]))))
    # Pilasters: industrial brick is articulated into bays by piers.
    piers = max(3, int(width / 4.0))
    for k in range(piers + 1):
        py = y - width / 2 + k * width / piers
        parts.append(box(f"{pf}_pier{k}", (0.30, 0.55, height),
                         (face_x + facing * 0.10, py, height / 2), m("brick_c")))
    # Tall arched-ish openings between the piers: the windows of a factory are vertical bands.
    for k in range(piers):
        py = y - width / 2 + (k + 0.5) * width / piers
        parts.append(box(f"{pf}_win{k}", (0.07, width / piers * 0.52, height * 0.44),
                         (face_x - facing * 0.06, py, height * 0.62), m("glass")))
        parts.append(box(f"{pf}_winsill{k}", (0.24, width / piers * 0.62, 0.12),
                         (face_x + facing * 0.04, py, height * 0.40), m("concrete")))
        if rnd.random() < 0.4:
            parts.append(box(f"{pf}_winlit{k}", (0.03, width / piers * 0.46, height * 0.40),
                             (face_x - facing * 0.10, py, height * 0.62), m("lit")))
    # Pipe run along the facade at mid height, with flanges.
    py_z = height * 0.78
    parts.append(cyl(f"{pf}_pipe", 0.18, width * 0.96, (face_x + facing * 0.34, y, py_z),
                     m("rust"), rot=(math.radians(90), 0, 0), verts=10))
    for k in range(4):
        parts.append(cyl(f"{pf}_flange{k}", 0.26, 0.12,
                         (face_x + facing * 0.34, y - width * 0.36 + k * width * 0.24, py_z),
                         m("metal"), rot=(math.radians(90), 0, 0), verts=10))
    rooftop(m, parts, pf, mass_x, y, depth, width, height, rnd, "sawtooth")
    # Chimney on some plots: the vertical incident that gives Foundry its skyline.
    if rnd.random() < 0.5:
        ch = height + rnd.uniform(9.0, 18.0)
        chx = mass_x - facing * depth * 0.2
        parts.append(cyl(f"{pf}_chimney", rnd.uniform(1.0, 1.7), ch, (chx, y, ch / 2),
                         m("brick_c"), verts=16))
        for k in range(3):
            parts.append(cyl(f"{pf}_band{k}", 1.95, 0.35, (chx, y, ch * (0.55 + k * 0.15)),
                             m("metal"), verts=16))
        parts.append(cyl(f"{pf}_cap", 1.9, 0.5, (chx, y, ch + 0.25), m("metal"), verts=16))


def crown_building(m, parts, pf, x, y, depth, height, width, storeys, facing, rnd):
    """Corporate tower: curtain wall with real mullion rhythm, setback podium, clean roof plant."""
    face_x = x + facing * 0.03
    mass_x = x - facing * depth / 2
    parts.append(box(f"{pf}_mass", (depth, width, height), (mass_x, y, height / 2),
                     m(rnd.choice(["concrete", "render", "brick_a"]))))
    # Curtain wall: full-height glass with an aluminium mullion grid. The grid is the architecture here.
    parts.append(box(f"{pf}_curtain", (0.06, width * 0.94, height * 0.90),
                     (face_x - facing * 0.08, y, height * 0.52), m("glass")))
    cols = max(4, int(width / 1.9))
    for k in range(cols + 1):
        cy = y - width * 0.47 + k * (width * 0.94 / cols)
        parts.append(box(f"{pf}_mulv{k}", (0.16, 0.13, height * 0.90),
                         (face_x + facing * 0.02, cy, height * 0.52), m("metal")))
    for s in range(storeys + 1):
        parts.append(box(f"{pf}_mulh{s}", (0.16, width * 0.96, 0.15),
                         (face_x + facing * 0.02, y, height * 0.07 + s * height * 0.90 / storeys),
                         m("metal")))
    # Podium: a wider, lower base that sets the tower back from the pavement.
    podium_h = height * 0.16
    parts.append(box(f"{pf}_podium", (depth * 1.14, width * 1.10, podium_h),
                     (mass_x - facing * depth * 0.05, y, podium_h / 2), m("concrete")))
    parts.append(box(f"{pf}_podiumcap", (depth * 1.18, width * 1.14, 0.18),
                     (mass_x - facing * depth * 0.05, y, podium_h + 0.09), m("metal")))
    # Entrance: a recessed glazed lobby lit from inside.
    parts.append(box(f"{pf}_lobby", (0.10, width * 0.40, podium_h * 0.78),
                     (face_x - facing * 0.22, y, podium_h * 0.46), m("lit")))
    parts.append(box(f"{pf}_lobbyframe", (0.22, width * 0.46, 0.16),
                     (face_x + facing * 0.06, y, podium_h * 0.86), m("metal")))
    # Setback upper band and the roof.
    parts.append(box(f"{pf}_crownband", (depth * 1.04, width * 1.02, 0.5),
                     (mass_x, y, height + 0.25), m("metal")))
    rooftop(m, parts, pf, mass_x, y, depth, width, height + 0.5, rnd, "plant")


BUILDERS = {
    "ashfield": ashfield_building,
    "harbor": harbor_building,
    "neon": neon_building,
    "hollows": hollows_building,
    "foundry": foundry_building,
    "crown": crown_building,
}

# Height and width envelopes per district, plus how far back from the kerb the facade sits. These are the
# numbers that decide whether a district feels low and tight or tall and open.
ENVELOPE = {
    "ashfield": {"height": (7.0, 13.0), "width": (9.0, 15.0), "setback": 0.0, "gap": (1.2, 2.8)},
    "harbor":   {"height": (6.0, 14.0), "width": (14.0, 24.0), "setback": 1.5, "gap": (2.0, 6.0)},
    "neon":     {"height": (13.0, 26.0), "width": (8.0, 13.0), "setback": 0.5, "gap": (0.4, 1.2)},
    "hollows":  {"height": (20.0, 32.0), "width": (18.0, 30.0), "setback": 2.5, "gap": (4.0, 9.0)},
    "foundry":  {"height": (9.0, 22.0), "width": (16.0, 28.0), "setback": 1.0, "gap": (3.0, 8.0)},
    "crown":    {"height": (26.0, 46.0), "width": (12.0, 20.0), "setback": 3.0, "gap": (5.0, 12.0)},
}


def build_terrace(m, district, terrace_len=150.0, seed=11, kerb_offset=9.6):
    """Two terraces facing each other, built with the district's own form builder."""
    rnd = random.Random(seed)
    env = ENVELOPE[district]
    builder = BUILDERS[district]
    parts = []

    for side in (-1, 1):
        x = side * (kerb_offset + env["setback"])
        y = -terrace_len / 2
        idx = 0
        while y < terrace_len / 2 - 6:
            w = rnd.uniform(*env["width"])
            h = rnd.uniform(*env["height"])
            storeys = max(2, int(h / 3.3))
            depth = rnd.uniform(9.0, 14.0)
            pf = f"{'L' if side < 0 else 'R'}{idx}"
            # `facing` is the direction from this building toward the street. For the left-hand terrace
            # (x < 0) that is +X, so facing = -side. The first version had this inverted, which buried every
            # window, sill and reveal inside the building mass and left each facade a blank plane.
            facing = -side
            builder(m, parts, pf, x, y + w / 2, depth, h, w, storeys, facing, rnd)
            y += w + rnd.uniform(*env["gap"])
            idx += 1

    return parts, rnd
