"""
facade.py - the bay system.

The previous street was boxes. A box facade fails because elevation is almost entirely
glazing, and glazing needs a hole with depth behind it. This module builds the hole.

Local space for every facade: width along X, height along Z, front face plane at y = 0,
wall thickness extends toward +Y. The caller rotates and places it.

Scale is real:
    storey        3.55 m
    ground floor  4.60 m
    bay           2.10 m
    wall          0.35 m thick
    reveal        0.17 m deep  (glass sits 0.18 m behind the face)
    sill           0.09 m proud
    cornice        0.32 m proud
"""
import bpy, math, random
from mathutils import Vector, Matrix
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
from streetlib import box, mesh_from, join, mat_pbr, mat_glass, mat_lit, tex_set

STOREY   = 3.55
GROUND   = 4.60
BAY      = 2.10
WALL_T   = 0.35
SILL_H   = 0.85      # head height of the opening above the storey floor
HEAD_H   = 0.50      # spandrel above the opening
REVEAL   = 0.18      # glass setback
SILL_P   = 0.09
CORN_P   = 0.32


def facade(width, storeys, mat_wall, mat_glass, lit_mats,
           ground="shopfront", bay=BAY, seed=0, name="facade"):
    """Build one facade in local space. Returns (wall_obj, glass_objs, lit_objs).

    Openings are cut by building the wall as piers and spandrels rather than with a
    boolean - exact, cheap, and it never leaves the shading artefacts a boolean does.
    """
    rng = random.Random(seed)
    wall_parts, glass_parts, lit_parts = [], [], []

    # ---- storey bands
    bands = [(0.0, GROUND)]
    z = GROUND
    for i in range(storeys):
        bands.append((z, z + STOREY)); z += STOREY
    total_h = bands[-1][1]

    n_bays = max(1, round(width / bay))
    actual_bay = width / n_bays
    open_w = actual_bay * 0.58          # window is 58% of the bay: piers read solid

    def z_range(bi):
        z0, z1 = bands[bi]
        if bi == 0 and ground == "shopfront":
            return z0 + 0.90, z1 - 0.75   # stall riser + fascia band
        if bi == 0 and ground == "solid":
            return None                   # no opening at all
        return z0 + SILL_H, z1 - HEAD_H

    for bi, (z0, z1) in enumerate(bands):
        zr = z_range(bi)
        if zr is None:
            wall_parts.append(box(f"{name}_band{bi}", -width/2, 0, z0, width/2, WALL_T, z1, mat_wall))
            continue
        oz0, oz1 = zr
        # spandrel below the openings, and the head band above
        wall_parts.append(box(f"{name}_b{bi}_low", -width/2, 0, z0, width/2, WALL_T, oz0, mat_wall))
        wall_parts.append(box(f"{name}_b{bi}_high", -width/2, 0, oz1, width/2, WALL_T, z1, mat_wall))

        # piers between the openings
        eye = (oz0 + oz1) * 0.5
        lit_here = rng.random() < 0.55
        for b in range(n_bays):
            cx = -width/2 + actual_bay * (b + 0.5)
            x0, x1 = cx - open_w/2, cx + open_w/2
            # left pier runs to the opening edge; last bay closes the right end
            px0 = -width/2 + actual_bay * b
            wall_parts.append(box(f"{name}_b{bi}_p{b}", px0, 0, oz0, x0, WALL_T, oz1, mat_wall))
            if b == n_bays - 1:
                wall_parts.append(box(f"{name}_b{bi}_end", x1, 0, oz0, width/2, WALL_T, oz1, mat_wall))

            # ---- the glazing itself
            gy = REVEAL
            glass_parts.append(box(f"{name}_g{bi}_{b}", x0, gy, oz0, x1, gy + 0.012, oz1, mat_glass))

            # perimeter frame, 70 mm, sits just in front of the glass
            f = 0.07; fy0 = gy - 0.02
            frame_mat = mat_wall
            for nm, (ax0, ax1, az0, az1) in {
                "l": (x0, x0+f, oz0, oz1), "r": (x1-f, x1, oz0, oz1),
                "b": (x0, x1, oz0, oz0+f), "t": (x0, x1, oz1-f, oz1),
            }.items():
                wall_parts.append(box(f"{name}_f{bi}_{b}_{nm}", ax0, fy0, az0, ax1, fy0+0.05, az1, frame_mat))

            # ---- mullions: one vertical at centre, one transom at 62% height
            mw = 0.05
            mx = (x0 + x1) * 0.5
            wall_parts.append(box(f"{name}_m{bi}_{b}v", mx-mw/2, fy0, oz0, mx+mw/2, fy0+0.05, oz1, frame_mat))
            tz = oz0 + (oz1 - oz0) * 0.62
            wall_parts.append(box(f"{name}_m{bi}_{b}t", x0, fy0, tz-mw/2, x1, fy0+0.05, tz+mw/2, frame_mat))

            # ---- lit interior behind the glass: this is what sells a night facade
            if lit_here and lit_mats:
                lm = rng.choice(lit_mats)
                # a room, not a bulb: emissive plane 0.55 m behind, plus side returns
                by = REVEAL + 0.55
                lit_parts.append(box(f"{name}_l{bi}_{b}", x0+0.02, by, oz0+0.02,
                                     x1-0.02, by+0.02, oz1-0.02, lm))
                # ceiling bounce inside the reveal, so the reveal isn't a black slot
                wall_parts.append(box(f"{name}_lr{bi}_{b}", x0, REVEAL+0.02, oz1-0.10,
                                      x1, by, oz1, mat_wall))

            # ---- sill, proud of the face
            if bi > 0 or ground != "shopfront":
                wall_parts.append(box(f"{name}_s{bi}_{b}", x0-0.05, -SILL_P, oz0-0.05,
                                      x1+0.05, 0.02, oz0, mat_wall))

        # ---- one string course per storey, 60 mm proud: the shadow line that reads at distance
        wall_parts.append(box(f"{name}_sc{bi}", -width/2, -0.06, z1-0.10, width/2, 0.02, z1, mat_wall))

    # ---- ground floor: shopfront fascia + stall riser
    if ground == "shopfront":
        wall_parts.append(box(f"{name}_riser", -width/2, -0.04, 0.0, width/2, WALL_T, 0.90, mat_wall))
        # fascia band above the glass
        wall_parts.append(box(f"{name}_fascia", -width/2, -0.10, GROUND-0.75, width/2, WALL_T, GROUND-0.10, mat_wall))

    # ---- cornice
    wall_parts.append(box(f"{name}_cornice", -width/2-0.10, -CORN_P, total_h-0.45,
                          width/2+0.10, 0.02, total_h, mat_wall))
    # ---- parapet
    wall_parts.append(box(f"{name}_parapet", -width/2, 0, total_h, width/2, WALL_T, total_h+0.65, mat_wall))

    w = join(wall_parts, f"{name}_wall")
    g = join(glass_parts, f"{name}_glass")
    l = join(lit_parts, f"{name}_lit")
    return w, g, l, total_h


def curtain_wall(width, storeys, mat_mull, mat_glass, lit_mats, seed=0, name="cw"):
    """A modern glass frontage: horizontal spandrel bands, vertical mullions, big panes.

    Deliberately a different language to the masonry facades, because a city where every
    building is the same building is the tell.
    """
    rng = random.Random(seed)
    total_h = GROUND + STOREY * storeys
    mull, glass, lit = [], [], []
    n = max(1, round(width / 1.55))
    unit = width / n

    for i in range(n + 1):
        x = -width/2 + unit * i
        mull.append(box(f"{name}_m{i}", x-0.06, -0.06, 0.0, x+0.06, 0.30, total_h, mat_mull))
    for s_i, (z0, z1) in enumerate([(0, GROUND)] + [(GROUND+STOREY*i, GROUND+STOREY*(i+1)) for i in range(storeys)]):
        # spandrel band: solid, 0.80 m
        mull.append(box(f"{name}_sp{s_i}", -width/2, -0.02, z1-0.80, width/2, 0.30, z1, mat_mull))
        glass.append(box(f"{name}_g{s_i}", -width/2, 0.10, z0+0.05, width/2, 0.115, z1-0.80, mat_glass))
        if lit_mats and rng.random() < 0.75:
            lm = rng.choice(lit_mats)
            lit.append(box(f"{name}_l{s_i}", -width/2+0.05, 0.85, z0+0.10,
                           width/2-0.05, 0.87, z1-0.85, lm))
        # horizontal transom
        mull.append(box(f"{name}_t{s_i}", -width/2, -0.04, z0+0.05, width/2, 0.28, z0+0.11, mat_mull))

    mull.append(box(f"{name}_cap", -width/2-0.08, -0.16, total_h, width/2+0.08, 0.30, total_h+0.55, mat_mull))
    return join(mull, f"{name}_mull"), join(glass, f"{name}_glass"), join(lit, f"{name}_lit"), total_h
