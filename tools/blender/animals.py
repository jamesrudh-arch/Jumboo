"""Build the city's animals in Blender and render them for review.

Why Blender and not more hand-written triangle soup in GDScript: the previous birds, bats and
moths were assembled from ad-hoc triangles with no shared topology, and they read as crumpled
paper. A bird is a lofted body, a head on a neck, wings that are panels of real feathers, and
a fan tail - shapes that want a modelling environment, not a `SurfaceTool`.

Facing +Z. Sizes are real: a feral pigeon is 32-37 cm long with a 64-72 cm span, a pipistrelle
bat is 4 cm with a 20 cm span, a brown rat is 25 cm plus a 22 cm tail.

    tools/blender/run.sh tools/blender/animals.py
"""
from __future__ import annotations

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from blender import lib  # noqa: E402

OUT = os.environ.get("BLENDER_OUT", "/tmp/blend-animals")


# ------------------------------------------------------------------------------- pigeon
#
# Axis convention: **+Y is forward** (the bird's beak), **+Z is up**, X is the bird's left.
# The first version of this file used Z as forward, which is the mistake that makes sense
# only inside Blender's own camera: the pigeon was built lying on its back with its wings
# flat on the floor. The exporter maps Blender (x, y, z) to glTF (x, z, -y), so +Y forward,
# +Z up becomes -Z forward, +Y up in the engine - i.e. the same convention as a Godot mesh.

def pigeon():
    body_mat = lib.material("PigeonGrey", lib.srgb("#8a929c"), 0.66)
    head_mat = lib.material("PigeonHead", lib.srgb("#4a5361"), 0.58)
    neck_mat = lib.material("PigeonNeck", lib.srgb("#3f6d66"), 0.55, 0.15)
    wing_mat = lib.material("PigeonWing", lib.srgb("#5e6774"), 0.6)
    tip_mat = lib.material("PigeonTip", lib.srgb("#2b3138"), 0.62)
    beak_mat = lib.material("PigeonBeak", lib.srgb("#2a2b2c"), 0.42)
    eye_mat = lib.material("PigeonEye", lib.srgb("#0d0f11"), 0.18)
    foot_mat = lib.material("PigeonFoot", lib.srgb("#a8504a"), 0.52)

    parts = []

    # Body: sections from tail root (+Y negative) to breast, each an ellipse in XZ, each
    # lifted or dropped so the belly line and the back line are different curves. A pigeon
    # is deep-chested and narrow: 9 cm deep, 7 cm wide.
    # (y, half_width_x, half_height_z, centre_z)
    sections = [
        (-0.150, 0.012, 0.012, 0.020),
        (-0.115, 0.028, 0.030, 0.017),
        (-0.070, 0.040, 0.045, 0.012),
        (-0.020, 0.045, 0.050, 0.008),
        (0.030, 0.044, 0.049, 0.006),
        (0.075, 0.036, 0.041, 0.008),
        (0.110, 0.024, 0.027, 0.014),
    ]
    rings = []
    for y, rx, rz, cz in sections:
        ring = []
        for i in range(16):
            a = lib.TAU * i / 16
            ring.append((math.cos(a) * rx, y, cz + math.sin(a) * rz))
        rings.append(ring)
    parts.append(lib.loft(rings, "PigeonBody", body_mat, smooth=True))

    # Neck: a lofted taper from the breast to the head. A constant-radius tube here is a
    # plug, not a neck - the whole read of a bird's neck is that it narrows as it rises and
    # swells where it meets the body.
    neck_sections = [
        (0.060, 0.028, 0.030, 0.048),
        (0.074, 0.023, 0.025, 0.056),
        (0.086, 0.019, 0.021, 0.066),
        (0.096, 0.017, 0.019, 0.076),
        (0.102, 0.016, 0.018, 0.085),
    ]
    neck_rings = []
    for y, rx, rz, cz in neck_sections:
        neck_rings.append([(math.cos(lib.TAU * i / 12) * rx, y,
                            cz + math.sin(lib.TAU * i / 12) * rz) for i in range(12)])
    parts.append(lib.loft(neck_rings, "PigeonNeck", neck_mat, smooth=True))

    head = lib.sphere((0.019, 0.026, 0.020), at=(0.0, 0.116, 0.092), mat=head_mat,
                      name="PigeonHead", subdiv=3)
    parts.append(head)

    # Beak: forward and slightly down from the front of the head.
    parts.append(lib.cone(0.0085, 0.0012, 0.020, at=(0.0, 0.138, 0.088),
                          rot=(math.radians(-82), 0, 0), verts=10, mat=beak_mat, name="PigeonBeak"))
    # Cere: the pale fleshy knob at the top of a pigeon's beak. It is the detail that says
    # "pigeon" rather than "generic bird".
    cere = lib.sphere((0.010, 0.009, 0.006), at=(0.0, 0.130, 0.094),
                      mat=lib.material("PigeonCere", lib.srgb("#c8c2b4"), 0.45),
                      name="PigeonCere", subdiv=2)
    parts.append(cere)

    for side in (-1, 1):
        parts.append(lib.sphere(0.0040, at=(side * 0.017, 0.126, 0.094), mat=eye_mat,
                                name="PigeonEye", subdiv=2))

    # Tail: twelve feathers fanned in plan, drooping slightly, each a flattened blade.
    for i in range(12):
        t = (i / 11.0) - 0.5
        yaw = math.radians(t * 36.0)
        length = 0.088 - abs(t) * 0.022
        base = Vector((t * 0.016, -0.148, 0.022 - abs(t) * 0.002))
        tip = base + Vector((math.sin(yaw) * length, -math.cos(yaw) * length, -0.010))
        feather = lib.tube([base, base.lerp(tip, 0.55), tip], 0.0060 - abs(t) * 0.0012,
                           "PigeonTailFeather", tip_mat, sides=6)
        feather.scale = (1.0, 1.0, 0.42)
        parts.append(feather)

    # Wings: shoulder inside the body, elbow out, wrist out and back, tip further back. The
    # whole wing is a swept panel with a stepped trailing edge of primaries.
    for side in (-1, 1):
        sgn = side
        shoulder = Vector((sgn * 0.036, 0.030, 0.038))
        elbow = Vector((sgn * 0.115, 0.016, 0.046))
        wrist = Vector((sgn * 0.190, -0.028, 0.042))
        tip = Vector((sgn * 0.248, -0.088, 0.030))
        parts.append(lib.tube([shoulder, elbow, wrist], 0.0085, "PigeonWingArm", wing_mat, sides=8))
        # Coverts: the wing's surface, as a swept and lofted sheet with a rounded leading
        # edge rather than a flat plate. Each cross-section runs from the leading edge back
        # to the trailing edge, and the wing thins towards the tip.
        # (along the span 0..1, leading y/z, trailing y/z, thickness)
        span = [
            (0.00, 0.034, 0.040, -0.028, 0.034, 0.016),
            (0.30, 0.022, 0.046, -0.062, 0.036, 0.014),
            (0.62, 0.004, 0.046, -0.090, 0.034, 0.011),
            (0.86, -0.020, 0.043, -0.112, 0.031, 0.008),
            (1.00, -0.038, 0.040, -0.124, 0.029, 0.005),
        ]
        wing_rings = []
        for u, ly, lz, ty, tz, th in span:
            x = sgn * (0.036 + u * 0.170)
            ring = []
            # A thin aerofoil section: leading edge round, trailing edge sharp.
            for a in range(10):
                ang = lib.TAU * a / 10
                f = (math.cos(ang) + 1.0) * 0.5      # 1 at leading edge, 0 at trailing
                y = ly + (ty - ly) * (1.0 - f)
                z = lz + (tz - lz) * (1.0 - f) + math.sin(ang) * th
                ring.append((x, y, z))
            wing_rings.append(ring)
        parts.append(lib.loft(wing_rings, "PigeonCovert", wing_mat, smooth=True))
        inner_back = Vector((sgn * 0.040, -0.030, 0.034))
        mid_back = Vector((sgn * 0.120, -0.078, 0.036))
        outer_back = Vector((sgn * 0.196, -0.118, 0.032))
        # Secondaries: a row of short feathers along the trailing edge.
        for f in range(7):
            u = f / 6.0
            a = elbow.lerp(wrist, u)
            b = mid_back.lerp(outer_back, u)
            out = b + (b - a).normalized() * 0.022
            feather = lib.tube([b, b.lerp(out, 0.5), out], 0.0045, "PigeonSecondary",
                               wing_mat, sides=5)
            feather.scale = (1.0, 1.0, 0.4)
            parts.append(feather)
        # Primaries: six long feathers off the wrist, swept back past the tail.
        for f in range(6):
            t = f / 5.0
            root = wrist.lerp(tip, 0.1 + t * 0.6)
            out = root + Vector((sgn * (0.030 - t * 0.010), -0.085 - t * 0.030, -0.004))
            feather = lib.tube([root, root.lerp(out, 0.5), out], 0.0060 - t * 0.0018,
                               "PigeonPrimary", tip_mat, sides=6)
            feather.scale = (1.0, 1.0, 0.36)
            parts.append(feather)

    # Feet: tucked up under the belly, the way a pigeon's are in flight.
    for side in (-1, 1):
        hip = Vector((side * 0.018, -0.030, -0.010))
        ankle = Vector((side * 0.021, -0.075, 0.004))
        parts.append(lib.tube([hip, ankle], 0.0038, "PigeonLeg", foot_mat, sides=6))
        for toe in range(3):
            a = math.radians(-22 + toe * 22)
            t1 = ankle + Vector((math.sin(a) * 0.026, -math.cos(a) * 0.026, -0.002))
            parts.append(lib.tube([ankle, t1], 0.0020, "PigeonToe", foot_mat, sides=5))

    return lib.join(parts, "Pigeon")


def lib_panel(quad, mat, name, into):
    """A thin solid panel from four points, for wing membranes."""
    a, b, c, d = [Vector(p) for p in quad]
    normal = (b - a).cross(d - a).normalized() * 0.0018
    rings = [[a + normal, b + normal, c + normal, d + normal],
             [a - normal, b - normal, c - normal, d - normal]]
    into.append(lib.loft(rings, name, mat, smooth=True))


# ---------------------------------------------------------------------------------- bat
#
# A common pipistrelle: 4.5 cm body, 22 cm span. +Y forward, +Z up.
#
# The wing is a **ruled sheet**: for each position along the span, the leading-edge and
# trailing-edge points are computed and a thin solid strip is lofted between them. The
# previous version stitched separate panels between finger tips and body corners, and
# because those quads were ordered inconsistently the membrane self-intersected into a
# tangle of fins. A ruled surface cannot do that: it is one continuous skin, and the
# scalloped trailing edge is a function of the span rather than a pile of separate triangles.

def bat():
    fur = lib.material("BatFur", lib.srgb("#6b5a4c"), 0.76)
    membrane = lib.material("BatMembrane", lib.srgb("#4b3a2c"), 0.6)
    bone = lib.material("BatBone", lib.srgb("#3b2e24"), 0.55)
    parts = []

    # (y, half_width_x, half_height_z, centre_z)
    sections = [
        (-0.050, 0.007, 0.007, 0.0),
        (-0.026, 0.016, 0.015, 0.0),
        (0.000, 0.019, 0.018, 0.0),
        (0.026, 0.015, 0.014, 0.0),
        (0.044, 0.009, 0.009, 0.001),
    ]
    rings = []
    for y, rx, rz, cz in sections:
        rings.append([(math.cos(lib.TAU * i / 12) * rx, y, cz + math.sin(lib.TAU * i / 12) * rz)
                      for i in range(12)])
    parts.append(lib.loft(rings, "BatBody", fur))

    parts.append(lib.sphere((0.013, 0.013, 0.012), at=(0, 0.050, 0.004), mat=fur,
                            name="BatHead", subdiv=2))
    parts.append(lib.cone(0.0075, 0.0035, 0.011, at=(0, 0.063, 0.000),
                          rot=(math.radians(-90), 0, 0), verts=8, mat=fur, name="BatMuzzle"))
    # Ears: tall and narrow, angled out. Not big triangular fins.
    for side in (-1, 1):
        ear = lib.cone(0.0075, 0.0015, 0.020, at=(side * 0.007, 0.050, 0.018),
                       rot=(math.radians(6), math.radians(side * 14), 0), verts=8,
                       mat=fur, name="BatEar")
        ear.scale = (1.0, 0.45, 1.0)
        parts.append(ear)

    # Wings. The span runs from the shoulder out to the tip; the chord runs from the
    # leading edge back to a trailing edge whose sweep increases towards the tip.
    for side in (-1, 1):
        sgn = side
        steps = 10
        rings = []
        for i in range(steps + 1):
            u = i / steps
            # Span position, in X, with a gentle forward sweep then a back-curl at the tip.
            x = 0.018 + u * 0.145
            # Leading edge: forward at the wrist, sweeping back at the tip.
            lead_y = 0.030 + math.sin(u * 2.4) * 0.030 - u * u * 0.030
            # The membrane's trailing edge: swept back, with a scallop between the finger
            # bones - a cosine ripple whose amplitude shrinks towards the body.
            scallop = math.cos(u * math.pi * 3.0) * 0.010 * (0.25 + u)
            trail_y = lead_y - (0.070 + u * 0.035) + scallop
            # The wing sits in a shallow dihedral, rising towards the tip then curling down.
            z = 0.012 + math.sin(u * 1.9) * 0.014 - u * u * 0.010
            # Thin solid section: leading edge, trailing edge, and back, with 1.2 mm of
            # thickness so the membrane is two-sided and catches light.
            t = 0.0012
            rings.append([
                (sgn * x, lead_y, z + t),
                (sgn * x, trail_y + 0.004, z + t * 0.4),
                (sgn * x, trail_y, z),
                (sgn * x, trail_y + 0.004, z - t * 0.4),
                (sgn * x, lead_y, z - t),
            ])
        parts.append(lib.loft(rings, "BatWing", membrane, smooth=True))

        # Finger bones, drawn along the membrane so the wing has structure.
        for f in range(3):
            fu = 0.28 + f * 0.24
            pts = []
            for k in range(5):
                u = fu * (0.35 + k * 0.2)
                x = 0.018 + u * 0.145
                lead_y = 0.030 + math.sin(u * 2.4) * 0.030 - u * u * 0.030
                z = 0.012 + math.sin(u * 1.9) * 0.014 - u * u * 0.010
                pts.append((sgn * x, lead_y - 0.004, z))
            parts.append(lib.tube(pts, 0.0016, "BatFinger", bone, sides=5))
        # The arm: shoulder to wrist, thicker than the fingers.
        arm = lib.tube([(sgn * 0.018, 0.026, 0.008), (sgn * 0.070, 0.034, 0.012),
                        (sgn * 0.120, 0.038, 0.014)], 0.0032, "BatArm", bone, sides=6)
        parts.append(arm)

    # Feet, trailing.
    for side in (-1, 1):
        parts.append(lib.tube([Vector((side * 0.008, -0.044, -0.004)),
                               Vector((side * 0.010, -0.062, -0.010))], 0.0016,
                              "BatLeg", bone, sides=5))

    return lib.join(parts, "Bat")


# --------------------------------------------------------------------------------- moth
#
# A moth: furry thorax, segmented abdomen, broad fore wings with a slight sweep and camber,
# narrower hind wings, and feathered antennae. +Y forward, +Z up, 30 mm long.
#
# The wing panels are lofted across the span rather than being flat quads: a flat quad seen
# from above is a plank, and the first version read as two boards screwed to a cotton reel.

def moth():
    body_mat = lib.material("MothBody", lib.srgb("#4e4032"), 0.8)
    wing_mat = lib.material("MothWing", lib.srgb("#a89671"), 0.58)
    wing_dark = lib.material("MothWingEdge", lib.srgb("#7d6c4e"), 0.6)
    blotch = lib.material("MothBlotch", lib.srgb("#5c4b33"), 0.55)
    parts = []

    # Thorax: furred, wider than the abdomen.
    parts.append(lib.sphere((0.010, 0.012, 0.011), at=(0, 0.002, 0.002), mat=body_mat,
                            name="MothThorax", subdiv=3))
    # Abdomen: a segmented taper, each segment its own ring of spheres.
    for i in range(5):
        t = i / 4.0
        r = 0.0072 * (1.0 - t * 0.45)
        parts.append(lib.sphere((r, r * 1.15, r * 0.85),
                                at=(0, -0.008 - t * 0.020, 0.001 - t * 0.004),
                                mat=body_mat, name="MothSegment", subdiv=2))
    parts.append(lib.sphere((0.008, 0.007, 0.008), at=(0, 0.013, 0.004), mat=body_mat,
                            name="MothHead", subdiv=2))

    def wing(root, tip_dir, chord0, chord1, z0, camber, mat, name):
        """A wing as a strip lofted root to tip, with a chord and a camber."""
        steps = 8
        rings = []
        for i in range(steps + 1):
            u = i / steps
            px = root[0] + tip_dir[0] * u
            py = root[1] + tip_dir[1] * u
            chord = chord0 + (chord1 - chord0) * u
            z = z0 + math.sin(u * math.pi) * camber
            # The chord sweeps back slightly towards the tip.
            sweep = u * u * chord * 0.22
            t = 0.0007
            rings.append([
                (px, py + chord * 0.5 - sweep, z + t),
                (px, py - chord * 0.5 - sweep, z + t * 0.5),
                (px, py - chord * 0.5 - sweep, z - t * 0.5),
                (px, py + chord * 0.5 - sweep, z - t),
            ])
        return lib.loft(rings, name, mat, smooth=True)

    for side in (-1, 1):
        sgn = float(side)
        # Fore wing: broad at the root, narrowing, swept back. Root at the thorax.
        parts.append(wing((sgn * 0.005, 0.008, 0.006), (sgn * 0.030, 0.004, 0.0),
                          0.020, 0.013, 0.006, 0.0022, wing_mat, "MothForeWing"))
        # A darker margin along the leading edge.
        parts.append(wing((sgn * 0.005, 0.015, 0.0072), (sgn * 0.028, 0.006, 0.0),
                          0.004, 0.003, 0.0072, 0.0016, wing_dark, "MothForeEdge"))
        # Eyespot.
        parts.append(lib.sphere((0.0035, 0.0035, 0.0010),
                                at=(sgn * 0.017, 0.002, 0.0085), mat=blotch,
                                name="MothSpot", subdiv=2))
        # Hind wing, smaller, lower and further back.
        parts.append(wing((sgn * 0.005, -0.010, 0.004), (sgn * 0.022, -0.008, 0.0),
                          0.014, 0.009, 0.004, 0.0014, wing_mat, "MothHindWing"))
        # Antenna: a swept stalk with barbs on one side, as a moth's is.
        a0 = (sgn * 0.002, 0.017, 0.008)
        a1 = (sgn * 0.014, 0.030, 0.026)
        parts.append(lib.tube([a0, ((a0[0] + a1[0]) * 0.5, (a0[1] + a1[1]) * 0.5,
                                    (a0[2] + a1[2]) * 0.5), a1],
                              0.0007, "MothAntenna", body_mat, sides=4))
        for b in range(6):
            t = 0.15 + b * 0.13
            base = (a0[0] + (a1[0] - a0[0]) * t, a0[1] + (a1[1] - a0[1]) * t,
                    a0[2] + (a1[2] - a0[2]) * t)
            barb = (base[0] + sgn * 0.0045 * (1.0 - t), base[1] + 0.0015,
                    base[2] + 0.0035)
            parts.append(lib.tube([base, barb], 0.0004, "MothBarb", body_mat, sides=3))

    return lib.join(parts, "Moth")


# ---------------------------------------------------------------------------------- rat
#
# A brown rat: 25 cm nose to rump, 22 cm tail. +Y forward, +Z up. The tail and the ears are
# what make it a rat; a rounded blob with a long nose reads as a mouse at best.

def rat():
    fur = lib.material("RatFur", lib.srgb("#6d5f50"), 0.78)
    skin = lib.material("RatTail", lib.srgb("#8a7060"), 0.55)
    eye = lib.material("RatEye", lib.srgb("#0e0a08"), 0.15)
    parts = []

    # (y, half_width_x, half_height_z, centre_z)
    sections = [
        (-0.108, 0.006, 0.006, 0.030),
        (-0.086, 0.016, 0.015, 0.030),
        (-0.060, 0.023, 0.022, 0.030),
        (-0.026, 0.029, 0.028, 0.031),
        (0.014, 0.031, 0.031, 0.032),
        (0.052, 0.027, 0.029, 0.032),
        (0.082, 0.019, 0.021, 0.030),
    ]
    rings = []
    for y, rx, rz, cz in sections:
        rings.append([(math.cos(lib.TAU * i / 14) * rx, y, cz + math.sin(lib.TAU * i / 14) * rz)
                      for i in range(14)])
    parts.append(lib.loft(rings, "RatBody", fur))

    # Head, tapering to a pointed snout with a pale muzzle.
    parts.append(lib.sphere((0.020, 0.022, 0.019), at=(0, 0.098, 0.030), mat=fur,
                            name="RatHead", subdiv=2))
    parts.append(lib.cone(0.0125, 0.0030, 0.030, at=(0, 0.124, 0.026),
                          rot=(math.radians(-86), 0, 0), verts=10, mat=fur, name="RatSnout"))
    for side in (-1, 1):
        # Ears: flat rounded discs standing off the head, not pinched spheres.
        ear = lib.sphere((0.012, 0.004, 0.013), at=(side * 0.016, 0.092, 0.048),
                         mat=fur, name="RatEar", subdiv=2)
        parts.append(ear)
        parts.append(lib.sphere(0.0038, at=(side * 0.013, 0.108, 0.034), mat=eye,
                                name="RatEye", subdiv=2))
        for w in range(4):
            ang = math.radians(-34 + w * 22)
            base = Vector((side * 0.009, 0.130, 0.022))
            tip = base + Vector((side * 0.020 * math.cos(ang), 0.018 * math.sin(ang),
                                 0.004 * math.sin(ang) - 0.006))
            parts.append(lib.tube([base, tip], 0.0005, "RatWhisker", skin, sides=3))

    # Legs: four, with a thigh mass and a small foot with toes.
    for side in (-1, 1):
        for end, y in ((1, 0.052), (-1, -0.060)):
            hip = Vector((side * 0.024, y, 0.026))
            knee = Vector((side * 0.030, y - 0.004, 0.015))
            ankle = Vector((side * 0.030, y + 0.006, 0.003))
            parts.append(lib.tube([hip, knee, ankle], 0.0055, "RatLeg", fur, sides=6))
            parts.append(lib.sphere((0.007, 0.011, 0.0035), at=(side * 0.030, y + 0.014, 0.002),
                                    mat=skin, name="RatFoot", subdiv=2))

    # Tail: naked, tapering, roping away behind along -Y with a gentle S-curve.
    tail_pts = []
    for i in range(13):
        t = i / 12.0
        tail_pts.append(Vector((math.sin(t * 2.4) * 0.034,
                                -0.104 - t * 0.200,
                                0.030 - t * 0.026 + math.sin(t * 3.0) * 0.008)))
    parts.append(lib.tube(tail_pts, 0.0055, "RatTail", skin, sides=8))

    return lib.join(parts, "Rat")


# --------------------------------------------------------------------------------- main

def main() -> int:
    os.makedirs(OUT, exist_ok=True)
    # `radius` is the subject's characteristic size, which the studio rig scales to.
    builders = [
        ("pigeon", pigeon, 0.14),
        ("bat", bat, 0.10),
        ("moth", moth, 0.035),
        ("rat", rat, 0.10),
    ]
    only = sys.argv[-1] if sys.argv and sys.argv[-1] in {b[0] for b in builders} else None
    for name, fn, radius in builders:
        if only is not None and name != only:
            continue
        for view, (az, el) in {
            "three-quarter": (38.0, 14.0),
            "side": (90.0, 3.0),
            "top": (0.0, 84.0),
        }.items():
            lib.reset()
            obj = fn()
            lib.studio(target=(0.0, 0.0, radius * 0.55), subject_size=radius, azimuth=az,
                       elevation=el, fov=36.0, res=(760, 560), samples=36)
            lib.ground(400.0, (0.075, 0.08, 0.09))
            lib.shoot(os.path.join(OUT, f"{name}-{view}.png"))
        lib.reset()
        obj = fn()
        lib.export_glb(os.path.join(OUT, f"{name}.glb"), [obj])
        print(f"built {name}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
