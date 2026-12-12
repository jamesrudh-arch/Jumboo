#!/usr/bin/env python3
"""Build Marcus's body as ONE continuous branching surface using the Skin modifier.

## Why this replaces the primitive-union trunk

Unioning ellipsoids and tubes and then smoothing produced what it was: separate balls fused
together. The shoulder close-up showed two spheres stuck on the deltoid and a visible ridge where the
torso tube ended. Smoothing cannot turn assembled primitives into anatomy.

Blender's Skin modifier solves exactly this problem: it generates a single continuous quad surface
from a graph of edges with per-vertex radii, and it handles BRANCHING natively. That means the
shoulder, hip and neck transitions are produced as part of one surface rather than as junctions
between solids. Subdivision then yields a smooth, coherent body.

The graph follows Marcus's own skeleton, so proportions are his, not a generic mannequin.

## Output

`Marcus_Body` — one watertight surface: pelvis, torso, chest, neck, both arms to the wrist, and both
legs to the toe. Hands and head are attached by the caller.
"""

import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))

import bpy
import bmesh
from mathutils import Vector


def log(m):
    print(m, flush=True)


def _skin_body(armature, rings=7):
    B = armature.data.bones
    amw = armature.matrix_world

    def H(n):
        b = B.get(n) or B.get("mixamorig:" + n)
        if b is None:
            raise KeyError(f"bone {n} missing")
        return amw @ b.head_local

    def T(n):
        b = B.get(n) or B.get("mixamorig:" + n)
        return amw @ b.tail_local

    # ---- graph nodes: (key, position) and radii
    nodes = {}
    order = []

    # Skin + Subsurf + corrective smooth shrink the cage considerably, so the authored radii are
    # inflated to land on the intended girth. Measured against the baseline silhouette.
    INFLATE = 1.55

    def add(key, co, rx, ry):
        nodes[key] = (co.copy(), rx * INFLATE, ry * INFLATE)
        order.append(key)

    hips = H("Hips")
    add("hips", hips, 0.150, 0.120)
    add("pelvis_b", hips + Vector((0, 0, -0.070)), 0.140, 0.112)
    add("waist", H("Spine"), 0.142, 0.104)
    add("ribs", H("Spine1"), 0.168, 0.120)
    add("chest", H("Spine2"), 0.186, 0.132)
    add("neck_b", H("Neck"), 0.062, 0.056)
    add("neck_t", H("Head"), 0.058, 0.054)

    edges = [
        ("pelvis_b", "hips"), ("hips", "waist"), ("waist", "ribs"),
        ("ribs", "chest"), ("chest", "neck_b"), ("neck_b", "neck_t"),
    ]

    for side in ("Left", "Right"):
        sgn = 1.0 if side == "Left" else -1.0
        # Arms
        sh = H(side + "Shoulder")
        ar = H(side + "Arm")
        fa = H(side + "ForeArm")
        hd = H(side + "Hand")
        add(side + "_clav", sh, 0.080, 0.074)
        add(side + "_delt", ar, 0.070, 0.068)
        add(side + "_mid", ar.lerp(fa, 0.5), 0.055, 0.054)
        add(side + "_elbow", fa, 0.047, 0.046)
        add(side + "_fore", fa.lerp(hd, 0.45), 0.040, 0.039)
        add(side + "_wrist", hd, 0.031, 0.028)
        edges += [
            ("chest", side + "_clav"),
            (side + "_clav", side + "_delt"),
            (side + "_delt", side + "_mid"),
            (side + "_mid", side + "_elbow"),
            (side + "_elbow", side + "_fore"),
            (side + "_fore", side + "_wrist"),
        ]
        # Legs
        ul = H(side + "UpLeg")
        lg = H(side + "Leg")
        ft = H(side + "Foot")
        tb = H(side + "ToeBase")
        add(side + "_hipj", ul, 0.098, 0.096)
        add(side + "_thigh", ul.lerp(lg, 0.5), 0.084, 0.082)
        add(side + "_knee", lg, 0.062, 0.062)
        add(side + "_calf", lg.lerp(ft, 0.45), 0.058, 0.056)
        add(side + "_ankle", ft, 0.040, 0.038)
        add(side + "_mid_foot", ft.lerp(tb, 0.5), 0.044, 0.040)
        add(side + "_toe", tb, 0.038, 0.034)
        edges += [
            ("hips", side + "_hipj"),
            (side + "_hipj", side + "_thigh"),
            (side + "_thigh", side + "_knee"),
            (side + "_knee", side + "_calf"),
            (side + "_calf", side + "_ankle"),
            (side + "_ankle", side + "_mid_foot"),
            (side + "_mid_foot", side + "_toe"),
        ]

    # ---- build the edge-only mesh
    me = bpy.data.meshes.new("body_graph")
    # Record vertex indices as plain ints: BMVert references die when the bmesh is freed, and the
    # skin-vertex radii are set after that.
    idx = {}
    for i, k in enumerate(order):
        idx[k] = i
    me.from_pydata([nodes[k][0] for k in order], [(idx[a], idx[b]) for a, b in edges], [])
    me.update()
    ob = bpy.data.objects.new("Marcus_Body", me)
    bpy.context.collection.objects.link(ob)

    # ---- skin modifier with per-vertex radii
    sk = ob.modifiers.new("skin", "SKIN")
    sk.use_smooth_shade = True
    sk.branch_smoothing = 0.6
    bpy.context.view_layer.objects.active = ob
    sv = ob.data.skin_vertices[0].data
    for i in range(len(ob.data.vertices)):
        sv[i].use_root = False
    for k in order:
        i = idx[k]
        _, rx, ry = nodes[k]
        sv[i].radius = (rx, ry)
    sv[idx["hips"]].use_root = True

    bpy.ops.object.modifier_apply(modifier=sk.name)
    log(f"BODY skin applied: {len(ob.data.vertices)} verts, "
        f"{sum(len(p.vertices)-2 for p in ob.data.polygons)} tris")

    # ---- subdivision for a smooth organic surface
    ss = ob.modifiers.new("subd", "SUBSURF")
    ss.levels = 3
    ss.render_levels = 3
    bpy.ops.object.modifier_apply(modifier=ss.name)
    log(f"BODY subdivided: {len(ob.data.vertices)} verts, "
        f"{sum(len(p.vertices)-2 for p in ob.data.polygons)} tris")

    cs = ob.modifiers.new("relax", "CORRECTIVE_SMOOTH")
    cs.factor = 0.85
    cs.iterations = 12
    cs.smooth_type = "LENGTH_WEIGHTED"
    cs.use_only_smooth = True
    bpy.ops.object.modifier_apply(modifier=cs.name)
    bpy.ops.object.shade_smooth()
    return ob


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    src = args[0] if args else "production/runs/run11/baseline/marcus_hero_BASELINE_641c8ee.glb"
    out = args[1] if len(args) > 1 else "/tmp/body.obj"

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    bpy.ops.import_scene.gltf(filepath=src)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]

    body = _skin_body(arm)

    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.wm.obj_export(filepath=out, export_selected_objects=True)
    log(f"BODY wrote {out}")


if __name__ == "__main__":
    main()
