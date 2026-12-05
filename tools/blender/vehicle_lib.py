"""Vehicle library: real-world body proportions, as data.

Why a table and not a class per car
-----------------------------------
A sedan, a coupe, a hatchback, an mpv and a pickup are the same construction: a chain of
cross sections lofted into a shell, a smaller lofted cabin, four wheels in arches, and lamps
at either end. What differs is **dimensions and the section plan**. So the plan is data:

    {"length": 4.88, "width": 1.84, ...,
     "body":  [(y, half_width, z_bottom, z_top, corner), ...],
     "cabin": [(y, half_width, z_bottom, z_top), ...]}

That means a new vehicle is a dictionary entry, not a copy of 300 lines, and every vehicle
gets the fixes made to the builder (tapered sills, boolean arches, merged roof) for free.

Reference dimensions
--------------------
Measured from the real vehicles these are modelled on, in metres:

| Model | Length | Width | Height | Wheelbase | Track | Wheel |
|---|---|---|---|---|---|---|
| Sedan   (Camry-class) | 4.88 | 1.84 | 1.45 | 2.82 | 1.58 | 0.67 |
| Coupe   (RC-class)    | 4.70 | 1.84 | 1.39 | 2.73 | 1.58 | 0.68 |
| Hatch   (Corolla-class)| 4.37 | 1.79 | 1.46 | 2.64 | 1.53 | 0.63 |
| MPV     (Sienna-class) | 5.17 | 1.99 | 1.75 | 3.03 | 1.72 | 0.71 |
| Pickup  (Hilux-class)  | 5.33 | 1.86 | 1.82 | 3.09 | 1.55 | 0.77 |
| Van     (Transit-class)| 5.53 | 2.05 | 2.55 | 3.30 | 1.75 | 0.72 |

Body types are described by their proportions, never by a badge. A "Camry-class sedan" is an
honest description of a shape; claiming to model a specific trademarked vehicle is not.

Tooling note: the whole geometry is built with `blender.lib` primitives (loft, lathe,
extrude) and the same pipeline renders and exports it. Nothing here is a scaled cube.
"""

from __future__ import annotations

import math

import bpy

from blender import lib

# --------------------------------------------------------------------------- plans
#
# Section tuple: (y, half_width, z_bottom, z_top, corner_radius)
# Cabin tuple:   (y, half_width, z_bottom, z_top)
#
# y runs from -length/2 (rear) to +length/2 (front). Per `lib` conventions +Y is forward.

SEDAN = {
    "name": "sedan",
    "length": 4.88, "width": 1.84, "height": 1.45,
    "wheelbase": 2.82, "track": 1.58, "wheel_r": 0.335, "tyre_w": 0.225,
    "ground": 0.15, "shoulder": 0.86,
    "body": [
        (-2.44, 0.72, 0.40, 0.80, 0.13), (-2.28, 0.86, 0.24, 0.92, 0.14),
        (-1.95, 0.91, 0.18, 0.99, 0.13), (-1.50, 0.91, 0.14, 1.02, 0.12),
        (-0.90, 0.90, 0.12, 1.02, 0.11), (-0.10, 0.90, 0.11, 1.02, 0.11),
        ( 0.70, 0.90, 0.11, 1.02, 0.11), ( 1.30, 0.89, 0.13, 1.01, 0.11),
        ( 1.90, 0.86, 0.17, 0.96, 0.13), ( 2.28, 0.80, 0.23, 0.89, 0.14),
        ( 2.44, 0.68, 0.38, 0.78, 0.13),
    ],
    "cabin": [
        (-1.42, 0.62, 0.84, 0.92), (-1.06, 0.72, 0.86, 1.18),
        (-0.40, 0.76, 0.86, 1.40), ( 0.30, 0.76, 0.86, 1.44),
        ( 0.72, 0.75, 0.86, 1.42), ( 1.06, 0.70, 0.86, 1.30),
        ( 1.30, 0.64, 0.85, 1.02),
    ],
    "roof": (1, -2),       # cabin slice indices the roof panel spans
}

COUPE = {
    "name": "coupe",
    "length": 4.70, "width": 1.84, "height": 1.39,
    "wheelbase": 2.73, "track": 1.58, "wheel_r": 0.34, "tyre_w": 0.245,
    "ground": 0.13, "shoulder": 0.80,
    "body": [
        (-2.35, 0.74, 0.36, 0.76, 0.12), (-2.18, 0.88, 0.22, 0.86, 0.13),
        (-1.80, 0.92, 0.16, 0.92, 0.12), (-1.30, 0.92, 0.12, 0.94, 0.11),
        (-0.70, 0.92, 0.10, 0.94, 0.10), ( 0.00, 0.92, 0.10, 0.94, 0.10),
        ( 0.72, 0.91, 0.11, 0.93, 0.10), ( 1.35, 0.90, 0.13, 0.91, 0.11),
        ( 1.85, 0.87, 0.17, 0.86, 0.12), ( 2.18, 0.80, 0.22, 0.80, 0.13),
        ( 2.35, 0.68, 0.34, 0.72, 0.12),
    ],
    # The coupe's whole character is here: a long bonnet, a low fastback roof that starts
    # further back and falls further forward than the sedan's.
    "cabin": [
        (-1.60, 0.60, 0.80, 0.86), (-1.20, 0.72, 0.80, 1.06),
        (-0.70, 0.77, 0.80, 1.28), (-0.10, 0.77, 0.80, 1.35),
        ( 0.45, 0.75, 0.80, 1.32), ( 0.85, 0.68, 0.80, 1.16),
        ( 1.12, 0.60, 0.79, 0.92),
    ],
    "roof": (1, -2),
}

HATCH = {
    "name": "hatch",
    "length": 4.37, "width": 1.79, "height": 1.46,
    "wheelbase": 2.64, "track": 1.53, "wheel_r": 0.315, "tyre_w": 0.205,
    "ground": 0.15, "shoulder": 0.84,
    "body": [
        (-2.18, 0.72, 0.40, 0.82, 0.13), (-2.02, 0.86, 0.24, 0.94, 0.14),
        (-1.70, 0.89, 0.18, 1.00, 0.13), (-1.20, 0.89, 0.14, 1.02, 0.12),
        (-0.60, 0.89, 0.12, 1.02, 0.11), ( 0.10, 0.89, 0.11, 1.02, 0.11),
        ( 0.80, 0.88, 0.12, 1.01, 0.11), ( 1.35, 0.86, 0.14, 0.99, 0.12),
        ( 1.80, 0.82, 0.18, 0.93, 0.13), ( 2.05, 0.76, 0.23, 0.86, 0.14),
        ( 2.18, 0.66, 0.36, 0.76, 0.13),
    ],
    # Upright and tall — a hatchback is a small box, not a small sedan.
    "cabin": [
        (-1.28, 0.62, 0.84, 0.92), (-0.98, 0.72, 0.84, 1.20),
        (-0.50, 0.76, 0.84, 1.40), ( 0.15, 0.76, 0.84, 1.44),
        ( 0.65, 0.74, 0.84, 1.40), ( 1.00, 0.68, 0.84, 1.26),
        ( 1.22, 0.60, 0.83, 1.00),
    ],
    "roof": (1, -2),
}

MPV = {
    "name": "mpv",
    "length": 5.17, "width": 1.99, "height": 1.75,
    "wheelbase": 3.03, "track": 1.72, "wheel_r": 0.355, "tyre_w": 0.235,
    "ground": 0.16, "shoulder": 0.98,
    "body": [
        (-2.58, 0.80, 0.40, 0.94, 0.14), (-2.40, 0.94, 0.24, 1.06, 0.15),
        (-2.00, 0.98, 0.18, 1.12, 0.14), (-1.40, 0.98, 0.14, 1.14, 0.13),
        (-0.60, 0.98, 0.12, 1.14, 0.12), ( 0.20, 0.98, 0.12, 1.14, 0.12),
        ( 0.95, 0.97, 0.13, 1.13, 0.12), ( 1.55, 0.95, 0.16, 1.10, 0.13),
        ( 2.10, 0.90, 0.20, 1.03, 0.14), ( 2.42, 0.82, 0.26, 0.96, 0.15),
        ( 2.58, 0.70, 0.40, 0.86, 0.14),
    ],
    # A people carrier: the cabin starts almost at the rear axle and the roof runs flat.
    "cabin": [
        (-2.30, 0.80, 0.96, 1.24), (-1.90, 0.88, 0.96, 1.60),
        (-1.00, 0.90, 0.96, 1.72), ( 0.00, 0.90, 0.96, 1.74),
        ( 0.90, 0.89, 0.96, 1.72), ( 1.35, 0.84, 0.96, 1.56),
        ( 1.62, 0.74, 0.96, 1.18),
    ],
    "roof": (1, -2),
}

VAN = {
    "name": "van",
    "length": 5.53, "width": 2.05, "height": 2.55,
    "wheelbase": 3.30, "track": 1.75, "wheel_r": 0.36, "tyre_w": 0.225,
    "ground": 0.20, "shoulder": 1.10,
    "body": [
        (-2.76, 0.92, 0.44, 1.30, 0.12), (-2.70, 1.01, 0.26, 1.80, 0.12),
        (-2.20, 1.02, 0.22, 2.42, 0.10), (-1.00, 1.02, 0.20, 2.52, 0.10),
        ( 0.60, 1.02, 0.20, 2.52, 0.10), ( 1.70, 1.00, 0.20, 2.44, 0.10),
        ( 2.20, 0.95, 0.24, 2.10, 0.12), ( 2.55, 0.88, 0.30, 1.60, 0.13),
        ( 2.76, 0.76, 0.44, 1.10, 0.13),
    ],
    # No separate cabin: a panel van is one volume. The cabin loft is used here for the
    # windscreen and front side glass only, and is inside the body's own silhouette.
    "cabin": [
        (-0.20, 0.96, 1.20, 2.50), ( 0.60, 0.96, 1.20, 2.50),
        ( 1.40, 0.94, 1.20, 2.36), ( 1.80, 0.90, 1.20, 2.10),
        ( 2.05, 0.84, 1.20, 1.70),
    ],
    "roof": (0, -1),
}

PICKUP = {
    "name": "pickup",
    "length": 5.33, "width": 1.86, "height": 1.82,
    "wheelbase": 3.09, "track": 1.55, "wheel_r": 0.385, "tyre_w": 0.255,
    "ground": 0.22, "shoulder": 1.00,
    "body": [
        (-2.66, 0.80, 0.52, 0.98, 0.10), (-2.60, 0.92, 0.34, 1.06, 0.10),
        (-1.60, 0.93, 0.32, 1.04, 0.10), (-0.90, 0.93, 0.30, 1.02, 0.10),
        (-0.20, 0.93, 0.30, 1.04, 0.10), ( 0.70, 0.93, 0.32, 1.06, 0.10),
        ( 1.40, 0.92, 0.34, 1.04, 0.10), ( 1.95, 0.90, 0.38, 0.98, 0.11),
        ( 2.40, 0.86, 0.42, 0.92, 0.12), ( 2.66, 0.74, 0.48, 0.86, 0.12),
    ],
    # A pickup's cabin is a short box set well back, with a bonnet in front of it and an open
    # load bed behind. The bed is a separate built part, not a section.
    "cabin": [
        (-0.62, 0.86, 1.02, 1.72), (-0.30, 0.90, 1.02, 1.80),
        ( 0.30, 0.90, 1.02, 1.82), ( 0.72, 0.87, 1.02, 1.72),
        ( 0.98, 0.78, 1.02, 1.40),
    ],
    "roof": (0, -1),
    "bed": (-2.55, -0.72, 0.93, 1.32),    # y_start, y_end, half_width, wall_top
}


MODELS = {m["name"]: m for m in (SEDAN, COUPE, HATCH, MPV, VAN, PICKUP)}


# --------------------------------------------------------------------------- builder

def _section(y, half_width, z_bottom, z_top, corner, per_corner=4):
    return lib.rounded_rect((0.0, y, (z_bottom + z_top) * 0.5),
                            half_width * 2.0, z_top - z_bottom, corner, per_corner)


def build(spec, paint_hex="8E1B1B", glass_hex="14202B"):
    """Build one vehicle from a spec dictionary. Returns the paint material."""
    lib.reset()
    L = spec["length"]
    wheelbase = spec["wheelbase"]
    track = spec["track"]
    wr = spec["wheel_r"]
    tw = spec["tyre_w"]
    ground = spec["ground"]

    paint = lib.material("Paint", lib.srgb(paint_hex), roughness=0.22, metallic=0.75)
    glass = lib.material("Glass", lib.srgb(glass_hex), roughness=0.06)
    rubber = lib.material("Rubber", (0.022, 0.022, 0.025), roughness=0.85)
    rim = lib.material("Rim", (0.62, 0.63, 0.65), roughness=0.28, metallic=1.0)
    head = lib.material("Headlight", (0.90, 0.92, 0.88), roughness=0.10)
    tail = lib.material("Taillight", (0.62, 0.06, 0.06), roughness=0.20)
    chrome = lib.material("Chrome", (0.76, 0.78, 0.80), roughness=0.25, metallic=1.0)
    dark = lib.material("Grille", (0.04, 0.045, 0.05), roughness=0.55)

    # --- shell
    rings = [_section(*s) for s in spec["body"]]
    body = lib.loft(rings, "Body", paint)

    # --- wheel arches, cut not stuck on
    for side in (-1.0, 1.0):
        for y in (-wheelbase / 2.0, wheelbase / 2.0):
            cutter = lib.cylinder(wr + 0.055, 0.46,
                                  at=(side * (spec["width"] * 0.45), y, wr + ground),
                                  rot=(0.0, math.radians(90.0), 0.0),
                                  name="ArchCutter", verts=32)
            cutter.hide_render = True
            mod = body.modifiers.new("Arch", "BOOLEAN")
            mod.operation = "DIFFERENCE"
            mod.object = cutter
            bpy.context.view_layer.objects.active = body
            bpy.ops.object.modifier_apply(modifier=mod.name)
            bpy.data.objects.remove(cutter, do_unlink=True)

    # --- cabin and roof
    cabin_rings = [_section(y, hw, zb, zt, 0.10, 3) for (y, hw, zb, zt) in spec["cabin"]]
    lib.loft(cabin_rings, "Cabin", glass)
    a, b = spec["roof"]
    roof_plan = spec["cabin"][a:len(spec["cabin"]) + b] if b < 0 else spec["cabin"][a:]
    if len(roof_plan) >= 2:
        lib.loft([_section(y, hw - 0.015, zt - 0.018, zt + 0.004, 0.09, 3)
                  for (y, hw, zb, zt) in roof_plan], "Roof", paint,
                 cap_start=False, cap_end=False)

    # --- wheels
    profile = [
        (wr - 0.09, -tw / 2.0), (wr - 0.035, -tw / 2.0 + 0.012),
        (wr - 0.007, -tw / 2.0 + 0.045), (wr, 0.0),
        (wr - 0.007, tw / 2.0 - 0.045), (wr - 0.035, tw / 2.0 - 0.012),
        (wr - 0.09, tw / 2.0),
    ]
    for side in (-1.0, 1.0):
        for y in (-wheelbase / 2.0, wheelbase / 2.0):
            x = side * (track / 2.0)
            tyre = lib.lathe(profile, "Tyre", rubber, axis="Z", steps=28)
            tyre.rotation_euler = (0.0, math.radians(90.0), 0.0)
            tyre.location = (x, y, wr + ground)
            disc = lib.lathe([(0.0, 0.012), (wr * 0.60, 0.012), (wr * 0.70, 0.0),
                              (wr * 0.70, -0.05), (wr * 0.60, -0.06), (0.0, -0.06)],
                             "Rim", rim, axis="Z", steps=24)
            disc.rotation_euler = (0.0, math.radians(90.0), 0.0)
            disc.location = (x + side * 0.02, y, wr + ground)

    # --- lamps, grille, mirrors, handles
    half_l = L / 2.0
    hw_front = spec["body"][-1][1]
    for side in (-1.0, 1.0):
        lib.box((0.30, 0.06, 0.13), at=(side * hw_front * 0.78, half_l - 0.03,
                                        spec["shoulder"] - 0.10),
                mat=head, name="Headlight", bevel=0.02)
        lib.box((0.32, 0.05, 0.11), at=(side * hw_front * 0.78, -half_l + 0.03,
                                        spec["shoulder"] - 0.08),
                mat=tail, name="Taillight", bevel=0.02)
        # mirror
        lib.cylinder(0.022, 0.09, at=(side * (spec["width"] * 0.47),
                                      spec["cabin"][-1][0] - 0.10, spec["shoulder"] + 0.12),
                     rot=(0.0, math.radians(90.0), 0.0), mat=paint, name="MirrorStalk")
        lib.box((0.075, 0.17, 0.10), at=(side * (spec["width"] * 0.51),
                                         spec["cabin"][-1][0] - 0.08, spec["shoulder"] + 0.13),
                mat=paint, name="MirrorCap", bevel=0.02)
        # door handle
        lib.box((0.025, 0.14, 0.035), at=(side * (spec["width"] * 0.49), -0.05,
                                          spec["shoulder"] - 0.02),
                mat=chrome, name="Handle", bevel=0.008)
    lib.box((spec["width"] * 0.34, 0.04, 0.16),
            at=(0.0, half_l - 0.03, spec["shoulder"] - 0.28), mat=dark,
            name="Grille", bevel=0.01)

    # --- an open load bed, for the pickup
    if "bed" in spec:
        y0, y1, bhw, top = spec["bed"]
        floor_z = spec["body"][1][2] + 0.02
        lib.box((bhw * 2.0, y1 - y0, 0.05), at=(0.0, (y0 + y1) * 0.5, floor_z),
                mat=paint, name="BedFloor")
        for side in (-1.0, 1.0):
            lib.box((0.05, y1 - y0, top - floor_z),
                    at=(side * bhw, (y0 + y1) * 0.5, (floor_z + top) * 0.5),
                    mat=paint, name="BedWall", bevel=0.01)
        lib.box((bhw * 2.0, 0.05, top - floor_z), at=(0.0, y0, (floor_z + top) * 0.5),
                mat=paint, name="Tailgate", bevel=0.01)

    return paint


def main() -> int:
    import sys
    name = "sedan"
    out = "/tmp/vehicle.png"
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    if args:
        name = args[0]
    if len(args) > 1:
        out = args[1]
    spec = MODELS[name]
    build(spec)
    lib.ground(color=(0.12, 0.125, 0.13))
    lib.studio(target=(0.0, 0.0, spec["height"] * 0.5),
               subject_size=spec["length"] * 0.53,
               azimuth=52.0, elevation=13.0, fov=38.0,
               res=(1100, 700), samples=64, tightness=3.2)
    lib.shoot(out)
    lib.export_glb(f"/tmp/vehicle_{name}.glb")
    print(f"BUILT {name} -> {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
