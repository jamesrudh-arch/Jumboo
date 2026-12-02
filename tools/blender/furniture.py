"""Build the street furniture in Blender: bollard, litter bin, bench, hydrant, planter, sign.

These are the objects a player walks past at arm's length, and the ones that read worst when
they are boxes. A bench is slats with a curve in them; a bin has a taper, a rim and a lid; a
hydrant has a body, a bonnet and two nozzles. All of them are cheap at the polygon count that
matters and all of them are here rather than as stacked `BoxMesh`es in `street_furniture.gd`.

Object origin is at the base of each item, on the ground, with +Y facing the road.
Scale in metres: a bollard is 0.95 m, a bench seat is 0.45 m high.

    tools/blender/run.sh tools/blender/furniture.py            # all
    tools/blender/run.sh tools/blender/furniture.py bench      # one
"""
from __future__ import annotations

import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from blender import lib  # noqa: E402

OUT = os.environ.get("BLENDER_OUT", "/tmp/blend-furniture")

METAL = lambda: lib.material("FurnMetal", lib.srgb("#3b4147"), 0.42, 0.85)
DARK = lambda: lib.material("FurnDark", lib.srgb("#20262b"), 0.55, 0.4)
STEEL = lambda: lib.material("FurnSteel", lib.srgb("#8c959c"), 0.28, 0.9)
PAINT = lambda: lib.material("FurnPaint", lib.srgb("#4a6b54"), 0.5, 0.15)
HYDRANT = lambda: lib.material("FurnHydrant", lib.srgb("#a8402f"), 0.45, 0.2)
TIMBER = lambda: lib.material("FurnTimber", lib.srgb("#6b4a32"), 0.72)
LEAF = lambda: lib.material("FurnLeaf", lib.srgb("#2f4a33"), 0.85)
SOIL = lambda: lib.material("FurnSoil", lib.srgb("#241a14"), 0.95)
PAPER = lambda: lib.material("FurnPaper", lib.srgb("#cfc7b4"), 0.8)


def bollard():
    """A cast-iron bollard: a fluted shaft on a spreading base, with a domed cap.

    The lathe profile is the whole object. A cylinder with a sphere on top - which is what a
    bollard usually gets reduced to - has no waist and no foot, and the foot is what makes it
    look like it is fixed into the ground rather than standing on it.
    """
    parts = []
    profile = [
        (0.000, 0.000), (0.135, 0.000), (0.135, 0.030), (0.118, 0.048),
        (0.092, 0.070), (0.078, 0.110), (0.074, 0.300), (0.078, 0.560),
        (0.086, 0.700), (0.104, 0.760), (0.104, 0.792), (0.086, 0.812),
        (0.086, 0.885), (0.070, 0.912), (0.038, 0.930), (0.000, 0.936),
    ]
    parts.append(lib.lathe(profile, "BollardShaft", METAL(), steps=26))
    # Two raised bands round the shaft, so it is not one smooth extrusion.
    for h in (0.250, 0.640):
        band = lib.lathe([(0.000, -0.012), (0.082, -0.012), (0.086, 0.000),
                          (0.082, 0.012), (0.000, 0.012)], "BollardBand", METAL(), steps=26)
        band.location = (0.0, 0.0, h)
        parts.append(band)
    # A reflective collar near the top.
    collar = lib.lathe([(0.000, 0.000), (0.090, 0.000), (0.090, 0.055),
                        (0.000, 0.055)], "BollardCollar", STEEL(), steps=26)
    collar.location = (0.0, 0.0, 0.700)
    parts.append(collar)
    return lib.join(parts, "Bollard")


def bin_():
    """A litter bin: tapered body, a lipped mouth, a domed lid with a slot, and a bracket."""
    parts = []
    body = lib.lathe([
        (0.000, 0.000), (0.230, 0.000), (0.238, 0.020), (0.238, 0.055),
        (0.250, 0.075), (0.262, 0.300), (0.266, 0.700), (0.262, 0.840),
        (0.272, 0.862), (0.272, 0.884), (0.252, 0.892), (0.252, 0.900),
        (0.000, 0.900),
    ], "BinBody", DARK(), steps=26)
    parts.append(body)
    # Rim ring, standing proud of the mouth.
    parts.append(lib.lathe([(0.000, 0.884), (0.282, 0.884), (0.288, 0.900),
                            (0.282, 0.918), (0.000, 0.918)], "BinRim", METAL(), steps=26))
    # Domed lid.
    lid = lib.lathe([(0.000, 0.000), (0.286, 0.000), (0.280, 0.040),
                     (0.250, 0.078), (0.180, 0.108), (0.090, 0.124),
                     (0.000, 0.130)], "BinLid", METAL(), steps=26)
    lid.location = (0.0, 0.0, 0.918)
    parts.append(lid)
    # The slot in the lid, as a real opening: a short recessed box.
    parts.append(lib.box((0.230, 0.090, 0.030), at=(0.0, 0.150, 1.010),
                         mat=DARK(), name="BinSlot", bevel=0.006))
    # Base plinth.
    parts.append(lib.lathe([(0.000, 0.000), (0.260, 0.000), (0.260, 0.026),
                            (0.000, 0.026)], "BinFoot", METAL(), steps=26))
    return lib.join(parts, "LitterBin")


def bench():
    """A bench: cast ends, five timber slats for the seat, three for the back.

    The slats are separate, with gaps and a slight crown, because that is what a bench looks
    like from above and from a seated player's eye. A single box seat with a single box back
    is the single most obvious piece of blockout in any street.
    """
    parts = []
    timber = TIMBER()
    metal = METAL()
    # Cast ends: a profile extruded across the width, with a foot and an armrest curve.
    end_profile = [
        (-0.020, 0.000), (0.045, 0.000), (0.055, 0.030), (0.050, 0.400),
        (0.040, 0.440), (0.010, 0.450), (-0.055, 0.450), (-0.075, 0.430),
        (-0.075, 0.390), (-0.060, 0.380), (-0.048, 0.075), (0.000, 0.075),
    ]
    for side in (-1, 1):
        leg = lib.extrude_profile(end_profile, 0.055, "BenchEnd", metal,
                                  at=(side * 0.82, 0.0, 0.0), axis="X")
        parts.append(leg)
        # Armrest: a swept tube rising from the back of the end.
        arm = lib.tube([(side * 0.84, -0.10, 0.44), (side * 0.84, 0.02, 0.60),
                        (side * 0.84, 0.20, 0.62), (side * 0.84, 0.34, 0.56)],
                       0.022, "BenchArm", metal, sides=8)
        parts.append(arm)
        # A stay from the end down to the seat rail.
        parts.append(lib.tube([(side * 0.80, 0.24, 0.06), (side * 0.80, 0.20, 0.42)],
                              0.018, "BenchStay", metal, sides=6))
    # Seat slats: five, slightly crowned, with real gaps.
    for i in range(5):
        y = -0.16 + i * 0.095
        crown = 0.004 if i in (1, 2, 3) else 0.0
        slat = lib.box((1.62, 0.082, 0.030), at=(0.0, y, 0.452 + crown),
                       mat=timber, name="BenchSlat", bevel=0.006)
        parts.append(slat)
    # Back slats: three, raked back.
    for i in range(3):
        z = 0.58 + i * 0.115
        slat = lib.box((1.62, 0.028, 0.096), at=(0.0, -0.245 - i * 0.022, z),
                       rot=(math.radians(-11), 0, 0), mat=timber, name="BenchBackSlat",
                       bevel=0.005)
        parts.append(slat)
    # Seat rail under the slats.
    for side in (-1, 1):
        parts.append(lib.box((0.05, 0.50, 0.06), at=(side * 0.72, 0.0, 0.405),
                             mat=metal, name="BenchRail", bevel=0.008))
    return lib.join(parts, "Bench")


def hydrant():
    """A fire hydrant: barrel body, bolted collar, bonnet, two side nozzles, a top nut."""
    parts = []
    red = HYDRANT()
    steel = STEEL()
    body = lib.lathe([
        (0.000, 0.000), (0.150, 0.000), (0.152, 0.030), (0.128, 0.055),
        (0.120, 0.090), (0.118, 0.300), (0.126, 0.360), (0.126, 0.420),
        (0.112, 0.450), (0.000, 0.455),
    ], "HydrantBody", red, steps=22)
    parts.append(body)
    # Bolted collar at the waist.
    collar = lib.lathe([(0.000, 0.000), (0.140, 0.000), (0.146, 0.020),
                        (0.140, 0.040), (0.000, 0.040)], "HydrantCollar", steel, steps=22)
    collar.location = (0.0, 0.0, 0.330)
    parts.append(collar)
    for i in range(8):
        a = lib.TAU * i / 8
        bolt = lib.cylinder(0.010, 0.018, at=(math.cos(a) * 0.138, math.sin(a) * 0.138, 0.352),
                            verts=6, mat=steel, name="HydrantBolt")
        parts.append(bolt)
    # Bonnet.
    bonnet = lib.lathe([(0.000, 0.000), (0.118, 0.000), (0.116, 0.030),
                        (0.090, 0.070), (0.050, 0.098), (0.000, 0.108)],
                       "HydrantBonnet", red, steps=22)
    bonnet.location = (0.0, 0.0, 0.450)
    parts.append(bonnet)
    # Top nut, with a square shank - the bit a spanner goes on.
    parts.append(lib.cylinder(0.026, 0.034, at=(0.0, 0.0, 0.574), verts=6,
                              mat=steel, name="HydrantNut"))
    # Side nozzles: two, with caps.
    for side in (-1, 1):
        nozzle = lib.cylinder(0.044, 0.150, at=(side * 0.150, 0.0, 0.250),
                              rot=(0, math.radians(90), 0), verts=14, mat=red,
                              name="HydrantNozzle")
        parts.append(nozzle)
        cap = lib.cylinder(0.050, 0.024, at=(side * 0.228, 0.0, 0.250),
                           rot=(0, math.radians(90), 0), verts=6, mat=steel, name="HydrantCap")
        parts.append(cap)
    # Front-facing pumper nozzle.
    parts.append(lib.cylinder(0.058, 0.130, at=(0.0, 0.150, 0.250),
                              rot=(math.radians(90), 0, 0), verts=14, mat=red,
                              name="HydrantPumper"))
    parts.append(lib.cylinder(0.064, 0.024, at=(0.0, 0.216, 0.250),
                              rot=(math.radians(90), 0, 0), verts=6, mat=steel,
                              name="HydrantPumperCap"))
    # A chain hanging from the pumper cap.
    chain = lib.tube([(0.0, 0.220, 0.230), (0.010, 0.232, 0.170),
                      (0.004, 0.228, 0.120), (-0.006, 0.220, 0.096)],
                     0.005, "HydrantChain", steel, sides=5)
    parts.append(chain)
    return lib.join(parts, "Hydrant")


def planter():
    """A concrete planter: a tapered trough with a rim, soil, and a shrub with real branches."""
    parts = []
    stone = lib.material("PlanterStone", lib.srgb("#8b8578"), 0.85)
    body = lib.lathe([(0.000, 0.000), (0.400, 0.000), (0.410, 0.030),
                      (0.440, 0.480), (0.470, 0.520), (0.470, 0.560),
                      (0.430, 0.566), (0.000, 0.566)], "PlanterBody", stone, steps=4)
    # A four-sided trough, so the lathe above is rotated 45 degrees.
    body.rotation_euler = (0, 0, math.radians(45))
    parts.append(body)
    soil = lib.cylinder(0.395, 0.020, at=(0.0, 0.0, 0.552), verts=4, mat=SOIL(),
                        name="PlanterSoil")
    soil.rotation_euler = (0, 0, math.radians(45))
    parts.append(soil)
    # Shrub: a central stem with branches, and clumped foliage as soft lobes rather than a
    # cube of green.
    stem = lib.tube([(0.0, 0.0, 0.560), (0.02, 0.03, 0.760), (0.0, 0.0, 0.980)],
                    0.028, "ShrubStem", TIMBER(), sides=6)
    parts.append(stem)
    rng = [(0.20, 0.10, 0.86, 0.16), (-0.18, 0.06, 0.80, 0.14), (0.04, -0.20, 0.92, 0.15),
           (-0.10, -0.14, 0.74, 0.12), (0.24, -0.04, 1.02, 0.13), (-0.06, 0.18, 1.06, 0.14),
           (0.0, 0.0, 1.14, 0.15)]
    for dx, dy, z, r in rng:
        branch = lib.tube([(0.0, 0.0, z - 0.10), (dx * 0.5, dy * 0.5, z - 0.04), (dx, dy, z)],
                          0.012, "ShrubBranch", TIMBER(), sides=5)
        parts.append(branch)
        lobe = lib.sphere((r, r, r * 0.82), at=(dx, dy, z), mat=LEAF(), name="ShrubLeaf",
                          subdiv=2)
        parts.append(lobe)
    return lib.join(parts, "Planter")


def sign():
    """A street sign: a post with a cast base, a bracket, and a plate with a raised border."""
    parts = []
    metal = METAL()
    plate_mat = PAINT()
    # Post: tapered, with a foot.
    post = lib.lathe([(0.000, 0.000), (0.062, 0.000), (0.062, 0.040),
                      (0.046, 0.060), (0.040, 0.120), (0.036, 2.300),
                      (0.040, 2.330), (0.000, 2.335)], "SignPost", metal, steps=16)
    parts.append(post)
    # Base flange.
    parts.append(lib.lathe([(0.000, 0.000), (0.090, 0.000), (0.090, 0.014),
                            (0.062, 0.026), (0.000, 0.026)], "SignFoot", metal, steps=16))
    # Bracket and plate.
    parts.append(lib.box((0.055, 0.075, 0.045), at=(0.0, 0.055, 2.230),
                         mat=metal, name="SignBracket", bevel=0.006))
    plate = lib.box((0.560, 0.026, 0.400), at=(0.0, 0.090, 2.030), mat=plate_mat,
                    name="SignPlate", bevel=0.008)
    parts.append(plate)
    # Raised border, so the plate is not a flat slab.
    for dx, dz, sx, sz in ((0.0, 0.190, 0.560, 0.030), (0.0, -0.190, 0.560, 0.030),
                           (0.265, 0.0, 0.030, 0.400), (-0.265, 0.0, 0.030, 0.400)):
        parts.append(lib.box((sx, 0.012, sz), at=(dx, 0.104, 2.030 + dz),
                             mat=STEEL(), name="SignBorder", bevel=0.003))
    # Two bands of text, as raised bars: an untextured sign reads as a blank board.
    for z in (2.062, 2.012, 1.990):
        width = 0.300 if z > 2.0 else 0.180
        parts.append(lib.box((width, 0.010, 0.026), at=(0.0, 0.106, z),
                             mat=lib.material("SignInk", lib.srgb("#1b2126"), 0.5),
                             name="SignText", bevel=0.002))
    return lib.join(parts, "Sign")


BUILDERS = {
    "bollard": (bollard, 0.5, 0.95),
    "bin": (bin_, 0.4, 0.90),
    "bench": (bench, 0.9, 0.75),
    "hydrant": (hydrant, 0.35, 0.58),
    "planter": (planter, 0.6, 0.95),
    "sign": (sign, 1.2, 2.34),
}


def main() -> int:
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[-1] if sys.argv and sys.argv[-1] in BUILDERS else None
    for name, (fn, radius, height) in BUILDERS.items():
        if only is not None and name != only:
            continue
        for view, (az, el) in {"three-quarter": (40.0, 16.0), "front": (0.0, 8.0)}.items():
            lib.reset()
            obj = fn()
            lib.studio(target=(0.0, 0.0, height * 0.45), subject_size=radius, azimuth=az,
                       elevation=el, fov=38.0, res=(700, 640), samples=32)
            lib.ground(400.0, (0.085, 0.09, 0.10))
            lib.shoot(os.path.join(OUT, f"{name}-{view}.png"))
        lib.reset()
        obj = fn()
        lib.export_glb(os.path.join(OUT, f"{name}.glb"), [obj])
        tri_count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        print(f"built {name}: {tri_count} tris", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
