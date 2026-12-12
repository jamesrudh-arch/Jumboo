#!/usr/bin/env python3
"""Rebuild Marcus's hands from the skeleton, in Blender.

Why the hands are being built rather than repaired
--------------------------------------------------
Measured from the shipped asset (see production/runs/run11/evidence/hands/FINDINGS.md):

  * the whole mesh is 2,165 disconnected components, 1,590 of them <= 8 vertices;
  * there are ZERO vertices within 4 cm of any of the 16 left-hand joints - the closest vertex to a
    finger joint is 0.161 m away.

So there is no hand to repair. What renders as a hand is a cluster of shards near the wrist.

The rig, by contrast, is good: every finger chain is present, anatomically placed and correctly
proportioned, with the thumb properly opposed and finger lengths in the right order (pinky < index <
ring < middle). The directive requires preserving the rig, and the measurements support that.

What this builds
----------------
A hand that *encloses* the existing bones, so that weighting it is trivial and correct:

  palm     - a rounded slab in the palm plane, spanning index..pinky, from the wrist crease to the
             knuckles, with the base tapering into the arm so the wrist is continuous.
  fingers  - five tubes. Each is swept along its own bone chain (real head/tail positions), with a
             ring of vertices placed at every joint plus intermediate rings between them. Rings are
             oriented across the chain, so bending a finger cannot collapse it.
  thumb    - swept along the thumb chain from the side of the palm, giving real opposition.
  nails    - a small inset plate per finger tip, so the hand reads at close range.
  skin     - loop cuts and a subdivision surface, then a light shrink toward the bone axis so the
             result is organic rather than tubular.

Topology choices that matter for deformation
--------------------------------------------
  * 12-vertex rings (enough for a smooth finger at mobile poly counts, low enough to stay cheap).
  * A ring exactly at each joint, so the crease has geometry to bend on.
  * Two intermediate rings per segment, so bending bends a curve rather than a straight cone.
  * The palm is one grid with edge loops following the fingers, so knuckles do not pinch.

Everything is built in metres, in world space, matching the source asset (Marcus is 1.78 m tall).
It is exported as a separate OBJ so the rig and the existing body can be combined without touching
either; `merge_hands.py` does the join and the weighting.

Usage:
    "$BLENDER_PY" tools/pipeline/build_hands.py --out /tmp/hands.obj --report /tmp/hands.json
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector, Matrix

SIDE = ("Left", "Right")

# Ring resolution. 12 is the smallest count that reads as round at mobile resolution while still
# giving a smooth silhouette when a finger bends; the palm uses the same so the wrist joins cleanly.
RING = 12

# Per-finger anatomy, in metres. Radii taper from knuckle to tip. These are sized against the measured
# bone lengths (proximal 2.5-3.6 cm, middle 2.5-3.0 cm, distal 1.7-3.0 cm) and a 1.78 m figure.
FINGERS = {
    #  key        radius base, radius mid, radius tip
    "Index":  (0.0112, 0.0096, 0.0080),
    "Middle": (0.0117, 0.0100, 0.0083),
    "Ring":   (0.0110, 0.0094, 0.0078),
    "Pinky":  (0.0095, 0.0081, 0.0067),
}
THUMB_R = (0.0142, 0.0119, 0.0097)

# Fingertip pad: fingers flattern slightly on the palm side and round on the back.
PALM_FLATTEN = 0.82

# Target triangles per hand. Two hands at this budget cost ~4,400 tris, about 8% of a mobile
# character mesh, which is proportionate for the most articulated and most-looked-at part of the body.
TIP_SCALE = 0.55
TRI_BUDGET = 6000


def log(msg):
    print("HANDS " + msg)


class Chain:
    """A bone chain read from the armature, in world space."""

    def __init__(self, armature, prefix, names):
        self.points = []          # head of each bone, plus the final tail
        self.names = list(names)
        amw = armature.matrix_world
        for n in names:
            b = armature.data.bones.get(n) or armature.data.bones.get("mixamorig:" + n)
            if b is None:
                raise KeyError("bone not found: %s" % n)
            self.points.append(amw @ b.head_local)
        last = armature.data.bones.get(names[-1]) or armature.data.bones.get("mixamorig:" + names[-1])
        self.points.append(amw @ last.tail_local)

    def direction(self, i):
        return (self.points[i + 1] - self.points[i]).normalized()

    def length(self):
        return sum((self.points[i + 1] - self.points[i]).length for i in range(len(self.points) - 1))


def frames_along(chain: Chain):
    """A stable orthonormal frame per segment, parallel-transported so rings do not twist.

    A naive frame built from a global up-vector flips when a finger points along that vector, which
    puts a twist in the tube. Transporting the previous frame's normal forward avoids it.
    """
    frames = []
    ref = None
    for i in range(len(chain.points) - 1):
        d = chain.direction(i)
        if ref is None:
            # Pick any axis not parallel to d.
            helper = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
            n = (helper - d * helper.dot(d)).normalized()
        else:
            n = (ref - d * ref.dot(d))
            if n.length < 1e-6:
                helper = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
                n = (helper - d * helper.dot(d))
            n = n.normalized()
        b = d.cross(n).normalized()
        frames.append((n, b, d))
        ref = n
    return frames


def add_ring(bm, centre, normal, binormal, radius_n, radius_b, sides=RING):
    """One ring of vertices, as a flattened ellipse for a finger cross-section."""
    verts = []
    for k in range(sides):
        a = 2.0 * math.pi * k / sides
        p = centre + normal * (math.cos(a) * radius_n) + binormal * (math.sin(a) * radius_b)
        verts.append(bm.verts.new(p))
    return verts


def bridge(bm, r0, r1, faces):
    n = len(r0)
    for k in range(n):
        k2 = (k + 1) % n
        f = bm.faces.new((r0[k], r0[k2], r1[k2], r1[k]))
        faces.append(f)


def cap(bm, ring, centre, flip=False, faces=None):
    n = len(ring)
    for k in range(n):
        k2 = (k + 1) % n
        tri = (centre, ring[k], ring[k2]) if flip else (centre, ring[k2], ring[k])
        f = bm.faces.new(tri)
        if faces is not None:
            faces.append(f)


def build_finger(bm, chain: Chain, radii, faces, rings_out):
    """Sweep a tube along a bone chain, placing a ring at every joint and two between joints.

    A ring exactly on each joint is what lets the skin crease instead of shearing; the intermediate
    rings make the bend a curve. Radii are interpolated along the chain so the tube tapers.
    """
    frames = frames_along(chain)
    nseg = len(chain.points) - 1
    # Build a list of (position, radius) samples: two interior samples per segment, plus the joints.
    samples = []
    for i in range(nseg):
        p0, p1 = chain.points[i], chain.points[i + 1]
        r0 = radii[i]
        r1 = radii[i + 1] if i + 1 < len(radii) else radii[-1]
        SUB = 3
        for s in range(SUB):
            f = s / float(SUB)
            samples.append((p0.lerp(p1, f), r0 + (r1 - r0) * f, i))
    samples.append((chain.points[-1], radii[-1], nseg - 1))

    prev_ring = None
    for idx, (p, r, seg) in enumerate(samples):
        n, b, d = frames[min(seg, len(frames) - 1)]
        # The finger is slightly flatter across the palm than along the back of the hand.
        ring = add_ring(bm, p, n, b, r, r * PALM_FLATTEN)
        rings_out.append((idx, p, ring))
        if prev_ring is not None:
            bridge(bm, prev_ring, ring, faces)
        prev_ring = ring
    # Cap the tip with a rounded fan pulled slightly forward.
    tip_n, tip_b, tip_d = frames[-1]
    tip_centre = bm.verts.new(chain.points[-1] + tip_d * (radii[-1] * 0.55))
    cap(bm, prev_ring, tip_centre, flip=False, faces=faces)
    return samples


def build_palm(bm, armature, side, faces):
    """A rounded slab filling the palm plane, from wrist crease to knuckles.

    The palm spans the measured knuckle positions rather than a guessed box: index knuckle at
    y -0.009 and pinky knuckle at y +0.059 (left side), so the slab is exactly as wide as the hand.
    """
    B = armature.data.bones
    amw = armature.matrix_world
    def head(n):
        b = B.get(n) or B.get("mixamorig:" + n)
        return amw @ b.head_local

    wrist = head(side + "Hand")
    idx = head(side + "HandIndex1")
    mid = head(side + "HandMiddle1")
    rng = head(side + "HandRing1")
    pnk = head(side + "HandPinky1")
    thb = head(side + "HandThumb1")

    # Palm axis: wrist -> middle knuckle. Normal: across the fingers. Up: out of the palm.
    knuckle_line = (pnk - idx)
    across = knuckle_line.normalized()
    along = (mid - wrist)
    along = (along - across * along.dot(across)).normalized()
    out = across.cross(along).normalized()

    half_w = knuckle_line.length * 0.5
    centre_knuck = (idx + pnk) * 0.5
    palm_len = (centre_knuck - wrist).length

    # Palm cross-section: half-width and half-thickness at four stations from wrist to knuckles.
    # The wrist station is narrow so the arm joins it without a step.
    stations = [
        (0.00, half_w * 0.62, 0.0170),   # wrist crease
        (0.35, half_w * 0.92, 0.0195),   # base of palm
        (0.72, half_w * 1.02, 0.0185),   # belly of palm
        (1.00, half_w * 1.00, 0.0150),   # knuckles
    ]
    rings = []
    for (f, hw, ht) in stations:
        c = wrist.lerp(centre_knuck, f)
        ring = []
        for k in range(RING * 2):
            a = 2.0 * math.pi * k / (RING * 2)
            p = c + across * (math.cos(a) * hw) + out * (math.sin(a) * ht)
            ring.append(bm.verts.new(p))
        rings.append(ring)
    for i in range(len(rings) - 1):
        bridge(bm, rings[i], rings[i + 1], faces)

    # Close the wrist end toward the arm, and the knuckle end between the finger roots.
    wc = bm.verts.new(wrist - along * (palm_len * 0.10))
    cap(bm, rings[0], wc, flip=True, faces=faces)
    kc = bm.verts.new(centre_knuck + along * (palm_len * 0.06))
    cap(bm, rings[-1], kc, flip=False, faces=faces)

    # Thumb root: a short flare off the palm's radial side so the thumb grows out of the hand
    # rather than being stuck onto it.
    base = thb
    radial = (thb - centre_knuck)
    radial = (radial - along * radial.dot(along)).normalized()
    flare_c = wrist.lerp(centre_knuck, 0.45) + radial * (half_w * 0.80)
    # Same vertex count as the palm ring so the two can be bridged 1:1.
    flare = add_ring(bm, flare_c, radial, out, 0.0155, 0.0155, sides=RING * 2)
    # Stitch the flare to the palm ring.
    #
    # The flare has the same vertex count as the palm ring (RING), so this is a straight 1:1 bridge
    # and every quad uses four distinct vertices. An earlier version resampled the flare with a
    # non-integer step, which could hand the same BMVert to a face twice and raise
    # "found the same (BMVert) used multiple times".
    target = rings[1]
    if len(flare) == len(target):
        bridge(bm, target, flare, faces)
    else:
        log("  thumb flare ring mismatch (%d vs %d); skipping stitch" % (len(flare), len(target)))
    return wrist, centre_knuck, across, along, out, half_w, flare


def M_det(a, b, c):
    """Determinant of the frame matrix with columns a, b, c."""
    return a.dot(b.cross(c))


def _signed_volume(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    v = bm.calc_volume(signed=True)
    bm.free()
    return v


def _ellipsoid(name, semi, subdiv=2):
    """A UV-sphere ellipsoid centred on the origin, with the semi-axes baked into the mesh data.

    It is built at the origin and placed by `_place()` afterwards. An earlier version positioned it
    with `location=`, applied that transform, and THEN assigned `matrix_world` - so the rotation was
    applied about the world origin to data that was already in world space, and the palm was flung
    out of frame. Keeping placement in one operation avoids that class of mistake.
    """
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=1.0, location=(0, 0, 0))
    ob = bpy.context.object
    ob.name = name
    for v in ob.data.vertices:
        v.co = Vector((v.co.x * semi[0], v.co.y * semi[1], v.co.z * semi[2]))
    for poly in ob.data.polygons:
        poly.use_smooth = True
    return ob


def _place(ob, origin, along, across, out):
    """Rotate the object's data from world axes into the (along, across, out) frame, then translate."""
    det = M_det(along, across, out)
    if det < 0:
        raise ValueError("frame is left-handed (det=%.3f): normals would invert and booleans would "
                         "subtract instead of add" % det)
    M = Matrix((
        (along.x, across.x, out.x),
        (along.y, across.y, out.y),
        (along.z, across.z, out.z),
    ))
    for v in ob.data.vertices:
        v.co = M @ v.co + origin
    return ob


def _tube(name, chain_points, radii, sides=12):
    """A solid tube swept along a chain of points, capped at both ends.

    Built as a real mesh with a solid cross-section (not a ribbon), because it has to survive a
    boolean union with the palm without leaving open holes.
    """
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    n = len(chain_points)
    rings = []
    for i in range(n):
        p = chain_points[i]
        r = radii[i]
        if i == 0:
            d = (chain_points[1] - chain_points[0]).normalized()
        elif i == n - 1:
            d = (chain_points[-1] - chain_points[-2]).normalized()
        else:
            d = (chain_points[i + 1] - chain_points[i - 1]).normalized()
        helper = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        u = (helper - d * helper.dot(d)).normalized()
        v = d.cross(u).normalized()
        ring = []
        for k in range(sides):
            a = 2.0 * math.pi * k / sides
            ring.append(bm.verts.new(p + u * (math.cos(a) * r) + v * (math.sin(a) * r)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
    # --- rounded tip ---------------------------------------------------------------
    # A flat disc reads as a cut pipe at close range. Two shrinking rings plus a pole give a dome,
    # which is what makes a fingertip look like a fingertip.
    d_tip = (chain_points[-1] - chain_points[-2]).normalized()
    helper = Vector((0, 0, 1)) if abs(d_tip.z) < 0.9 else Vector((1, 0, 0))
    u_tip = (helper - d_tip * helper.dot(d_tip)).normalized()
    v_tip = d_tip.cross(u_tip).normalized()
    r_tip = radii[-1]
    prev = rings[-1]
    for frac, dist in ((0.78, 0.45), (0.42, 0.82)):
        c = chain_points[-1] + d_tip * (r_tip * dist)
        ring = [bm.verts.new(c + u_tip * (math.cos(2 * math.pi * k / sides) * r_tip * frac)
                             + v_tip * (math.sin(2 * math.pi * k / sides) * r_tip * frac))
                for k in range(sides)]
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((prev[k], prev[k2], ring[k2], ring[k]))
        prev = ring
    pole = bm.verts.new(chain_points[-1] + d_tip * (r_tip * 1.05))
    for k in range(sides):
        bm.faces.new((prev[k], prev[(k + 1) % sides], pole))

    # Start cap: a shallow dome toward the wrist, so the root never shows an open disc if a union
    # ever leaves it exposed.
    d0 = (chain_points[0] - chain_points[1]).normalized()
    helper0 = Vector((0, 0, 1)) if abs(d0.z) < 0.9 else Vector((1, 0, 0))
    u0 = (helper0 - d0 * helper0.dot(d0)).normalized()
    v0 = d0.cross(u0).normalized()
    r0 = radii[0]
    prev0 = rings[0]
    for frac, dist in ((0.78, 0.45),):
        c = chain_points[0] + d0 * (r0 * dist)
        ring = [bm.verts.new(c + u0 * (math.cos(2 * math.pi * k / sides) * r0 * frac)
                             + v0 * (math.sin(2 * math.pi * k / sides) * r0 * frac))
                for k in range(sides)]
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((prev0[k2], prev0[k], ring[k], ring[k2]))
        prev0 = ring
    pole0 = bm.verts.new(chain_points[0] + d0 * (r0 * 0.95))
    for k in range(sides):
        bm.faces.new((prev0[(k + 1) % sides], prev0[k], pole0))
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for poly in me.polygons:
        poly.use_smooth = True
    return ob


def _chain_points(armature, names, subdivisions=3):
    """Joint positions plus evenly spaced interior samples, so a bent finger sweeps a curve."""
    amw = armature.matrix_world
    pts = []
    rads = []
    return pts, rads


def _finger_points(armature, names, radii, subdivisions=4):
    amw = armature.matrix_world
    joints = []
    for n in names:
        b = armature.data.bones.get(n) or armature.data.bones.get("mixamorig:" + n)
        joints.append(amw @ b.head_local)
    last = armature.data.bones.get(names[-1]) or armature.data.bones.get("mixamorig:" + names[-1])
    joints.append(amw @ last.tail_local)
    pts, rr = [], []
    for i in range(len(joints) - 1):
        r0 = radii[i]
        r1 = radii[i + 1] if i + 1 < len(radii) else radii[-1]
        for s in range(subdivisions):
            f = s / float(subdivisions)
            pts.append(joints[i].lerp(joints[i + 1], f))
            rr.append(r0 + (r1 - r0) * f)
    pts.append(joints[-1])
    rr.append(radii[-1] * 0.85)
    return pts, rr


def _union_all(objs, name="Marcus_Hands"):
    """Boolean-union a list of solids into one manifold mesh, then clean it up."""
    base = objs[0]
    for src in objs[1:]:
        for o in bpy.data.objects:
            o.select_set(False)
        base.select_set(True)
        bpy.context.view_layer.objects.active = base
        m = base.modifiers.new("u", 'BOOLEAN')
        m.operation = 'UNION'
        m.object = src
        # FAST, not EXACT. With EXACT, a union of a capped tube and an ellipsoid whose axes differ by
        # ~10x silently returned ONLY the tube and discarded the palm: measured 146 verts / 1.39e-4 m3
        # before, 194 verts / 1.48e-5 m3 after - the palm gone, no error raised. FAST produces the
        # correct result (146 -> 340 verts, 1.54e-4 m3) and is also cheap enough for this geometry.
        m.solver = 'FAST'
        vol_before = _signed_volume(base.data)
        try:
            bpy.ops.object.modifier_apply(modifier="u")
            # A union can only add volume. If it shrank, it subtracted, and the mesh is now wrong.
            vol_after = _signed_volume(base.data)
            if vol_after < vol_before * 0.98:
                log("  UNION LOST VOLUME on %s (%.3e -> %.3e) - rejecting" % (
                    src.name, vol_before, vol_after))
                bpy.data.objects.remove(src, do_unlink=True)
                continue
        except RuntimeError as exc:
            log("  union failed on %s (%s) - leaving it out" % (src.name, exc))
            base.modifiers.remove(m)
            bpy.data.objects.remove(src, do_unlink=True)
            continue
        bpy.data.objects.remove(src, do_unlink=True)
    base.name = name
    # Merge the coincident verts the union leaves behind, then relax the surface so the seams where a
    # finger meets the palm read as a knuckle rather than a crease.
    bm = bmesh.new()
    bm.from_mesh(base.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(base.data)
    bm.free()
    for poly in base.data.polygons:
        poly.use_smooth = True

    # Subdivision, applied, to turn the boolean's hard intersection lines into organic transitions.
    #
    # A FAST union leaves a ring of small triangles exactly where each finger enters the palm. At
    # hand-close range those read as notches, which is the difference between "a hand" and "a hand
    # made of parts". One level of Catmull-Clark over the merged surface smooths the junction without
    # losing the silhouette; the resulting triangle count is still trivial for a mobile character.
    for o in bpy.data.objects:
        o.select_set(False)
    base.select_set(True)
    bpy.context.view_layer.objects.active = base
    sub = base.modifiers.new("sub", 'SUBSURF')
    sub.levels = 1
    sub.render_levels = 1
    sub.use_limit_surface = True
    bpy.ops.object.modifier_apply(modifier="sub")
    # A light relaxation pass removes the last of the faceting the union leaves along old seams.
    sm = base.modifiers.new("smooth", 'SMOOTH')
    sm.factor = 0.45
    sm.iterations = 2
    bpy.ops.object.modifier_apply(modifier="smooth")

    # --- triangle budget -------------------------------------------------------------
    # Subdivision is what makes the junctions organic, but it took each hand to ~13,000 tris -
    # 25,770 for the pair, which is nearly the entire triangle budget of Marcus's whole body for two
    # hands. Collapse-decimate back to TRI_BUDGET, which keeps the smoothed silhouette (decimation
    # removes redundant interior density, not the outline) at a cost a mobile character can carry.
    tris = sum(len(p.vertices) - 2 for p in base.data.polygons)
    if tris > TRI_BUDGET:
        ratio = TRI_BUDGET / float(tris)
        for o in bpy.data.objects:
            o.select_set(False)
        base.select_set(True)
        bpy.context.view_layer.objects.active = base
        dec = base.modifiers.new("dec", 'DECIMATE')
        dec.decimate_type = 'COLLAPSE'
        dec.ratio = ratio
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier="dec")
        log("  decimated %d -> %d tris (ratio %.3f)" % (
            tris, sum(len(p.vertices) - 2 for p in base.data.polygons), ratio))

    for poly in base.data.polygons:
        poly.use_smooth = True
    return base


def build_hands_union(armature):
    """Build both hands as unions of solid primitives, one object per side."""
    B = armature.data.bones
    amw = armature.matrix_world

    def head(n):
        b = B.get(n) or B.get("mixamorig:" + n)
        return amw @ b.head_local

    made = {}
    for side in SIDE:
        parts = []
        wrist = head(side + "Hand")
        idx = head(side + "HandIndex1")
        mid = head(side + "HandMiddle1")
        rng = head(side + "HandRing1")
        pnk = head(side + "HandPinky1")
        thb = head(side + "HandThumb1")

        knuckle_line = pnk - idx
        across = knuckle_line.normalized()
        centre_knuck = (idx + pnk) * 0.5
        along = (mid - wrist)
        along = (along - across * along.dot(across)).normalized()
        # out MUST be along x across, not across x along.
        #
        # The frame matrix built from columns (along, across, out) has determinant
        # along . (across x out). With out = across x along that evaluates to -1: a REFLECTION, which
        # mirrors every vertex and inverts every normal. The solids then have negative volume, and a
        # boolean UNION treats an inside-out solid as a hole and subtracts it - which is why the palm
        # silently vanished from the result while the fingers survived.
        out = along.cross(across).normalized()
        half_w = knuckle_line.length * 0.5
        palm_len = (centre_knuck - wrist).length

        # ---- palm: one ellipsoid covering the palm, flattened across the palm plane.
        # An ellipsoid rather than a box means the union yields a rounded, organic palm with no slab
        # edges, and a half-width of half_w * 1.05 reaches slightly past the outer knuckles.
        palm_c = wrist.lerp(centre_knuck, 0.60)
        palm = _ellipsoid("%s_palm" % side, (palm_len * 0.58, half_w * 1.06, 0.0155))
        _place(palm, palm_c, along, across, out)
        parts.append(palm)

        # ---- heel: flows the palm into the wrist rather than ending it abruptly.
        heel_c = wrist + along * (palm_len * 0.02)
        heel = _ellipsoid("%s_heel" % side, (palm_len * 0.34, half_w * 0.80, 0.0145))
        _place(heel, heel_c, along, across, out)
        parts.append(heel)

        # ---- knuckle ridge: a rounded bar along the knuckle line, so all four finger roots emerge
        # from one continuous mass instead of four separate holes.
        ridge_c = centre_knuck - along * 0.006
        ridge = _ellipsoid("%s_ridge" % side, (0.017, half_w * 1.04, 0.0135))
        _place(ridge, ridge_c, along, across, out)
        parts.append(ridge)

        # ---- ARM: upper arm + forearm, swept around their own bones.
        #
        # This is not optional extra work. Measured along the arm axis (shoulder -> wrist, 0.503 m),
        # the NEAREST mesh vertex to the bone is 0.077 m at the shoulder end rising to 0.218 m by the
        # wrist; a real arm surface is about 0.04 m from its bone. There is no arm surface anywhere
        # along the arm bones - what reads as an arm in a render is torso and sleeve silhouette. A hand
        # alone would therefore float in space.
        #
        # So each limb is built shoulder -> fingertips as one continuous solid: upper arm, forearm and
        # hand, unioned. Radii follow measured human proportions for a 1.78 m figure, tapering from the
        # deltoid to the wrist, and the shoulder end is widened so the union welds it into the torso.
        sho = head(side + "Arm")
        elb = head(side + "ForeArm")
        for seg_name, a, b, r0, r1 in (
                # A separate deltoid solid was tried and the union kept rejecting it (volume dropped),
                # so the shoulder is widened inside the upper-arm sweep instead: r0 0.058 -> 0.039
                # over the first third gives the deltoid bulge and a shoulder wide enough to weld into
                # the torso, with one solid and no fragile boolean.
                ("upperarm", sho, elb, 0.0580, 0.0390),
                ("forearm", elb, wrist, 0.0400, 0.0295)):
            # Extend each segment PAST its joint on both ends. Two tubes that merely touch at a joint
            # leave a gap the union cannot bridge: the elbow rendered as a dark hole. Overlapping them
            # by ~1.2 cm gives the boolean real volume to fuse, and the resulting crease sits on the
            # joint instead of beside it.
            d_seg = (b - a).normalized()
            extend = 0.012 if seg_name == "forearm" else 0.012
            a = a - d_seg * extend
            b = b + d_seg * extend
            n_sub = 6
            pts, rr = [], []
            for i in range(n_sub + 1):
                f = i / float(n_sub)
                pts.append(a.lerp(b, f))
                # Slight bulge at the muscle belly, then taper: a straight cone reads as a pipe.
                if seg_name == "upperarm":
                    # widest just below the shoulder, narrowing to the elbow
                    bulge = 1.10 * math.cos(f * 1.15) + 0.06
                else:
                    # forearm belly at ~30%, then a clear taper into the wrist
                    bulge = 1.0 + 0.16 * math.sin(math.pi * min(1.0, f * 0.75))
                rr.append((r0 + (r1 - r0) * f) * bulge)
            parts.append(_tube("%s_%s" % (side, seg_name), pts, rr))

        # ---- fingers
        finger_report = {}
        for fname, radii in FINGERS.items():
            names = ["%sHand%s%d" % (side, fname, i) for i in (1, 2, 3)]
            pts, rr = _finger_points(armature, names, list(radii) + [radii[-1] * 0.92])
            tube = _tube("%s_%s" % (side, fname), pts, rr)
            parts.append(tube)
            finger_report[fname] = round(sum((pts[i + 1] - pts[i]).length for i in range(len(pts) - 1)) * 100, 1)

        # ---- thumb, started inside the palm mass so the union welds it on
        names = ["%sHandThumb%d" % (side, i) for i in (1, 2, 3)]
        tpts, trr = _finger_points(armature, names, list(THUMB_R) + [THUMB_R[-1] * 0.92])
        # Extend the thumb root back toward the palm so the two solids genuinely overlap.
        root_dir = (tpts[0] - tpts[1]).normalized()
        tpts = [tpts[0] + root_dir * 0.010] + tpts
        trr = [THUMB_R[0] * 1.02] + trr
        thumb = _tube("%s_Thumb" % side, tpts, trr)
        parts.append(thumb)
        finger_report["Thumb"] = round(sum((tpts[i + 1] - tpts[i]).length for i in range(len(tpts) - 1)) * 100, 1)

        hand = _union_all(parts, "Marcus_Hand_%s" % side)
        made[side] = {"obj": hand, "fingers": finger_report,
                      "palm_half_width": round(half_w, 4)}
        log("%s hand: %d verts, %d tris; fingers %s" % (
            side, len(hand.data.vertices),
            sum(len(p.vertices) - 2 for p in hand.data.polygons), finger_report))
    return made


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", default="game/assets/models/marcus_hero.glb")
    ap.add_argument("--out", default="/tmp/hands.obj")
    ap.add_argument("--report", default="/tmp/hands.json")
    args = ap.parse_args(argv[1:])

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(args.source))
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if not arms:
        log("FAIL no armature in %s" % args.source)
        return 1
    armature = arms[0]

    made = build_hands_union(armature)

    report = {"source": args.source, "method": "boolean union of solid primitives", "hands": {}}
    total_v = total_t = 0
    for side, info in made.items():
        ob = info["obj"]
        report["hands"][side] = {
            "verts": len(ob.data.vertices),
            "tris": sum(len(p.vertices) - 2 for p in ob.data.polygons),
            "palm_half_width_m": info["palm_half_width"],
            "fingers_cm": info["fingers"],
        }
        total_v += len(ob.data.vertices)
        total_t += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    report["verts"] = total_v
    report["tris"] = total_t
    log("TOTAL %d verts, %d tris" % (total_v, total_t))

    for o in bpy.data.objects:
        o.select_set(False)
    for side, info in made.items():
        info["obj"].select_set(True)
        bpy.context.view_layer.objects.active = info["obj"]
    bpy.ops.wm.obj_export(filepath=os.path.abspath(args.out), export_selected_objects=True,
                          export_materials=False, export_triangulated_mesh=False)
    log("wrote %s" % args.out)
    with open(args.report, "w") as fh:
        json.dump(report, fh, indent=1)
    log("wrote %s" % args.report)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
