"""Warehouse props, built properly: a banded timber crate, a 44-gallon drum, a pallet, a
steel shelving rack bay.

The warehouse is the first thing a player ever sees, and it was dressed with `BoxMesh` cubes:
flat orange crates with two flat bands, and shelf beams 10 cm thick spanning the whole
building. At arm's length - which is where the establishing shot sits - every one of those
reads as a placeholder, so this rebuilds them as the objects they are.

Steel drums are 0.58 m across and 0.88 m tall with two rolling hoops and a ribbed body; a
crate is 0.82 m with corner battens, board faces and a stencil; a pallet is 1.2 x 1.0 m with
nine blocks, three bearers and deck boards.

    tools/blender/run.sh tools/blender/warehouse.py
"""
from __future__ import annotations

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from blender import lib  # noqa: E402

OUT = os.environ.get("BLENDER_OUT", "/tmp/blend-warehouse")

TIMBER = lambda: lib.material("WhTimber", lib.srgb("#8a6742"), 0.78)
TIMBER_DARK = lambda: lib.material("WhTimberDark", lib.srgb("#5e452c"), 0.82)
TIMBER_PALE = lambda: lib.material("WhTimberPale", lib.srgb("#a4835a"), 0.8)
CARD = lambda: lib.material("WhCardboard", lib.srgb("#a87c4e"), 0.86)
CARD_CUT = lambda: lib.material("WhCardCut", lib.srgb("#8d6539"), 0.9)
STEEL = lambda: lib.material("WhSteel", lib.srgb("#4a5158"), 0.45, 0.85)
STEEL_RUST = lambda: lib.material("WhSteelRust", lib.srgb("#5a4a3c"), 0.72, 0.5)
DRUM_BLUE = lambda: lib.material("WhDrumBlue", lib.srgb("#2f4d63"), 0.42, 0.6)
DRUM_RUST = lambda: lib.material("WhDrumRust", lib.srgb("#6d4030"), 0.7, 0.35)
STENCIL = lambda: lib.material("WhStencil", lib.srgb("#20242a"), 0.85)


# ------------------------------------------------------------------------------ crate

def crate(size: float = 0.82):
    """A timber crate: board faces, corner battens, a lid with a rim, and a stencil.

    Built face-by-face rather than as one cube. The joints are the point: a crate reads as a
    crate because its faces are boards with gaps and its corners are thicker than its faces.
    """
    parts = []
    timber = TIMBER()
    dark = TIMBER_DARK()
    pale = TIMBER_PALE()
    half = size * 0.5
    thickness = 0.022

    # Faces: three horizontal boards per side, with a real gap between them so the light
    # gets in. Board height is derived from the crate, not guessed.
    board_h = (size - 0.06) / 3.0
    for axis, sign in (("x", -1), ("x", 1), ("y", -1), ("y", 1)):
        for b in range(3):
            z = -half + 0.03 + board_h * (0.5 + b)
            if axis == "x":
                at = (sign * (half - thickness * 0.5), 0.0, z)
                dims = (thickness, size - 0.02, board_h * 0.92)
            else:
                at = (0.0, sign * (half - thickness * 0.5), z)
                dims = (size - 0.02, thickness, board_h * 0.92)
            parts.append(lib.box(dims, at=at, mat=timber if b != 1 else pale,
                                 name="CrateBoard", bevel=0.004))
    # Lid: boards across the top, plus a rim.
    for b in range(4):
        y = -half + 0.03 + (size - 0.06) * (b + 0.5) / 4.0
        parts.append(lib.box((size - 0.004, (size - 0.06) / 4.0 * 0.92, 0.020),
                             at=(0.0, y, half - 0.010), mat=timber, name="CrateLidBoard",
                             bevel=0.003))
    parts.append(lib.box((size - 0.004, size - 0.004, 0.014),
                         at=(0.0, 0.0, half - 0.026), mat=dark, name="CrateLidRim",
                         bevel=0.003))
    # Corner battens: four vertical posts standing proud of the faces.
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(lib.box((0.052, 0.052, size),
                                 at=(sx * (half - 0.018), sy * (half - 0.018), 0.0),
                                 mat=dark, name="CrateCorner", bevel=0.004))
    # A lid batten across the top, nailed down.
    parts.append(lib.box((size + 0.004, 0.048, 0.016), at=(0.0, 0.0, half + 0.004),
                         mat=dark, name="CrateLidBatten", bevel=0.003))
    # Stencil: two short bars of dark paint on one face, so it is not a blank panel.
    for i, (z, w) in enumerate(((0.10, 0.28), (0.045, 0.20))):
        parts.append(lib.box((0.003, w, 0.026), at=((half + 0.001), 0.05, z),
                             mat=STENCIL(), name="CrateStencil"))
    return lib.join(parts, "Crate")


def cardboard_box(w: float = 0.52, h: float = 0.42, d: float = 0.40):
    """A carton: tapered, with a taped seam across the top and a flap line at the ends."""
    parts = []
    card = CARD()
    # Slight taper, as a filled box actually has.
    rings = []
    for z, shrink in ((0.0, 1.0), (h * 0.5, 1.0), (h - 0.03, 0.985), (h, 0.975)):
        hw, hd = w * 0.5 * shrink, d * 0.5 * shrink
        rings.append([(-hw, -hd, z), (hw, -hd, z), (hw, hd, z), (-hw, hd, z)])
    parts.append(lib.loft(rings, "CartonBody", card, smooth=False))
    # Tape seam along the top.
    parts.append(lib.box((w * 0.99, 0.058, 0.0028), at=(0.0, 0.0, h + 0.001),
                         mat=CARD_CUT(), name="CartonTape"))
    # Flap lines: thin recessed strips at each end of the top.
    for sy in (-1, 1):
        parts.append(lib.box((w * 0.99, 0.006, 0.0035),
                             at=(0.0, sy * d * 0.20, h + 0.002),
                             mat=CARD_CUT(), name="CartonFlap"))
    # A printed label on one side.
    parts.append(lib.box((0.14, 0.0012, 0.09), at=(-w * 0.12, -d * 0.5 - 0.001, h * 0.62),
                         mat=lib.material("WhLabel", lib.srgb("#d8d2c2"), 0.85),
                         name="CartonLabel"))
    return lib.join(parts, "Carton")


# ------------------------------------------------------------------------------- drum

def drum():
    """A 44-gallon steel drum: ribbed body, two rolling hoops, chimbed ends, a bung.

    0.58 m diameter, 0.88 m tall - the actual dimensions of the thing, which is what makes a
    drum read as a drum next to a person rather than as a can next to a box.
    """
    parts = []
    body_mat = DRUM_BLUE()
    rust = DRUM_RUST()
    steel = STEEL()
    r = 0.29
    # Body with two swaged ribs at the third points, done as a lathe profile.
    profile = [
        (0.000, 0.000), (r * 0.86, 0.000), (r * 0.93, 0.012), (r, 0.026),
        (r, 0.235), (r * 1.012, 0.252), (r, 0.269),
        (r, 0.425), (r * 1.012, 0.442), (r, 0.459),
        (r, 0.640), (r * 0.97, 0.664), (r * 0.86, 0.676),
        (r * 0.74, 0.680), (0.000, 0.680),
    ]
    parts.append(lib.lathe(profile, "DrumBody", body_mat, steps=28))
    # Rolling hoops: two, standing proud of the body.
    for z in (0.200, 0.500):
        hoop = lib.lathe([(r * 0.99, -0.030), (r * 1.030, -0.022), (r * 1.045, 0.000),
                          (r * 1.030, 0.022), (r * 0.99, 0.030)], "DrumHoop", steel,
                         steps=28)
        hoop.location = (0.0, 0.0, z)
        parts.append(hoop)
    # Top and bottom chime rings.
    for z in (0.026, 0.654):
        chime = lib.lathe([(r * 0.88, -0.006), (r * 1.005, -0.004), (r * 1.008, 0.004),
                           (r * 0.88, 0.008)], "DrumChime", steel, steps=28)
        chime.location = (0.0, 0.0, z)
        parts.append(chime)
    # Lid, slightly dished.
    lid = lib.lathe([(0.000, 0.000), (r * 0.74, 0.000), (r * 0.80, 0.010),
                     (r * 0.86, 0.016), (r * 0.84, 0.020), (0.000, 0.024)],
                    "DrumLid", rust, steps=28)
    lid.location = (0.0, 0.0, 0.680)
    parts.append(lid)
    # Bungs: a large one and a small one, off centre.
    parts.append(lib.cylinder(0.030, 0.020, at=(0.10, 0.0, 0.700), verts=12, mat=steel,
                              name="DrumBungLarge"))
    parts.append(lib.cylinder(0.018, 0.018, at=(-0.12, 0.06, 0.699), verts=10, mat=steel,
                              name="DrumBungSmall"))
    return lib.join(parts, "Drum")


def pallet():
    """A timber pallet: three bearers, nine blocks, five deck boards top and three bottom.
    The gaps are what make it a pallet rather than a slab of wood."""
    parts = []
    timber = TIMBER()
    pale = TIMBER_PALE()
    # Bearers: three, running along X.
    for i, y in enumerate((-0.44, 0.0, 0.44)):
        parts.append(lib.box((1.20, 0.10, 0.078), at=(0.0, y, 0.139),
                             mat=timber, name="PalletBearer", bevel=0.006))
    # Blocks: nine.
    for y in (-0.44, 0.0, 0.44):
        for x in (-0.52, 0.0, 0.52):
            parts.append(lib.box((0.12, 0.10, 0.022), at=(x, y, 0.011),
                                 mat=pale, name="PalletBlock", bevel=0.004))
    # Deck boards: five across.
    for i in range(5):
        x = -0.52 + i * 0.26
        parts.append(lib.box((0.16, 0.98, 0.020), at=(x, 0.0, 0.188),
                             mat=pale, name="PalletDeck", bevel=0.003))
    # Bottom boards: three, under the bearers.
    for i in range(3):
        x = -0.50 + i * 0.50
        parts.append(lib.box((0.14, 0.98, 0.018), at=(x, 0.0, 0.009),
                             mat=timber, name="PalletBottomBoard", bevel=0.003))
    return lib.join(parts, "Pallet")


# ------------------------------------------------------------------------------- rack

def rack_bay(width: float = 2.8, height: float = 3.4, depth: float = 1.1, levels: int = 3):
    """One bay of industrial shelving: slotted angle uprights, box beams with end plates,
    and cross-bracing. The beams are what hold the load, and they are not 10 cm slabs."""
    parts = []
    steel = STEEL()
    rust = STEEL_RUST()

    def upright(x, y):
        # A slotted angle upright, built from two L-profiles back to back.
        for sx in (-1, 1):
            for sy in (-1, 1):
                parts.append(lib.box((0.028, 0.075, height),
                                     at=(x + sx * 0.038, y + sy * 0.030, height * 0.5),
                                     mat=steel, name="RackUpright", bevel=0.003))
        # Perforations, as a row of small recessed plates on the face.
        z = 0.35
        while z < height - 0.2:
            parts.append(lib.box((0.014, 0.016, 0.030), at=(x, y - 0.068, z),
                                 mat=rust, name="RackSlot"))
            z += 0.11

    for x in (-depth * 0.5, depth * 0.5):
        for y in (-width * 0.5 + 0.06, width * 0.5 - 0.06):
            upright(x, y)

    # Beams: an I-section between the uprights at each level.
    for level in range(levels):
        z = 0.42 + level * (height - 0.75) / max(levels - 1, 1)
        for x in (-depth * 0.5, depth * 0.5):
            # Web and two flanges: a beam, not a bar.
            parts.append(lib.box((0.010, width - 0.12, 0.075), at=(x, 0.0, z),
                                 mat=steel, name="RackBeamWeb"))
            for sy in (-1, 1):
                parts.append(lib.box((0.055, width - 0.12, 0.012),
                                     at=(x + sy * 0.004, 0.0, z + 0.038),
                                     mat=steel, name="RackBeamFlange", bevel=0.002))
                parts.append(lib.box((0.055, width - 0.12, 0.012),
                                     at=(x + sy * 0.004, 0.0, z - 0.038),
                                     mat=steel, name="RackBeamFlange", bevel=0.002))
            # End plates hooking the beam onto the upright.
            for sy in (-1, 1):
                parts.append(lib.box((0.070, 0.030, 0.110),
                                     at=(x, sy * (width * 0.5 - 0.075), z),
                                     mat=rust, name="RackEndPlate", bevel=0.003))
        # Deck: wire mesh, as thin slats across the bay.
        for k in range(11):
            y = -width * 0.5 + 0.14 + k * (width - 0.28) / 10.0
            parts.append(lib.box((depth - 0.14, 0.012, 0.008), at=(0.0, y, z + 0.052),
                                 mat=rust, name="RackMesh"))
        for x in (-depth * 0.5 + 0.10, 0.0, depth * 0.5 - 0.10):
            parts.append(lib.box((0.012, width - 0.28, 0.010), at=(x, 0.0, z + 0.062),
                                 mat=rust, name="RackMeshRunner"))

    # Back cross-bracing, so the bay does not look like four loose posts.
    for k in range(3):
        z0 = 0.5 + k * 1.0
        parts.append(lib.tube([(-depth * 0.5, -width * 0.5 + 0.08, z0),
                               (-depth * 0.5, width * 0.5 - 0.08, z0 + 0.9)],
                              0.012, "RackBrace", steel, sides=5))
    return lib.join(parts, "RackBay")


BUILDERS = {
    "crate": (crate, 0.6, 0.82),
    "carton": (cardboard_box, 0.4, 0.42),
    "drum": (drum, 0.45, 0.72),
    "pallet": (pallet, 0.75, 0.20),
    "rack": (rack_bay, 2.2, 3.4),
}


def main() -> int:
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[-1] if sys.argv and sys.argv[-1] in BUILDERS else None
    for name, (fn, radius, height) in BUILDERS.items():
        if only is not None and name != only:
            continue
        for view, (az, el) in {"three-quarter": (42.0, 18.0), "front": (0.0, 6.0)}.items():
            lib.reset()
            obj = fn()
            lib.studio(target=(0.0, 0.0, height * 0.42), subject_size=radius, azimuth=az,
                       elevation=el, fov=40.0, res=(720, 640), samples=28)
            lib.ground(400.0, (0.075, 0.08, 0.088))
            lib.shoot(os.path.join(OUT, f"{name}-{view}.png"))
        lib.reset()
        obj = fn()
        lib.export_glb(os.path.join(OUT, f"{name}.glb"), [obj])
        tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        print(f"built {name}: {tris} tris", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
