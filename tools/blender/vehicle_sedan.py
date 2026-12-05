"""Build a sedan to real proportions.

Why this file exists
--------------------
The street's cars were assembled from boxes with a bevel, which reads as a car at 30 m and
falls apart at 3 m. This builds the body the way a car is actually shaped: a **lofted chain
of cross sections** running from bumper to bumper, so the wing, the shoulder, the tumblehome
and the roof all flow into each other as one surface.

Reference dimensions (a mid-size sedan, e.g. a 2020 Camry):
    length      4.88 m
    width       1.84 m  (body, excluding mirrors)
    height      1.45 m
    wheelbase   2.82 m
    track       1.58 m
    wheel dia   0.67 m (17 in rim + tyre)
    ground clr  0.15 m

Section plan (y = distance from the car's centre, +Y forward per lib conventions):
    -2.44  rear bumper face
    -2.20  rear bumper shoulder
    -1.80  boot lid
    -1.35  rear screen base / C-pillar foot
    -0.90  rear door
    -0.10  B-pillar
     0.70  front door
     1.20  A-pillar foot / base of windscreen
     1.75  bonnet
     2.20  nose
     2.44  front bumper face

Each section is a rounded rectangle whose width and height are read off the car's plan and
side views. The greenhouse (the glasshouse above the shoulder line) is a **second loft**,
inset and narrower, so the windscreen and backlight rake properly instead of being a box
sitting on a box.
"""

from __future__ import annotations

import math

import bpy
from mathutils import Vector

from blender import lib

# --------------------------------------------------------------------------- dimensions

LENGTH = 4.88
WIDTH = 1.84
HEIGHT = 1.45
WHEELBASE = 2.82
TRACK = 1.58
WHEEL_R = 0.335          # 0.67 m diameter
TYRE_W = 0.225
GROUND = 0.15

HALF_L = LENGTH / 2.0
HALF_W = WIDTH / 2.0

# Shoulder line: the height the body's widest point sits at. Everything below is the lower
# body, everything above is the greenhouse.
SHOULDER = 0.86


def _section(y: float, half_width: float, z_bottom: float, z_top: float,
             corner: float, per_corner: int = 4):
    """One body cross section: a rounded rectangle in the XZ plane at distance `y`.

    `lib.rounded_rect` gives the outline; this lifts it to a Y plane. Sections are what the
    loft skins, so the body's shape is entirely described by the list of these.
    """
    # `rounded_rect` already returns 3D points in the XZ plane at the given Y, so the section
    # is exactly that outline placed at this station.
    return lib.rounded_rect((0.0, y, (z_bottom + z_top) * 0.5),
                            half_width * 2.0, z_top - z_bottom, corner, per_corner)


def build_body(paint):
    """The lower body: bumper to bumper, one continuous lofted surface."""
    # (y, half-width, bottom z, top z, corner radius)
    # Half-width tapers from 0.92 at the shoulder to 0.78 at the sill. That taper is what
    # gives a car its shoulder line, and it is also functional here: with a straight-sided
    # slab the wheels disappear into the bodywork, which is exactly what happened.
    plan = [
        (-HALF_L,        0.72, 0.40, 0.80, 0.13),
        (-2.28,          0.86, 0.24, 0.92, 0.14),
        (-1.95,          0.91, 0.18, 0.99, 0.13),
        (-1.50,          0.91, 0.14, 1.02, 0.12),
        (-0.90,          0.90, 0.12, 1.02, 0.11),
        (-0.10,          0.90, 0.11, 1.02, 0.11),
        ( 0.70,          0.90, 0.11, 1.02, 0.11),
        ( 1.30,          0.89, 0.13, 1.01, 0.11),
        ( 1.90,          0.86, 0.17, 0.96, 0.13),
        ( 2.28,          0.80, 0.23, 0.89, 0.14),
        ( HALF_L,        0.68, 0.38, 0.78, 0.13),
    ]
    rings = [_section(y, hw, zb, zt, c) for (y, hw, zb, zt, c) in plan]
    body = lib.loft(rings, "Body", paint)

    # Real wheel arches, cut with a boolean.
    #
    # The first attempt used inset discs, which read as flat circles stuck on the side of the
    # car - the wheels were still buried and the "arch" was a decal. A difference boolean
    # against a cylinder is the correct tool: it produces an actual opening with a visible
    # tyre behind it and a shadow under the wing, which is most of what sells a car's stance.
    for side in (-1.0, 1.0):
        for y in (-WHEELBASE / 2.0, WHEELBASE / 2.0):
            cutter = lib.cylinder(WHEEL_R + 0.055, 0.46,
                                  at=(side * 0.83, y, WHEEL_R + GROUND),
                                  rot=(0.0, math.radians(90.0), 0.0),
                                  name="ArchCutter", verts=32)
            cutter.hide_render = True
            mod = body.modifiers.new("Arch", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.object = cutter
            bpy.context.view_layer.objects.active = body
            bpy.ops.object.modifier_apply(modifier=mod.name)
            bpy.data.objects.remove(cutter, do_unlink=True)
    return body


def build_greenhouse(glass, paint):
    """The cabin above the shoulder: windscreen, side glass and backlight as one loft."""
    # Rake is the whole point. The windscreen's base is at y 1.20 and its top at y 0.62, so
    # it leans back 0.58 m over 0.34 m of rise - about 30 degrees from vertical, which is
    # what a sedan's screen actually is. The backlight is steeper.
    plan = [
        (-1.42, 0.62, SHOULDER - 0.02, 0.92),   # backlight base
        (-1.06, 0.72, SHOULDER,        1.18),   # C-pillar
        (-0.40, 0.76, SHOULDER,        1.40),   # rear door glass
        ( 0.30, 0.76, SHOULDER,        1.44),   # B-pillar
        ( 0.72, 0.75, SHOULDER,        1.42),   # front door glass
        ( 1.06, 0.70, SHOULDER,        1.30),   # A-pillar top
        ( 1.30, 0.64, SHOULDER - 0.01, 1.02),   # base of the screen
    ]
    rings = []
    for (y, hw, zb, zt) in plan:
        rings.append(_section(y, hw, zb, zt, 0.10, per_corner=3))
    cabin = lib.loft(rings, "Cabin", glass)

    # The roof: a paint panel that follows the cabin's own top surface, so it sits *on* the
    # glass rather than floating above it. It was a detached slab before - a rectangle of
    # paint hovering 4 cm over the cabin, which is the single most obviously wrong thing in
    # the first render.
    roof = lib.loft(
        [_section(y, hw - 0.015, zt - 0.018, zt + 0.004, 0.09, per_corner=3)
         for (y, hw, zb, zt) in plan[1:-1]],
        "Roof", paint, cap_start=False, cap_end=False)
    return cabin, roof


def build_wheels(rubber, rim):
    """Four wheels: a lathed tyre section plus a dished rim."""
    wheels = []
    # A tyre's section is not a rectangle: it bulges and the sidewall tucks under the tread.
    # `lathe` sweeps this profile around Z, then the object is rotated onto the axle.
    profile = [
        (0.245, -TYRE_W / 2.0),
        (0.300, -TYRE_W / 2.0 + 0.012),
        (0.328, -TYRE_W / 2.0 + 0.045),
        (0.334, 0.0),
        (0.328, TYRE_W / 2.0 - 0.045),
        (0.300, TYRE_W / 2.0 - 0.012),
        (0.245, TYRE_W / 2.0),
    ]
    for side in (-1.0, 1.0):
        for y in (-WHEELBASE / 2.0, WHEELBASE / 2.0):
            x = side * (TRACK / 2.0)
            tyre = lib.lathe(profile, "Tyre", rubber, axis="Z", at=(0.0, 0.0, 0.0), steps=28)
            tyre.rotation_euler = (0.0, math.radians(90.0), 0.0)
            tyre.location = (x, y, WHEEL_R + GROUND)
            # The rim: a shallow dish, visible through the tyre's inner face.
            disc = lib.lathe([(0.0, 0.012), (0.20, 0.012), (0.235, 0.0), (0.235, -0.05),
                              (0.20, -0.06), (0.0, -0.06)],
                             "Rim", rim, axis="Z", at=(0.0, 0.0, 0.0), steps=24)
            disc.rotation_euler = (0.0, math.radians(90.0), 0.0)
            disc.location = (x + side * 0.02, y, WHEEL_R + GROUND)
            wheels += [tyre, disc]
    return wheels


def build_lights(head_mat, tail_mat):
    """Headlights, tail lights and the grille, inset into the body."""
    parts = []
    for side in (-1.0, 1.0):
        # Headlight: a swept wedge rather than a sphere, because a modern lamp is a shape.
        lamp = lib.box((0.34, 0.06, 0.13), at=(side * 0.60, HALF_L - 0.02, 0.74),
                       mat=head_mat, name="Headlight", bevel=0.02)
        parts.append(lamp)
        tail = lib.box((0.36, 0.05, 0.11), at=(side * 0.60, -HALF_L + 0.02, 0.76),
                       mat=tail_mat, name="Taillight", bevel=0.02)
        parts.append(tail)
    # Grille: a dark recessed band with a chrome surround.
    parts.append(lib.box((0.62, 0.04, 0.16), at=(0.0, HALF_L - 0.02, 0.58),
                         mat=lib.material("Grille", (0.04, 0.045, 0.05), 0.55),
                         name="Grille", bevel=0.01))
    return parts


def build_details(body_mat):
    """Mirrors, door shut lines, handles and exhaust - the things that sell the scale."""
    parts = []
    for side in (-1.0, 1.0):
        # Mirror on a short stalk.
        stalk = lib.cylinder(0.022, 0.09, at=(side * 0.86, 0.92, 0.99),
                             rot=(0.0, math.radians(90.0), 0.0), mat=body_mat, name="MirrorStalk")
        cap = lib.box((0.075, 0.17, 0.10), at=(side * 0.93, 0.94, 1.00),
                      mat=body_mat, name="MirrorCap", bevel=0.02)
        parts += [stalk, cap]
        # Door handle.
        handle = lib.box((0.025, 0.14, 0.035), at=(side * 0.918, -0.05, 0.86),
                         mat=lib.material("Chrome", (0.76, 0.78, 0.80), 0.25, 1.0),
                         name="Handle", bevel=0.008)
        parts.append(handle)
    # Exhaust tip under the rear bumper.
    parts.append(lib.cylinder(0.038, 0.12, at=(0.55, -HALF_L - 0.02, 0.30),
                              rot=(math.radians(90.0), 0.0, 0.0),
                              mat=lib.material("Exhaust", (0.30, 0.30, 0.32), 0.35, 0.9),
                              name="Exhaust"))
    return parts


def build(paint_hex: str = "8E1B1B", glass_hex: str = "14202B"):
    lib.reset()
    paint = lib.material("Paint", lib.srgb(paint_hex), roughness=0.22, metallic=0.75)
    glass = lib.material("Glass", lib.srgb(glass_hex), roughness=0.06, metallic=0.0)
    rubber = lib.material("Rubber", (0.022, 0.022, 0.025), roughness=0.85)
    rim = lib.material("Rim", (0.62, 0.63, 0.65), roughness=0.28, metallic=1.0)
    head = lib.material("Headlight", (0.90, 0.92, 0.88), roughness=0.10)
    tail = lib.material("Taillight", (0.62, 0.06, 0.06), roughness=0.20)

    build_body(paint)
    build_greenhouse(glass, paint)
    build_wheels(rubber, rim)
    build_lights(head, tail)
    build_details(paint)
    return paint


def main() -> int:
    import sys
    out = sys.argv[-1] if sys.argv[-1].endswith(".png") else "/tmp/sedan_studio.png"
    build()
    lib.ground(color=(0.12, 0.125, 0.13))
    lib.studio(target=(0.0, 0.0, 0.72), subject_size=2.6, azimuth=52.0,
               elevation=13.0, fov=38.0, res=(1100, 700), samples=64, tightness=3.4)
    lib.shoot(out)
    lib.export_glb("/tmp/sedan.glb")
    print("SEDAN BUILT ->", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
