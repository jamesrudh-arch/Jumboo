#!/usr/bin/env python3
"""Build Marcus's torso, pelvis and legs as solids swept along his own skeleton.

## Why procedural rather than reconstructed

The baseline torso cannot be reliably repaired. Measured: 1,457 islands after arm removal, and its
arm/torso weight separation is meaningless (arm-dominated vertices sit a median 0.42 m from the
nearest torso surface). A voxel reconstruction of it closes into a shell, but the shell does not
connect to the arms, and the arms remain separate islands however fine the voxel grid.

The hands and arms already demonstrated that sweeping solids along this exact skeleton produces
correct, continuous, easily-weighted geometry. This module applies the same method to the trunk, so
the whole body has one consistent, deliberate surface and one consistent weighting model.

Marcus's identity is preserved where identity actually lives: the head. The original head geometry is
kept, repaired and joined, so the face, hair and proportions remain his.

## Output

A single object `Marcus_Trunk` containing pelvis, abdomen, chest, clavicles, trapezius, neck and both
legs, as one union of overlapping solids.
"""

import math
import os
import sys

# The bpy wheel must be imported before bmesh/bpy submodules resolve.
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))

import bpy
import bmesh
from mathutils import Vector

SIDES = ("Left", "Right")

# Radii in metres, measured against the character's own skeleton landmarks.
PELVIS_R = (0.168, 0.126)      # half-width, half-depth at the hip line
WAIST_R = (0.150, 0.112)
CHEST_R = (0.198, 0.142)
SHOULDER_SHELF_R = 0.072
NECK_R = (0.058, 0.052)
HEAD_BALL_R = 0.098

RING = 28
RADIAL_SUBDIV = 6


def log(m):
    print(m, flush=True)


def _signed_volume(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.transform(__import__("mathutils").Matrix.Identity(4))
    v = 0.0
    for f in bm.faces:
        vs = [vv.co for vv in f.verts]
        for i in range(1, len(vs) - 1):
            v += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
    bm.free()
    return v


def _ellipsoid(name, semi, subdiv=3):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=1.0)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = semi
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return ob


def _place(ob, origin, along, across, out):
    """Orient a unit-primitive object into a local frame, then move it into place."""
    from mathutils import Matrix
    m = Matrix((
        (along.x, across.x, out.x, origin.x),
        (along.y, across.y, out.y, origin.y),
        (along.z, across.z, out.z, origin.z),
        (0.0, 0.0, 0.0, 1.0),
    ))
    ob.data.transform(m)
    ob.data.update()


def _tube(name, points, radii, sides=RING, cap_ends=True):
    """Sweep a circular cross-section of varying radius along a polyline."""
    bm = bmesh.new()
    rings = []
    n = len(points)
    for i, (p, r) in enumerate(zip(points, radii)):
        if i == 0:
            t = (points[1] - points[0])
        elif i == n - 1:
            t = (points[-1] - points[-2])
        else:
            t = (points[i + 1] - points[i - 1])
        t.normalize()
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        u = t.cross(ref)
        if u.length < 1e-6:
            u = t.cross(Vector((0, 1, 0)))
        u.normalize()
        v = t.cross(u).normalized()
        ring = []
        for k in range(sides):
            a = 2.0 * math.pi * k / sides
            co = p + u * (math.cos(a) * r) + v * (math.sin(a) * r)
            ring.append(bm.verts.new(co))
        rings.append(ring)
    bm.verts.ensure_lookup_table()
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    if cap_ends:
        c0 = bm.verts.new(points[0] - (points[1] - points[0]).normalized() * radii[0] * 0.5)
        for k in range(sides):
            bm.faces.new((c0, rings[0][(k + 1) % sides], rings[0][k]))
        c1 = bm.verts.new(points[-1] + (points[-1] - points[-2]).normalized() * radii[-1] * 0.5)
        for k in range(sides):
            bm.faces.new((c1, rings[-1][k], rings[-1][(k + 1) % sides]))
    bm.normal_update()
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    return ob


def _union_all(objs, name):
    """Boolean-union a list of solids with a volume regression check."""
    main = objs[0]
    for o in objs[1:]:
        bpy.context.view_layer.objects.active = main
        m = main.modifiers.new("u", "BOOLEAN")
        m.operation = "UNION"
        m.solver = "FAST"
        m.object = o
        before = _signed_volume(main.data)
        bpy.ops.object.modifier_apply(modifier=m.name)
        after = _signed_volume(main.data)
        if after < before * 0.55:
            # A union can only grow or keep volume. A big drop means the solver discarded geometry.
            raise RuntimeError(f"UNION LOST VOLUME on {o.name}: {before:.6f} -> {after:.6f}")
        bpy.data.objects.remove(o, do_unlink=True)
    main.name = name
    return main


def build_trunk(armature):
    B = armature.data.bones
    amw = armature.matrix_world

    def head(n):
        b = B.get(n) or B.get("mixamorig:" + n)
        if b is None:
            raise KeyError(n)
        return amw @ b.head_local

    def tail(n):
        b = B.get(n) or B.get("mixamorig:" + n)
        return amw @ b.tail_local

    hips = head("Hips")
    spine = head("Spine")
    spine1 = head("Spine1")
    spine2 = head("Spine2")
    neck = head("Neck")
    headj = head("Head")
    headtop = tail("Head")

    log(f"TRUNK skeleton hips={tuple(round(v,3) for v in hips)} neck={tuple(round(v,3) for v in neck)} "
        f"head={tuple(round(v,3) for v in headj)} top={tuple(round(v,3) for v in headtop)}")

    parts = []

    # ---------------------------------------------------------------- trunk sweep
    # Sweep the torso along the spine with an elliptical cross-section so it is not a pipe:
    # wide at the hips, narrower at the waist, broad at the chest, then in to the neck.
    spine_pts = [hips, spine, spine1, spine2, neck]
    radii = [
        (PELVIS_R[0], PELVIS_R[1]),
        (WAIST_R[0], WAIST_R[1]),
        (CHEST_R[0] * 0.95, CHEST_R[1] * 0.95),
        (CHEST_R[0], CHEST_R[1]),
        (NECK_R[0] * 1.5, NECK_R[1] * 1.5),
    ]
    # Densify so the profile is smooth and the chest actually swells at the sternum.
    pts, rr_x, rr_y = [], [], []
    for i in range(len(spine_pts) - 1):
        a, b = spine_pts[i], spine_pts[i + 1]
        for k in range(RADIAL_SUBDIV):
            f = k / float(RADIAL_SUBDIV)
            pts.append(a.lerp(b, f))
            rr_x.append(radii[i][0] + (radii[i + 1][0] - radii[i][0]) * f)
            rr_y.append(radii[i][1] + (radii[i + 1][1] - radii[i][1]) * f)
    pts.append(spine_pts[-1])
    rr_x.append(radii[-1][0])
    rr_y.append(radii[-1][1])

    bm = bmesh.new()
    rings = []
    n = len(pts)
    for i in range(n):
        p = pts[i]
        if i == 0:
            t = pts[1] - pts[0]
        elif i == n - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        t.normalize()
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        u = t.cross(ref).normalized()      # sideways
        v = t.cross(u).normalized()        # front/back
        ring = []
        for k in range(RING):
            a = 2.0 * math.pi * k / RING
            co = p + u * (math.cos(a) * rr_x[i]) + v * (math.sin(a) * rr_y[i])
            ring.append(bm.verts.new(co))
        rings.append(ring)
    for i in range(n - 1):
        a, b = rings[i], rings[i + 1]
        for k in range(RING):
            k2 = (k + 1) % RING
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    # Caps: the pelvis floor and the neck top.
    c0 = bm.verts.new(pts[0] - (pts[1] - pts[0]).normalized() * 0.06)
    for k in range(RING):
        bm.faces.new((c0, rings[0][(k + 1) % RING], rings[0][k]))
    c1 = bm.verts.new(pts[-1] + (pts[-1] - pts[-2]).normalized() * 0.03)
    for k in range(RING):
        bm.faces.new((c1, rings[-1][k], rings[-1][(k + 1) % RING]))
    bm.normal_update()
    me = bpy.data.meshes.new("trunk")
    bm.to_mesh(me)
    bm.free()
    trunk = bpy.data.objects.new("trunk", me)
    bpy.context.collection.objects.link(trunk)
    parts.append(trunk)

    # ---------------------------------------------------------------- pelvis mass
    pel = _ellipsoid("pelvis", (PELVIS_R[0] * 1.06, PELVIS_R[1] * 1.05, 0.105), 3)
    _place(pel, hips + Vector((0, 0, -0.01)), Vector((0, 0, 1)), Vector((1, 0, 0)), Vector((0, 1, 0)))
    parts.append(pel)

    # ---------------------------------------------------------------- shoulder shelf + traps
    for side in SIDES:
        sho = head(side + "Shoulder")
        arm = head(side + "Arm")
        sgn = 1.0 if side == "Left" else -1.0

        # Deltoid / shoulder shelf: a ball centred slightly inboard of the arm joint so it
        # definitely overlaps both the chest and the upper arm solid.
        ctr = arm + (sho - arm) * 0.55 + Vector((0, 0, 0.012))
        sh = _ellipsoid(f"{side}_shelf", (0.076, 0.070, 0.078), 3)
        _place(sh, ctr, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        parts.append(sh)

        # Clavicle: a tapered tube from the sternum to the shoulder so the chest and the shoulder
        # shelf have real volume between them instead of an air gap.
        mid_sternum = Vector((0.018 * sgn, spine2.y - 0.028, spine2.z + 0.030))
        clav_in = mid_sternum
        clav_out = arm.lerp(sho, 0.35) + Vector((0, 0, 0.020))
        cp, cr = [], []
        steps = 8
        for i in range(steps + 1):
            f = i / float(steps)
            cp.append(clav_in.lerp(clav_out, f))
            cr.append(0.048 - 0.016 * f + 0.010 * math.sin(math.pi * f))
        parts.append(_tube(f"{side}_clavicle", cp, cr, sides=16))

        # Trapezius: neck to shoulder, keeps the neck from reading as a stack of cylinders.
        tr_in = Vector((0.020 * sgn, neck.y + 0.010, neck.z - 0.010))
        tr_out = arm + Vector((-0.020 * sgn, 0.010, 0.030))
        tp, tr_r = [], []
        for i in range(7):
            f = i / 6.0
            tp.append(tr_in.lerp(tr_out, f))
            tr_r.append(0.052 - 0.020 * f + 0.012 * math.sin(math.pi * f))
        parts.append(_tube(f"{side}_trap", tp, tr_r, sides=14))

    # ---------------------------------------------------------------- neck
    np_, nr = [], []
    for i in range(6):
        f = i / 5.0
        np_.append(neck.lerp(headj, f) + Vector((0, 0.004 * (1 - f), 0)))
        nr.append(NECK_R[0] * (1.0 - 0.10 * f))
    parts.append(_tube("neck", np_, nr, sides=16))

    # ---------------------------------------------------------------- legs
    for side in SIDES:
        upleg = head(side + "UpLeg")
        leg = head(side + "Leg")
        foot = head(side + "Foot")
        toe = head(side + "ToeBase")

        thigh_pts, thigh_r = [], []
        steps = 10
        for i in range(steps + 1):
            f = i / float(steps)
            thigh_pts.append(upleg.lerp(leg, f))
            # Thick at the hip, tapering to the knee, with a quad belly.
            thigh_r.append(0.098 - 0.030 * f + 0.010 * math.sin(math.pi * min(1.0, f * 1.15)))
        parts.append(_tube(f"{side}_thigh", thigh_pts, thigh_r, sides=18))

        shin_pts, shin_r = [], []
        for i in range(steps + 1):
            f = i / float(steps)
            shin_pts.append(leg.lerp(foot, f))
            # Calf belly high, then a clear taper to the ankle.
            shin_r.append(0.072 - 0.030 * f + 0.016 * math.sin(math.pi * min(1.0, f * 1.6)))
        parts.append(_tube(f"{side}_shin", shin_pts, shin_r, sides=18))

        # Foot: a wedge from the ankle to the toe base.
        fp, fr = [], []
        for i in range(7):
            f = i / 6.0
            fp.append(foot.lerp(toe, f) + Vector((0, 0, -0.030 * f)))
            fr.append(0.048 - 0.014 * f)
        parts.append(_tube(f"{side}_foot", fp, fr, sides=14))

        # Knee ball so thigh and shin fuse cleanly instead of leaving a crease.
        kn = _ellipsoid(f"{side}_knee", (0.066, 0.068, 0.066), 3)
        _place(kn, leg, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        parts.append(kn)

        # Hip ball to fuse the thigh into the pelvis.
        hp = _ellipsoid(f"{side}_hipball", (0.098, 0.098, 0.098), 3)
        _place(hp, upleg, Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        parts.append(hp)

    log(f"TRUNK union of {len(parts)} solids")
    trunk = _union_all(parts, "Marcus_Trunk")

    # The union of low-poly solids is faceted. Subdivide, then relax so the facets blend into
    # continuous anatomy instead of reading as assembled parts.
    bpy.context.view_layer.objects.active = trunk
    ss = trunk.modifiers.new("subd", "SUBSURF")
    ss.levels = 2
    ss.render_levels = 2
    bpy.ops.object.modifier_apply(modifier=ss.name)
    cs = trunk.modifiers.new("relax", "CORRECTIVE_SMOOTH")
    cs.factor = 0.9
    cs.iterations = 18
    cs.smooth_type = "LENGTH_WEIGHTED"
    cs.use_only_smooth = True
    bpy.ops.object.modifier_apply(modifier=cs.name)
    bpy.ops.object.shade_smooth()

    log(f"TRUNK result {len(trunk.data.vertices)} verts, "
        f"{sum(len(p.vertices)-2 for p in trunk.data.polygons)} tris")
    return trunk


if __name__ == "__main__":
    import sys
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    src = args[0] if args else "production/runs/run11/baseline/marcus_hero_BASELINE_641c8ee.glb"
    out = args[1] if len(args) > 1 else "/tmp/trunk.obj"
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.import_scene.gltf(filepath=src)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    t = build_trunk(arm)
    bpy.ops.object.select_all(action="DESELECT")
    t.select_set(True)
    bpy.context.view_layer.objects.active = t
    bpy.ops.wm.obj_export(filepath=out, export_selected_objects=True)
    log(f"TRUNK wrote {out}")
