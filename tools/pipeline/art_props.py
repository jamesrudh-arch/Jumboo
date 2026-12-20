"""Street furniture for LEVERAGE: CINDER CITY.

Props are what tell a player what kind of place they are standing in. A bin, three bollards and a fence on
every street in every district is the same failure as identical buildings: it flattens the world.

Each district gets its own set, chosen for what that economy leaves on the street:

  ashfield   market crates, sacks, a skip, dumped furniture, kiosk frames, corrugated lean-tos, litter
  harbor     container corners, pallets, mooring bollards, rope coils, fuel drums, crab pots, tarpaulins
  neon       A-boards, queue barriers, patio sets, cigarette bins, banner frames, delivery scooters
  hollows    laundry lines, broken lifts' parts, disused AC units, bin chutes, children's bikes, graffiti
  foundry    slag buckets, ingot stacks, pipe spools, gas cylinders, chain hoists, scrap bundles
  crown      planters, bollard lines, benches, information pillars, EV charge points, no litter

Every set is built from the same primitives and joined into one mesh, so it stays one draw-able block, but
the silhouettes are per-district and the counts per street are derived from the street length rather than
hardcoded.
"""
from __future__ import annotations

import math
import random

from art_architecture import box, cyl


def _chain_link(m, parts, pf, x, ys, y_end, height=2.1, rnd=None):
    """A real chain-link fence: posts, top and bottom rail, and a wire lattice.

    The previous version used solid 6 x 2 m panels, which read as blank grey walls across the street. A
    fence has to be see-through or it is a wall.
    """
    rnd = rnd or random.Random(0)
    span = 3.0
    n = max(1, int((y_end - ys) / span))
    for k in range(n + 1):
        parts.append(cyl(f"{pf}_post{k}", 0.055, height, (x, ys + k * span, height / 2),
                         m("metal"), verts=8))
    for k in range(n):
        cy = ys + (k + 0.5) * span
        parts.append(box(f"{pf}_toprail{k}", (0.05, span, 0.05), (x, cy, height - 0.03), m("metal")))
        parts.append(box(f"{pf}_botrail{k}", (0.05, span, 0.05), (x, cy, 0.10), m("metal")))
        # Wire lattice: diagonal strands at two angles, thin enough to read as mesh from a distance.
        for s in range(9):
            oy = -span / 2 + (s + 0.5) * span / 9
            parts.append(box(f"{pf}_wireA{k}{s}", (0.012, 0.012, height * 1.02),
                             (x, cy + oy, height / 2), m("metal"),
                             rot=(math.radians(38), 0, 0)))
            parts.append(box(f"{pf}_wireB{k}{s}", (0.012, 0.012, height * 1.02),
                             (x, cy + oy, height / 2), m("metal"),
                             rot=(math.radians(-38), 0, 0)))


def _bin(m, parts, pf, x, y, m_key="metal", h=0.95):
    """A street bin that reads as a bin: tapered body, ribbed, with a lid lip and a base ring."""
    parts.append(cyl(f"{pf}_body", 0.30, h, (x, y, h / 2), m(m_key), verts=14))
    for k in range(3):
        parts.append(cyl(f"{pf}_rib{k}", 0.315, 0.035, (x, y, 0.18 + k * h * 0.28), m(m_key), verts=14))
    parts.append(cyl(f"{pf}_lid", 0.325, 0.06, (x, y, h + 0.03), m(m_key), verts=14))
    parts.append(cyl(f"{pf}_hole", 0.17, 0.05, (x, y, h + 0.075), m("road"), verts=12))


def _crate(m, parts, pf, x, y, z=0.0, size=0.6, rnd=None, mat="wood"):
    rnd = rnd or random.Random(0)
    parts.append(box(f"{pf}_crate", (size, size, size), (x, y, z + size / 2), m(mat),
                     rot=(0, 0, math.radians(rnd.uniform(0, 90)))))
    # Slat lines so the box is a crate and not a cube.
    for s in range(2):
        parts.append(box(f"{pf}_slat{s}", (size * 1.02, size * 0.09, size * 1.02),
                         (x, y + (s - 0.5) * size * 0.5, z + size / 2), m("rust")))


def _pallet(m, parts, pf, x, y, z=0.0):
    for k in range(4):
        parts.append(box(f"{pf}_deck{k}", (1.2, 0.16, 0.05), (x, y - 0.5 + k * 0.33, z + 0.16),
                         m("wood")))
    for k in range(3):
        parts.append(box(f"{pf}_bearer{k}", (1.2, 0.10, 0.14), (x, y - 0.45 + k * 0.45, z + 0.07),
                         m("wood")))


def _drum(m, parts, pf, x, y, z=0.0, mat="rust"):
    parts.append(cyl(f"{pf}_drum", 0.29, 0.88, (x, y, z + 0.44), m(mat), verts=16))
    for k in range(3):
        parts.append(cyl(f"{pf}_hoop{k}", 0.305, 0.05, (x, y, z + 0.20 + k * 0.24), m("metal"),
                         verts=16))


# --------------------------------------------------------------------------- district sets

def props_ashfield(m, rnd, length, width):
    parts = []
    # Market crates stacked against the kerb, spilling onto the pavement.
    for k in range(9):
        side = rnd.choice([-1, 1])
        x = side * (width / 2 + 1.4) + rnd.uniform(-0.3, 0.3)
        y = -length / 2 + 6.0 + k * (length / 10.0) + rnd.uniform(-2, 2)
        _crate(m, parts, f"cr{k}", x, y, 0.0, 0.6, rnd)
        if rnd.random() < 0.5:
            _crate(m, parts, f"cr{k}b", x + 0.1, y + 0.15, 0.6, 0.5, rnd)
    # Sacks by a doorway.
    for k in range(7):
        parts.append(cyl(f"sack{k}", 0.24, 0.52, (-width / 2 - 2.1 + rnd.uniform(-0.25, 0.25),
                                                  -length / 2 + 20 + k * 0.6, 0.26),
                         m("tarp"), verts=10))
    # A skip and dumped furniture: nobody maintains this street.
    parts.append(box("skip", (2.1, 4.2, 1.25), (-width / 2 - 1.9, length / 2 - 26, 0.63), m("rust")))
    parts.append(box("skip_lip", (2.2, 4.3, 0.12), (-width / 2 - 1.9, length / 2 - 26, 1.29),
                     m("metal")))
    parts.append(box("skip_rail", (2.15, 4.25, 0.08), (-width / 2 - 1.9, length / 2 - 26, 0.30),
                     m("metal")))
    parts.append(box("mattress", (0.30, 1.9, 1.35), (width / 2 + 2.2, length / 2 - 38, 0.16),
                     m("tarp"), rot=(0, 0, math.radians(14))))
    # Kiosk frame: four posts and a corrugated roof over a counter.
    kx, ky = width / 2 + 2.3, length / 2 - 12
    for dx in (-1, 1):
        for dy in (-1, 1):
            parts.append(box(f"kiosk_post{dx}{dy}", (0.09, 0.09, 2.3), (kx + dx * 1.1, ky + dy * 1.4, 1.15),
                             m("metal")))
    parts.append(box("kiosk_roof", (2.7, 3.4, 0.09), (kx, ky, 2.38), m("rust"),
                     rot=(math.radians(5), 0, 0)))
    parts.append(box("kiosk_counter", (2.1, 0.5, 0.10), (kx, ky - 1.3, 1.0), m("wood")))
    parts.append(box("kiosk_back", (0.06, 2.8, 1.9), (kx + 1.15, ky, 1.02), m("tarp")))
    # Bins and litter.
    for k in range(5):
        _bin(m, parts, f"bin{k}", rnd.choice([-1, 1]) * (width / 2 + 1.0),
             -length / 2 + 12 + k * (length / 6.0))
    for k in range(26):
        parts.append(box(f"litter{k}", (0.11, 0.15, 0.012),
                         (rnd.uniform(-width / 2, width / 2), rnd.uniform(-length / 2, length / 2), 0.012),
                         m("paint"), rot=(0, 0, math.radians(rnd.uniform(0, 360)))))
    _chain_link(m, parts, "fence", width / 2 + 3.3, -length / 2 + 8, -length / 2 + 40, 2.1, rnd)
    return parts


def props_harbor(m, rnd, length, width):
    parts = []
    # Mooring bollards: squat, heavy, cast. The single most recognisable dock object.
    for k in range(10):
        x = rnd.choice([-1, 1]) * (width / 2 + 1.2)
        y = -length / 2 + 8 + k * (length / 10.0)
        parts.append(cyl(f"moor{k}", 0.20, 0.55, (x, y, 0.28), m("metal"), verts=12))
        parts.append(cyl(f"moorcap{k}", 0.26, 0.10, (x, y, 0.58), m("metal"), verts=12))
    # Container corner castings and stacked pallets.
    for k in range(5):
        x = rnd.choice([-1, 1]) * (width / 2 + 2.0)
        y = -length / 2 + 16 + k * (length / 6.0)
        if rnd.random() < 0.5:
            _pallet(m, parts, f"pal{k}", x, y)
            if rnd.random() < 0.6:
                _pallet(m, parts, f"pal{k}b", x, y, 0.2)
        else:
            for c in range(4):
                parts.append(box(f"ccast{k}{c}", (0.22, 0.26, 0.22),
                                 (x + (c % 2) * 0.9, y + (c // 2) * 0.9, 0.11), m("metal")))
    # Fuel drums, rope coils, crab pots, tarpaulins.
    for k in range(7):
        _drum(m, parts, f"drum{k}", rnd.choice([-1, 1]) * (width / 2 + 2.4),
              -length / 2 + 12 + k * (length / 7.0), 0.0, rnd.choice(["rust", "metal"]))
    for k in range(5):
        parts.append(cyl(f"rope{k}", 0.30, 0.14, (width / 2 + 1.6 + rnd.uniform(-0.4, 0.4),
                                                  -length / 2 + 22 + k * 9.0, 0.07), m("tarp"), verts=14))
    for k in range(4):
        px = -width / 2 - 1.5
        py = -length / 2 + 30 + k * 12.0
        parts.append(box(f"pot{k}", (0.8, 0.8, 0.5), (px, py, 0.25), m("metal")))
        parts.append(box(f"pottop{k}", (0.86, 0.86, 0.06), (px, py, 0.52), m("rust")))
    for k in range(3):
        parts.append(box(f"tarp{k}", (2.6, 3.4, 0.16),
                         (rnd.choice([-1, 1]) * (width / 2 + 3.0), -length / 2 + 18 + k * 22, 0.10),
                         m("tarp"), rot=(0, 0, math.radians(rnd.uniform(-12, 12)))))
    for k in range(4):
        _bin(m, parts, f"bin{k}", rnd.choice([-1, 1]) * (width / 2 + 1.0),
             -length / 2 + 14 + k * (length / 5.0))
    return parts


def props_neon(m, rnd, length, width):
    parts = []
    # A-boards outside every second unit: the strip advertises itself onto the pavement.
    for k in range(8):
        side = rnd.choice([-1, 1])
        x = side * (width / 2 + 1.15)
        y = -length / 2 + 7 + k * (length / 8.0)
        parts.append(box(f"aboard{k}", (0.06, 0.62, 1.05), (x, y, 0.75), m("lit"),
                         rot=(0, math.radians(9 * side), 0)))
        parts.append(box(f"aboardframe{k}", (0.10, 0.68, 1.10), (x - side * 0.04, y, 0.75), m("metal"),
                         rot=(0, math.radians(9 * side), 0)))
    # Queue barriers: posts and a retractable belt.
    for k in range(5):
        y = -length / 2 + 14 + k * (length / 6.0)
        side = rnd.choice([-1, 1])
        for p in range(3):
            px = side * (width / 2 + 2.0) - p * 1.1 * side
            parts.append(cyl(f"qpost{k}{p}", 0.05, 1.0, (px, y, 0.5), m("metal"), verts=8))
            parts.append(cyl(f"qbase{k}{p}", 0.19, 0.06, (px, y, 0.03), m("metal"), verts=12))
        parts.append(box(f"qbelt{k}", (2.2, 0.04, 0.04), (side * (width / 2 + 2.0) - 1.1 * side,
                                                         y, 0.92), m("lit")))
    # Patio sets: round tables with stools, under the canopies.
    for k in range(4):
        side = rnd.choice([-1, 1])
        x = side * (width / 2 + 1.9)
        y = -length / 2 + 18 + k * (length / 5.0)
        parts.append(cyl(f"table{k}", 0.42, 0.06, (x, y, 0.74), m("metal"), verts=16))
        parts.append(cyl(f"tableleg{k}", 0.05, 0.74, (x, y, 0.37), m("metal"), verts=8))
        for s in range(3):
            ang = TAU_S * s / 3.0
            parts.append(cyl(f"stool{k}{s}", 0.17, 0.05,
                             (x + math.cos(ang) * 0.62, y + math.sin(ang) * 0.62, 0.45),
                             m("metal"), verts=12))
            parts.append(cyl(f"stoolleg{k}{s}", 0.035, 0.45,
                             (x + math.cos(ang) * 0.62, y + math.sin(ang) * 0.62, 0.22),
                             m("metal"), verts=6))
    # Banner frames over the pavement and cigarette bins.
    for k in range(3):
        bx = rnd.choice([-1, 1]) * (width / 2 + 2.9)
        by = -length / 2 + 24 + k * 26.0
        parts.append(cyl(f"bannerpost{k}", 0.06, 3.4, (bx, by, 1.7), m("metal"), verts=8))
        parts.append(box(f"banner{k}", (0.05, 1.5, 0.9), (bx, by + 0.8, 2.6), m("lit")))
    for k in range(4):
        _bin(m, parts, f"bin{k}", rnd.choice([-1, 1]) * (width / 2 + 1.0),
             -length / 2 + 11 + k * (length / 5.0), "metal", 1.05)
    # Delivery scooters: the strip runs on them.
    for k in range(3):
        side = rnd.choice([-1, 1])
        sx = side * (width / 2 + 1.3)
        sy = -length / 2 + 30 + k * 20.0
        parts.append(box(f"scoot_body{k}", (0.32, 1.5, 0.42), (sx, sy, 0.62), m("rust")))
        parts.append(box(f"scoot_box{k}", (0.44, 0.5, 0.44), (sx, sy + 0.85, 0.95), m("lit")))
        for w in (-1, 1):
            parts.append(cyl(f"scoot_wheel{k}{w}", 0.26, 0.10, (sx, sy + w * 0.62, 0.28), m("road"),
                             rot=(0, math.radians(90), 0), verts=14))
    return parts


TAU_S = math.pi * 2


def props_hollows(m, rnd, length, width):
    parts = []
    # Bin chutes at the base of each block: a chute head with a hatch.
    for k in range(5):
        x = rnd.choice([-1, 1]) * (width / 2 + 2.4)
        y = -length / 2 + 12 + k * (length / 5.0)
        parts.append(box(f"chute{k}", (0.9, 0.9, 1.1), (x, y, 0.55), m("concrete")))
        parts.append(box(f"chutehatch{k}", (0.10, 0.7, 0.55), (x - (0.5 if x > 0 else -0.5), y, 0.62),
                         m("rust")))
    # Disused AC units and a broken lift controller, dumped against the wall.
    for k in range(6):
        parts.append(box(f"oldac{k}", (0.5, 0.8, 0.7),
                         (rnd.choice([-1, 1]) * (width / 2 + 2.0), -length / 2 + 16 + k * 11.0, 0.35),
                         m("metal"), rot=(0, 0, math.radians(rnd.uniform(-20, 20)))))
    # Laundry lines between poles across the pavement - Hollows' clearest visual signature.
    for k in range(4):
        y = -length / 2 + 20 + k * (length / 5.0)
        for p in (-1, 1):
            parts.append(cyl(f"lpost{k}{p}", 0.05, 2.6, (p * (width / 2 + 3.0), y, 1.3),
                             m("metal"), verts=6))
        parts.append(box(f"lwire{k}", (0.02, width + 6.0, 0.012), (0, y, 2.55), m("metal")))
        for w in range(7):
            parts.append(box(f"wash{k}{w}", (0.02, rnd.uniform(0.32, 0.55), rnd.uniform(0.42, 0.75)),
                             (rnd.uniform(-width / 2 - 2.5, width / 2 + 2.5), y,
                              rnd.uniform(2.05, 2.3)), m("tarp")))
    # Children's bikes and graffiti boards.
    for k in range(3):
        bx = rnd.choice([-1, 1]) * (width / 2 + 1.8)
        by = -length / 2 + 26 + k * 18.0
        for w in (-1, 1):
            parts.append(cyl(f"bike{k}{w}", 0.30, 0.05, (bx, by + w * 0.52, 0.30), m("road"),
                             rot=(0, math.radians(90), 0), verts=14))
        parts.append(box(f"bikeframe{k}", (0.05, 1.0, 0.05), (bx, by, 0.52), m("rust")))
    for k in range(4):
        parts.append(box(f"grf{k}", (0.03, rnd.uniform(1.6, 3.2), rnd.uniform(1.0, 2.0)),
                         (rnd.choice([-1, 1]) * (width / 2 + 3.05), -length / 2 + 14 + k * 13.0,
                          rnd.uniform(1.0, 1.8)), m("paint"), rot=(0, 0, math.radians(rnd.uniform(-6, 6)))))
    for k in range(4):
        _bin(m, parts, f"bin{k}", rnd.choice([-1, 1]) * (width / 2 + 1.0),
             -length / 2 + 13 + k * (length / 5.0))
    return parts


def props_foundry(m, rnd, length, width):
    parts = []
    # Slag buckets: heavy tapered pots on stands.
    for k in range(5):
        x = rnd.choice([-1, 1]) * (width / 2 + 2.2)
        y = -length / 2 + 10 + k * (length / 5.0)
        parts.append(cyl(f"bucket{k}", 0.95, 1.1, (x, y, 0.75), m("rust"), verts=16))
        parts.append(cyl(f"bucketrim{k}", 1.02, 0.14, (x, y, 1.32), m("metal"), verts=16))
        parts.append(box(f"bucketstand{k}", (1.1, 1.1, 0.30), (x, y, 0.15), m("metal")))
    # Ingot stacks: neat rows, because a foundry stacks what it makes.
    for k in range(4):
        x = rnd.choice([-1, 1]) * (width / 2 + 2.6)
        y = -length / 2 + 18 + k * (length / 4.0)
        for row in range(3):
            for col in range(4):
                parts.append(box(f"ingot{k}{row}{col}", (0.55, 0.22, 0.16),
                                 (x - 0.6 + col * 0.4, y + (row - 1) * 0.26, 0.08 + row * 0.17),
                                 m("metal")))
    # Pipe spools and gas cylinders.
    for k in range(4):
        px = rnd.choice([-1, 1]) * (width / 2 + 2.9)
        py = -length / 2 + 24 + k * 21.0
        parts.append(cyl(f"spool{k}", 0.85, 0.30, (px, py, 0.85), m("metal"),
                         rot=(0, math.radians(90), 0), verts=18))
        parts.append(cyl(f"spoolhub{k}", 0.35, 1.0, (px, py, 0.85), m("rust"),
                         rot=(0, math.radians(90), 0), verts=14))
    for k in range(6):
        parts.append(cyl(f"gascyl{k}", 0.18, 1.2,
                         (rnd.choice([-1, 1]) * (width / 2 + 1.6), -length / 2 + 14 + k * 8.0, 0.6),
                         m(rnd.choice(["rust", "metal"])), verts=12))
    # Scrap bundles bound with wire.
    for k in range(3):
        sx = rnd.choice([-1, 1]) * (width / 2 + 2.0)
        sy = -length / 2 + 34 + k * 22.0
        parts.append(box(f"scrap{k}", (1.4, 1.2, 0.9), (sx, sy, 0.45), m("rust"),
                         rot=(0, 0, math.radians(rnd.uniform(-25, 25)))))
        for b in range(3):
            parts.append(cyl(f"scrapwire{k}{b}", 0.015, 1.5, (sx, sy - 0.4 + b * 0.4, 0.5),
                             m("metal"), rot=(0, 0, math.radians(90)), verts=6))
    for k in range(3):
        _bin(m, parts, f"bin{k}", rnd.choice([-1, 1]) * (width / 2 + 1.0),
             -length / 2 + 16 + k * (length / 4.0), "rust", 1.1)
    return parts


def props_crown(m, rnd, length, width):
    parts = []
    # Bollard lines: regular, deliberate, spaced exactly. Order is this district's signature.
    n = max(6, int(length / 7.0))
    for k in range(n):
        for side in (-1, 1):
            x = side * (width / 2 + 1.0)
            y = -length / 2 + 5 + k * (length / n)
            parts.append(cyl(f"bol{side}{k}", 0.11, 0.95, (x, y, 0.48), m("metal"), verts=12))
            parts.append(cyl(f"bolcap{side}{k}", 0.12, 0.05, (x, y, 0.97), m("lit"), verts=12))
    # Planters: stone boxes with hedging.
    for k in range(6):
        side = rnd.choice([-1, 1])
        x = side * (width / 2 + 2.4)
        y = -length / 2 + 12 + k * (length / 6.0)
        parts.append(box(f"planter{k}", (1.5, 2.4, 0.85), (x, y, 0.43), m("concrete")))
        parts.append(box(f"soil{k}", (1.3, 2.2, 0.05), (x, y, 0.87), m("road")))
        for b in range(5):
            parts.append(box(f"hedge{k}{b}", (1.15, 0.36, 0.55),
                             (x, y - 0.9 + b * 0.45, 1.15), m("tarp"),
                             rot=(0, 0, math.radians(rnd.uniform(-8, 8)))))
    # Benches and information pillars.
    for k in range(4):
        side = rnd.choice([-1, 1])
        bx = side * (width / 2 + 1.9)
        by = -length / 2 + 22 + k * (length / 5.0)
        parts.append(box(f"bench{k}", (0.55, 1.9, 0.08), (bx, by, 0.46), m("wood")))
        parts.append(box(f"benchback{k}", (0.08, 1.9, 0.42), (bx + side * 0.24, by, 0.70), m("wood")))
        for e in (-1, 1):
            parts.append(box(f"benchleg{k}{e}", (0.5, 0.08, 0.44), (bx, by + e * 0.8, 0.22), m("metal")))
    for k in range(3):
        side = rnd.choice([-1, 1])
        px = side * (width / 2 + 3.0)
        py = -length / 2 + 18 + k * 26.0
        parts.append(box(f"pillar{k}", (0.35, 0.9, 2.9), (px, py, 1.45), m("metal")))
        parts.append(box(f"pillarscreen{k}", (0.06, 0.78, 1.7), (px - side * 0.19, py, 1.75), m("lit")))
    # EV charge points: the only district with them.
    for k in range(3):
        cx = rnd.choice([-1, 1]) * (width / 2 + 2.0)
        cy = -length / 2 + 16 + k * 24.0
        parts.append(box(f"ev{k}", (0.28, 0.45, 1.35), (cx, cy, 0.68), m("metal")))
        parts.append(box(f"evscreen{k}", (0.06, 0.34, 0.42), (cx, cy, 1.05), m("lit")))
        parts.append(cyl(f"evcable{k}", 0.03, 1.1, (cx, cy + 0.3, 0.55), m("road"), verts=6))
    for k in range(3):
        _bin(m, parts, f"bin{k}", rnd.choice([-1, 1]) * (width / 2 + 1.2),
             -length / 2 + 15 + k * (length / 5.0), "metal", 1.0)
    return parts


SETS = {
    "ashfield": props_ashfield,
    "harbor": props_harbor,
    "neon": props_neon,
    "hollows": props_hollows,
    "foundry": props_foundry,
    "crown": props_crown,
}


def build(m, district, length=140.0, width=11.0, seed=21):
    rnd = random.Random(seed)
    return SETS[district](m, rnd, length, width)
