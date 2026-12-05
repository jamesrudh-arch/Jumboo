"""Motorcycle and three-wheeler.

Why these are a separate builder
--------------------------------
A car is a shell: sections lofted into a closed body. A motorcycle is the opposite — it is
mostly **negative space**. The silhouette is a pair of wheels, a frame you can see through, a
tank, a seat and a rider's triangle. Lofting it like a car would produce a blob.

So this builds it the way a bike is designed: placed parts joined by visible structure.

The three-wheeler is different again — a small enclosed cabin on one front wheel and two rear.
It is the vehicle that does most of the passenger work in a West African city, which is why it
is in this game rather than a taxi: a street in Port Harcourt without kekes is not that street.

Dimensions, measured:

| | Motorcycle | Three-wheeler |
|---|---|---|
| Length | 2.10 m | 2.72 m |
| Width (body) | 0.42 m | 1.30 m |
| Width (bars) | 0.78 m | 1.30 m |
| Height | 1.12 m | 1.72 m |
| Wheelbase | 1.42 m | 1.98 m |
| Wheel diameter | 0.64 m | front 0.50, rear 0.56 |
| Seat height | 0.79 m | 0.62 m |

Both built with `blender.lib` primitives: `tube` for the frame and exhaust, `lathe` for wheels
and the tank, `extrude_profile` for mudguards, `loft` for the cabin.
"""

from __future__ import annotations

import math

import bpy

from blender import lib

# --------------------------------------------------------------------------- motorcycle

MOTO = {
    "length": 2.10, "width": 0.42, "bars": 0.78, "height": 1.12,
    "wheelbase": 1.42, "wheel_r": 0.32, "tyre_w": 0.115, "seat_h": 0.79,
}


def _wheel(radius: float, width: float, rubber, rim, steps: int = 26):
    """One spoked wheel: a lathed tyre, a lathed rim, and a hub. Bikes have visible spokes,
    which is most of why a bike wheel does not read as a car wheel."""
    profile = [
        (radius - 0.055, -width / 2.0), (radius - 0.020, -width / 2.0 + 0.008),
        (radius - 0.004, -width / 2.0 + 0.026), (radius, 0.0),
        (radius - 0.004, width / 2.0 - 0.026), (radius - 0.020, width / 2.0 - 0.008),
        (radius - 0.055, width / 2.0),
    ]
    tyre = lib.lathe(profile, "Tyre", rubber, axis="Z", steps=steps)
    tyre.rotation_euler = (0.0, math.radians(90.0), 0.0)

    # Rim: a shallow V, then a hub and eight spokes. At this scale the spokes read as a
    # pattern rather than as individual rods, which is the same trick a game LOD uses.
    # A laced wheel: the rim is only a ring near the tyre, the middle is open, and the hub
    # is joined to it by spokes. A solid disc in the middle is what makes an otherwise
    # correct bike read as a scooter.
    rim_mesh = lib.lathe([(radius * 0.60, 0.020), (radius * 0.72, 0.017),
                          (radius * 0.755, 0.010), (radius * 0.755, -0.020),
                          (radius * 0.72, -0.024), (radius * 0.60, -0.024)],
                         "Rim", rim, axis="Z", steps=steps)
    rim_mesh.rotation_euler = (0.0, math.radians(90.0), 0.0)
    hub = lib.lathe([(0.0, 0.050), (radius * 0.10, 0.048), (radius * 0.13, 0.028),
                     (radius * 0.13, -0.028), (radius * 0.10, -0.048), (0.0, -0.050)],
                    "Hub", rim, axis="Z", steps=14)
    hub.rotation_euler = (0.0, math.radians(90.0), 0.0)
    # 18 spokes, alternating flange side so the wheel reads as laced rather than as a fan.
    # The wheel's plane is YZ (its axis is X, after the 90-degree Y rotation), so spokes
    # are laid out in (y, z) with only a small x offset for the flange.
    spokes = []
    for i in range(18):
        a = math.tau * i / 18.0
        flange = 0.026 if i % 2 == 0 else -0.026
        inner = (flange, radius * 0.115 * math.cos(a + 0.22),
                 radius * 0.115 * math.sin(a + 0.22))
        outer = (0.0, radius * 0.70 * math.cos(a), radius * 0.70 * math.sin(a))
        spokes.append(lib.tube([inner, outer], 0.0042, "Spoke", rim, sides=5))
    # Spokes must travel with the wheel: they are built around the wheel's own origin, so
    # every part is returned and the caller places the whole assembly at the axle.
    return tyre, [rim_mesh, hub] + spokes


def build_motorcycle(paint_hex: str = "1D2A44", seat_hex: str = "141414"):
    lib.reset()
    paint = lib.material("Paint", lib.srgb(paint_hex), roughness=0.24, metallic=0.7)
    rubber = lib.material("Rubber", (0.020, 0.020, 0.022), roughness=0.88)
    rim = lib.material("Rim", (0.66, 0.67, 0.69), roughness=0.24, metallic=1.0)
    seat = lib.material("Seat", lib.srgb(seat_hex), roughness=0.72)
    steel = lib.material("Steel", (0.40, 0.41, 0.43), roughness=0.38, metallic=0.9)
    chrome = lib.material("Chrome", (0.80, 0.81, 0.83), roughness=0.14, metallic=1.0)
    glass = lib.material("Glass", (0.78, 0.80, 0.72), roughness=0.05)

    d = MOTO
    r = d["wheel_r"]
    half = d["wheelbase"] / 2.0
    rear_y, front_y = -half, half
    ground = 0.0

    # wheels
    for y, radius in ((rear_y, r), (front_y, r)):
        tyre, parts = _wheel(radius, d["tyre_w"], rubber, rim)
        tyre.location = (0.0, y, radius + ground)
        for part in parts:
            part.location = (0.0, y, radius + ground)

    # Engine: the mass a bike is built around. Crankcase low and wide, a finned barrel and
    # head raked forward above it, and a sump under the cases.
    lib.box((0.24, 0.36, 0.20), at=(0.0, -0.04, 0.36), mat=steel, name="Crankcase", bevel=0.04)
    lib.box((0.20, 0.24, 0.09), at=(0.0, -0.02, 0.245), mat=steel, name="Sump", bevel=0.03)
    lib.box((0.22, 0.16, 0.07), at=(0.0, 0.20, 0.46), mat=steel, name="Barrel", bevel=0.025)
    lib.box((0.235, 0.145, 0.055), at=(0.0, 0.235, 0.525), mat=steel, name="Head", bevel=0.02)
    # Fins: what makes an air-cooled engine read as one. Alternating widths, across the
    # barrel and the head, so it is a stack of edges rather than a smooth casting.
    for i in range(6):
        y = 0.135 + i * 0.030
        lib.box((0.245, 0.008, 0.082), at=(0.0, y, 0.462), mat=steel,
                name="Fin", bevel=0.002)
    for i in range(3):
        lib.box((0.255, 0.007, 0.070), at=(0.0, 0.190 + i * 0.030, 0.528),
                mat=steel, name="HeadFin", bevel=0.002)
    # Carburettor behind the barrel.
    lib.cylinder(0.032, 0.075, at=(0.0, 0.045, 0.50),
                 rot=(math.radians(90.0), 0.0, 0.0), mat=chrome, name="Carb", verts=12)

    # Frame: a twin-spar loop from the steering head down and back to the swingarm pivot.
    for side in (-1.0, 1.0):
        lib.tube([(side * 0.07, 0.42, 0.72), (side * 0.09, 0.20, 0.66),
                  (side * 0.09, -0.18, 0.44), (side * 0.07, -0.42, 0.36)],
                 0.022, "Frame", steel, sides=8)
    lib.tube([(0.0, 0.42, 0.72), (0.0, 0.10, 0.78), (0.0, -0.30, 0.78)], 0.020,
             "Backbone", steel, sides=8)

    # Fork: two stanchions from the head down to the front axle, raked back about 26 degrees.
    rake = math.radians(26.0)
    for side in (-1.0, 1.0):
        top = (side * 0.085, 0.46, 0.92)
        bot = (side * 0.085, front_y + math.sin(rake) * 0.62, r + math.cos(rake) * 0.0)
        lib.tube([top, (side * 0.085, 0.60, 0.66), (side * 0.085, 0.68, 0.34)],
                 0.019, "Fork", chrome, sides=8)
    # Triple clamp and bars.
    lib.box((0.20, 0.06, 0.05), at=(0.0, 0.46, 0.93), mat=steel, name="Clamp", bevel=0.01)
    lib.tube([(-d["bars"] / 2.0, 0.42, 0.98), (0.0, 0.46, 1.00), (d["bars"] / 2.0, 0.42, 0.98)],
             0.014, "Handlebar", chrome, sides=8)
    for side in (-1.0, 1.0):
        lib.cylinder(0.020, 0.11, at=(side * 0.30, 0.42, 0.98),
                     rot=(0.0, math.radians(90.0), 0.0), mat=rubber, name="Grip", verts=12)

    # Fuel tank: a lathed teardrop, then squashed on X so it is wider than it is tall.
    tank = lib.lathe([(0.0, -0.30), (0.09, -0.24), (0.145, -0.10), (0.150, 0.04),
                      (0.115, 0.16), (0.06, 0.24), (0.0, 0.28)],
                     "Tank", paint, axis="Z", steps=20)
    tank.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    tank.scale = (0.78, 1.0, 1.0)
    tank.location = (0.0, 0.14, 0.80)

    # Seat, tail and rear mudguard.
    lib.box((0.24, 0.46, 0.09), at=(0.0, -0.28, d["seat_h"] - 0.04), mat=seat,
            name="Seat", bevel=0.035)
    lib.box((0.16, 0.20, 0.10), at=(0.0, -0.54, d["seat_h"] - 0.06), mat=paint,
            name="Tail", bevel=0.03)

    # Mudguards: arcs swept over each wheel.
    for y, z, radius, span in ((front_y, r, r + 0.045, 1.5), (rear_y, r, r + 0.040, 1.1)):
        pts = []
        for i in range(9):
            a = math.radians(58.0 + (i / 8.0) * 118.0 * span / 1.5)
            pts.append((0.0, y + math.cos(a) * radius, z + math.sin(a) * radius))
        for side in (-1.0, 1.0):
            lib.tube([(side * 0.085, p[1], p[2]) for p in pts], 0.012, "Guard", paint, sides=6)

    # Exhaust: header down from the barrel, then a silencer along the right side.
    lib.tube([(0.06, 0.20, 0.44), (0.10, 0.24, 0.30), (0.13, 0.02, 0.26),
              (0.14, -0.30, 0.28)], 0.026, "Header", chrome, sides=10)
    lib.cylinder(0.048, 0.44, at=(0.145, -0.52, 0.29),
                 rot=(math.radians(90.0), 0.0, 0.0), mat=chrome, name="Silencer")

    # Headlight and instrument.
    lib.cylinder(0.085, 0.05, at=(0.0, 0.50, 0.86),
                 rot=(math.radians(90.0), 0.0, 0.0), mat=glass, name="Headlight")
    lib.box((0.11, 0.05, 0.06), at=(0.0, 0.42, 1.03), mat=steel, name="Cluster", bevel=0.01)

    # Swingarm and chain run.
    for side in (-1.0, 1.0):
        lib.tube([(side * 0.09, -0.18, 0.34), (side * 0.075, rear_y, r)],
                 0.018, "Swingarm", steel, sides=8)
    lib.tube([(0.10, -0.18, 0.30), (0.10, rear_y, 0.38)], 0.012, "Chain", steel, sides=6)

    # Pegs and stand, so the bike does not look like it is hovering.
    for side in (-1.0, 1.0):
        lib.cylinder(0.012, 0.10, at=(side * 0.16, -0.16, 0.24),
                     rot=(0.0, math.radians(90.0), 0.0), mat=steel, name="Peg", verts=8)
    lib.tube([(0.14, -0.20, 0.20), (0.24, -0.24, 0.02)], 0.012, "Stand", steel, sides=6)
    return paint


# --------------------------------------------------------------------------- three-wheeler

TRIKE = {
    "length": 2.72, "width": 1.40, "height": 1.72,
    "wheelbase": 1.92, "front_r": 0.28, "rear_r": 0.29,
    "track": 1.35, "floor": 0.36,
}


def build_tricycle(paint_hex: str = "E0B325", roof_hex: str = "12161A"):
    """A keke: waist-high tub, open cabin, canopy roof on four pillars.

    The first attempt lofted the whole thing to the roofline, which made a sealed crate
    with a wheel buried in it. What actually defines the silhouette is the *gap* between
    the waistline and the roof - you see through it to the bench seat and the far side.
    So the tub stops at 1.30 m and only pillars carry the canopy.
    """
    lib.reset()
    paint = lib.material("Paint", lib.srgb(paint_hex), roughness=0.34, metallic=0.30)
    roof = lib.material("Roof", lib.srgb(roof_hex), roughness=0.55)
    rubber = lib.material("Rubber", (0.020, 0.020, 0.022), roughness=0.88)
    rim = lib.material("Rim", (0.62, 0.63, 0.65), roughness=0.30, metallic=1.0)
    chrome = lib.material("Chrome", (0.80, 0.81, 0.83), roughness=0.16, metallic=1.0)
    glass = lib.material("Glass", (0.055, 0.075, 0.085), roughness=0.05)
    seat = lib.material("Seat", (0.10, 0.09, 0.10), roughness=0.75)
    trim = lib.material("Trim", (0.09, 0.09, 0.10), roughness=0.62)
    tint = lib.material("Tint", (0.045, 0.06, 0.07), roughness=0.10)

    d = TRIKE
    L = d["length"]
    fr, rr = d["front_r"], d["rear_r"]
    floor = d["floor"]
    belt = 1.21
    axle_f = 0.92
    axle_r = axle_f - d["wheelbase"]

    # --- wheels -------------------------------------------------------------------
    def wheel(radius, width, y, x=0.0):
        prof = [(radius - 0.055, -width * 0.5), (radius - 0.016, -width * 0.34),
                (radius, 0.0), (radius - 0.016, width * 0.34), (radius - 0.055, width * 0.5)]
        tyre = lib.lathe(prof, "Tyre", rubber, axis="Z", steps=26)
        tyre.rotation_euler = (0.0, math.radians(90.0), 0.0)
        tyre.location = (x, y, radius)
        disc = lib.lathe([(0.0, 0.014), (radius * 0.62, 0.012), (radius * 0.62, -0.016),
                          (0.0, -0.016)], "Rim", rim, axis="Z", steps=22)
        disc.rotation_euler = (0.0, math.radians(90.0), 0.0)
        disc.location = (x, y, radius)
        return tyre, disc

    wheel(fr, 0.10, axle_f)
    for side in (-1.0, 1.0):
        wheel(rr, 0.15, axle_r, side * d["track"] * 0.5)

    # --- tub: solid below the waist, nose diving over the front wheel ---------------
    # The body's lower edge rides *above* the axles so the wheels stand proud in their
    # arches, and the nose bottom lifts clear of the front wheel. A body whose sill drops
    # to axle height does not read as a vehicle - it reads as a crate on castors.
    plan = [
        (1.14, 0.24, 0.66, 0.92, 0.07),
        (1.04, 0.40, 0.62, 1.03, 0.08),
        (0.92, 0.53, 0.58, 1.11, 0.09),
        (0.78, 0.60, 0.56, 1.16, 0.09),
        (0.62, 0.63, 0.55, belt, 0.08),
        (-0.64, 0.63, 0.55, belt, 0.08),
        (-1.16, 0.61, 0.55, belt - 0.02, 0.08),
        (-L / 2.0, 0.54, 0.58, belt - 0.10, 0.08),
    ]
    tub = lib.loft([lib.rounded_rect((0.0, y, (zb + zt) * 0.5), hw * 2.0, zt - zb, c, 4)
                    for (y, hw, zb, zt, c) in plan], "Tub", paint)

    # Arches cut, not implied: a keke body has a visible wheel opening at each corner.
    for (ay, ar) in ((axle_f, fr), (axle_r, rr)):
        for side in (-1.0, 1.0):
            cutter = lib.cylinder(ar + 0.075, 0.52,
                                  at=(side * 0.55, ay, ar),
                                  rot=(0.0, math.radians(90.0), 0.0),
                                  name="ArchCutter", verts=28)
            cutter.hide_render = True
            mod = tub.modifiers.new("Arch", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.object = cutter
            bpy.context.view_layer.objects.active = tub
            bpy.ops.object.modifier_apply(modifier=mod.name)
            bpy.data.objects.remove(cutter, do_unlink=True)

    # --- canopy: domed roof, wider than the pillars, carried on four posts ----------
    roof_plan = [
        (0.62, 0.62, 1.60, 1.665),
        (0.30, 0.655, 1.62, 1.695),
        (-0.40, 0.66, 1.62, 1.70),
        (-1.00, 0.645, 1.60, 1.685),
        (-1.32, 0.60, 1.57, 1.655),
    ]
    lib.loft([lib.rounded_rect((0.0, y, (zb + zt) * 0.5), hw * 2.0, zt - zb, 0.075, 4)
              for (y, hw, zb, zt) in roof_plan], "Canopy", roof)

    pillar_x = 0.615
    for side in (-1.0, 1.0):
        for (py, lean) in ((0.58, 0.02), (0.02, 0.0), (-0.62, 0.0), (-1.30, -0.03)):
            lib.box((0.062, 0.075, 0.40), at=(side * pillar_x, py, 1.48),
                    rot=(math.radians(lean * 300.0), 0.0, 0.0), mat=roof,
                    name="Pillar", bevel=0.012)

    # --- glazing: raked windscreen, and an open (dark) rear window ------------------
    lib.panel([(-0.585, 0.615, 1.26), (0.585, 0.615, 1.26),
               (0.590, 0.545, 1.655), (-0.590, 0.545, 1.655)],
              glass, "Windscreen", thickness=0.006)
    # windscreen surround, so the glass is a pane in a frame rather than a floating sheet
    for (a, b) in (((-0.59, 0.615, 1.26), (0.59, 0.615, 1.26)),
                   ((-0.59, 0.545, 1.655), (0.59, 0.545, 1.655))):
        lib.tube([a, b], 0.017, "ScreenFrame", trim, sides=6)
    lib.panel([(-0.50, -1.335, 1.24), (0.50, -1.335, 1.24),
               (0.47, -1.335, 1.60), (-0.47, -1.335, 1.60)],
              tint, "RearGlass", thickness=0.006)

    # --- interior: bench, floor mat, dash, grab rail --------------------------------
    lib.box((1.06, 0.46, 0.11), at=(0.0, -0.50, floor + 0.20), mat=seat,
            name="Bench", bevel=0.03)
    lib.box((1.06, 0.09, 0.36), at=(0.0, -0.74, floor + 0.40), mat=seat,
            name="BenchBack", bevel=0.02)
    lib.box((1.02, 1.70, 0.02), at=(0.0, -0.42, floor + 0.02), mat=trim,
            name="Mat", bevel=0.0)
    lib.box((1.20, 0.16, 0.20), at=(0.0, 0.54, 1.16), mat=trim, name="Dash", bevel=0.03)
    lib.cylinder(0.075, 0.012, at=(-0.30, 0.60, 1.18), rot=(math.radians(90.0), 0.0, 0.0),
                 mat=chrome, name="Gauge", verts=18)

    # --- controls: handlebar on a raked column -------------------------------------
    lib.tube([(0.0, 0.55, 0.62), (0.0, 0.60, 1.02), (0.0, 0.60, 1.20)], 0.028,
             "Column", chrome, sides=8)
    lib.tube([(-0.33, 0.62, 1.22), (0.0, 0.60, 1.24), (0.33, 0.62, 1.22)], 0.017,
             "Bars", chrome, sides=8)
    for side in (-1.0, 1.0):
        lib.cylinder(0.023, 0.11, at=(side * 0.29, 0.62, 1.22),
                     rot=(0.0, math.radians(90.0), 0.0), mat=rubber, name="Grip", verts=10)

    # --- lamps: one round headlight in the nose, indicators, tail lamps ------------
    lib.cylinder(0.078, 0.05, at=(0.0, 1.095, 0.66),
                 rot=(math.radians(90.0), 0.0, 0.0), mat=chrome, name="HeadlightRim", verts=20)
    lib.cylinder(0.062, 0.03, at=(0.0, 1.115, 0.66),
                 rot=(math.radians(90.0), 0.0, 0.0), mat=glass, name="Headlight", verts=20)
    amber = lib.material("Amber", (0.85, 0.45, 0.06), roughness=0.25)
    red = lib.material("Red", (0.55, 0.04, 0.04), roughness=0.25)
    for side in (-1.0, 1.0):
        lib.box((0.06, 0.03, 0.08), at=(side * 0.34, 1.02, 0.44), mat=amber,
                name="IndicatorF", bevel=0.008)
        lib.box((0.07, 0.03, 0.11), at=(side * 0.44, -1.355, 0.86), mat=red,
                name="Tail", bevel=0.008)

    # --- front fork and mudguard over the exposed front wheel ----------------------
    for side in (-1.0, 1.0):
        lib.tube([(side * 0.055, axle_f, 0.30), (side * 0.048, axle_f - 0.02, 0.86)],
                 0.019, "Fork", chrome, sides=8)
    guard = []
    for i in range(9):
        a = math.radians(28.0 + i * 18.0)
        guard.append((0.0, axle_f + math.cos(a) * (fr + 0.045),
                      fr + math.sin(a) * (fr + 0.045)))
    lib.tube(guard, 0.075, "Mudguard", paint, sides=8)
    lib.tube(guard, 0.030, "MudguardLip", trim, sides=6)

    # --- running boards, bumper, mirrors, plate ------------------------------------
    for side in (-1.0, 1.0):
        lib.box((0.16, 0.86, 0.05), at=(side * 0.60, -0.34, 0.33), mat=trim,
                name="Board", bevel=0.015)
        lib.tube([(side * 0.62, 0.58, 1.20), (side * 0.70, 0.52, 1.34)], 0.012,
                 "MirrorStem", chrome, sides=6)
        lib.box((0.02, 0.11, 0.14), at=(side * 0.715, 0.51, 1.36), mat=chrome,
                name="Mirror", bevel=0.01)
    lib.tube([(-0.26, 1.09, 0.40), (0.0, 1.12, 0.38), (0.26, 1.09, 0.40)], 0.022,
             "Bumper", chrome, sides=8)
    lib.box((0.30, 0.02, 0.10), at=(0.0, -1.365, 0.55), mat=lib.material(
        "Plate", (0.82, 0.82, 0.78), roughness=0.5), name="Plate")
    return paint


def main() -> int:
    import sys
    which = "moto"
    out = "/tmp/vehicle_moto.png"
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    if args:
        which = args[0]
    if len(args) > 1:
        out = args[1]
    if which == "trike":
        build_tricycle()
        lib.ground(color=(0.12, 0.125, 0.13))
        lib.studio(target=(0.0, 0.06, 0.84), subject_size=1.62, azimuth=146.0,
                   elevation=13.0, fov=40.0, res=(1100, 700), samples=64, tightness=3.45)
    else:
        build_motorcycle()
        lib.ground(color=(0.12, 0.125, 0.13))
        lib.studio(target=(0.0, 0.0, 0.60), subject_size=1.10, azimuth=54.0,
                   elevation=13.0, fov=38.0, res=(1100, 700), samples=64, tightness=3.3)
    lib.shoot(out)
    lib.export_glb(f"/tmp/vehicle_{which}.glb")
    print(f"BUILT {which} -> {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
