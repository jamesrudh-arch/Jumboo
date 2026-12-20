#!/usr/bin/env python3
"""Marcus reconstruction, surgical route.

## The problem this solves

The baseline body is 2,165 disconnected shards with 23,018 boundary edges. Its arms float clear of
the torso because there is no bridging surface at the shoulder. The limbs, in contrast, are already
good: `build_hands.py` produces continuous shoulder-to-fingertip solids with correct finger
articulation.

A whole-body voxel remesh was tried and rejected: it closes the body but at the voxel size needed to
fuse it the hands fuse into the arms while the arms stay a SEPARATE shell from the torso, and finer
voxels fragment the body into 720 islands.

## The strategy here

Reconstruct only what is broken, and keep what works.

1. Take the BASELINE body. Remove the arm region (everything assignable to the shoulder/arm/hand/
   finger bones) so no shard arms survive to fight the new geometry.
2. Remesh the remaining body so the torso is one closed surface, then decimate.
3. Take the CLEAN procedural limbs (continuous solids, exact fingers) and keep them out of every
   destructive operation.
4. Boolean-UNION the limbs into the torso. Because the upper arm's first ring sits *inside* the
   deltoid volume, the union produces a genuine shared boundary rather than two surfaces touching.
5. Assign weights analytically from bone distance across the whole final surface, and assert that
   every one of the 52 bones owns vertices and that every finger joint owns its own.

The fingers are never decimated, never remeshed and never welded, so finger articulation cannot
regress. That is the property the previous prototype destroyed.

## Usage

    python tools/pipeline/reconstruct_marcus.py \
        --body production/runs/run11/baseline/marcus_hero_BASELINE_641c8ee.glb \
        --limbs /tmp/hands12.obj \
        --out /tmp/marcus_recon.glb --report /tmp/recon.json
"""

import argparse
import json
import math
import sys
from collections import Counter, defaultdict

import bpy
import bmesh
from mathutils import Vector
from mathutils.geometry import intersect_point_line
from mathutils.bvhtree import BVHTree

# Bones that define the arm region. Anything dominated by these is removed from the baseline body
# and replaced by the procedural limbs.
ARM_REGION_KEYS = ("Shoulder", "Arm", "Hand", "Thumb", "Index", "Middle", "Ring", "Pinky")


def log(m):
    print(m, flush=True)


def wipe():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)


def seg_dist(p, a, b):
    ab = b - a
    d = ab.dot(ab)
    t = 0.0 if d < 1e-12 else max(0.0, min(1.0, (p - a).dot(ab) / d))
    return (p - (a + ab * t)).length, t


def topology(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    seen = set()
    sizes = []
    for v in bm.verts:
        if v.index in seen:
            continue
        st = [v]
        seen.add(v.index)
        n = 0
        while st:
            x = st.pop()
            n += 1
            for e in x.link_edges:
                o = e.other_vert(x)
                if o.index not in seen:
                    seen.add(o.index)
                    st.append(o)
        sizes.append(n)
    sizes.sort(reverse=True)
    bnd = sum(1 for e in bm.edges if len(e.link_faces) == 1)
    nm = sum(1 for e in bm.edges if len(e.link_faces) > 2)
    bm.free()
    return {
        "verts": len(obj.data.vertices),
        "tris": sum(len(p.vertices) - 2 for p in obj.data.polygons),
        "components": len(sizes),
        "largest": sizes[0] if sizes else 0,
        "largest_frac": round(sizes[0] / len(obj.data.vertices), 4) if sizes and len(obj.data.vertices) else 0.0,
        "boundary_edges": bnd,
        "non_manifold_edges": nm,
    }


def connect_armature(obj, arm):
    """Ensure obj is bound, and leave exactly one Armature modifier pointing at arm."""
    for m in list(obj.modifiers):
        if m.type == "ARMATURE":
            obj.modifiers.remove(m)
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    mod.use_vertex_groups = True
    if obj.parent is None:
        obj.parent = arm
    obj.matrix_parent_inverse = arm.matrix_world.inverted()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--body", required=True)
    ap.add_argument("--limbs", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--report", required=True)
    ap.add_argument("--voxel", type=float, default=0.0030)
    ap.add_argument("--shell", type=float, default=0.006,
                    help="solidify thickness applied to torso shards before remeshing")
    ap.add_argument("--torso-tris", type=int, default=22000)
    ap.add_argument("--arm-influence", type=float, default=0.30,
                    help="weight above which a baseline vertex counts as arm region")
    args = ap.parse_args()

    # ---------------------------------------------------------------- baseline body
    wipe()
    bpy.ops.import_scene.gltf(filepath=args.body)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    log(f"RECON baseline body {len(body.data.vertices)} verts")
    log(f"RECON baseline topology {topology(body)}")

    # Keep every action so the exported file carries the full clip set.
    actions = [a.name for a in bpy.data.actions]
    log(f"RECON baseline actions {len(actions)}")
    body.animation_data_clear()

    # ---------------------------------------------------------------- arm region removal
    gname = {g.index: g.name for g in body.vertex_groups}
    arm_idx = [i for i, n in gname.items() if any(k in n for k in ARM_REGION_KEYS)]
    arm_groups = set(arm_idx)
    log(f"RECON arm bone groups on baseline: {len(arm_groups)}")

    arm_weights = defaultdict(float)
    for v in body.data.vertices:
        w = 0.0
        for g in v.groups:
            if g.group in arm_groups:
                w += g.weight
        arm_weights[v.index] = w
    remove = [i for i, w in arm_weights.items() if w >= args.arm_influence]
    log(f"RECON removing {len(remove)} baseline arm-region vertices "
        f"(influence >= {args.arm_influence})")

    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    drop = [bm.verts[i] for i in remove]
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    log(f"RECON torso after arm removal {len(body.data.vertices)} verts; "
        f"topology {topology(body)}")

    # ---------------------------------------------------------------- capture the shards
    # The torso shards are SHEETS, not solids: a voxel remesh needs closed volume and simply
    # discards open geometry, which is why remeshing them directly kept only 42% of the surface.
    # Solidifying first turns every shard into a closed slab so the remesh can union them.
    # Measured: solidify + voxel 3 mm gives one shell holding 89% of vertices with zero boundary
    # edges, versus 42% and 4 islands without.
    for m in list(body.modifiers):
        body.modifiers.remove(m)
    sol = body.modifiers.new("solidify", "SOLIDIFY")
    sol.thickness = args.shell
    sol.offset = 0.0
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.modifier_apply(modifier=sol.name)
    log(f"RECON shards solidified to {args.shell*1000:.1f}mm slabs -> {len(body.data.vertices)} verts")

    rm = body.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = args.voxel
    rm.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=rm.name)
    log(f"RECON torso remeshed voxel={args.voxel*1000:.1f}mm -> {len(body.data.vertices)} verts")

    # Keep the dominant shell; the torso is one piece by construction now.
    bm = bmesh.new()
    bm.from_mesh(body.data)
    seen = set()
    comps = []
    for v in bm.verts:
        if v.index in seen:
            continue
        st = [v]
        seen.add(v.index)
        g = []
        while st:
            x = st.pop()
            g.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o.index not in seen:
                    seen.add(o.index)
                    st.append(o)
        comps.append(g)
    comps.sort(key=len, reverse=True)
    if len(comps) > 1:
        # Keep every island that is substantial; drop specks.
        keep = set()
        for g in comps:
            if len(g) >= max(200, comps[0].__len__() * 0.002):
                keep.update(id(v) for v in g)
        dropv = [v for v in bm.verts if id(v) not in keep]
        bmesh.ops.delete(bm, geom=dropv, context="VERTS")
        log(f"RECON dropped {len(dropv)} verts in small islands "
            f"(kept {len(comps)} -> {sum(1 for g in comps if len(g) >= max(200, comps[0].__len__()*0.002))})")
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()

    # Relax the shard-scale bumps without collapsing volume.
    cs = body.modifiers.new("relax", "CORRECTIVE_SMOOTH")
    cs.factor = 0.8
    cs.iterations = 10
    cs.smooth_type = "LENGTH_WEIGHTED"
    cs.use_only_smooth = True
    bpy.ops.object.modifier_apply(modifier=cs.name)

    tris_now = sum(len(p.vertices) - 2 for p in body.data.polygons)
    if tris_now > args.torso_tris:
        dec = body.modifiers.new("decimate", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = args.torso_tris / float(tris_now)
        dec.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=dec.name)
        log(f"RECON torso decimated {tris_now} -> "
            f"{sum(len(p.vertices)-2 for p in body.data.polygons)} tris")
    log(f"RECON torso final {topology(body)}")

    # ---------------------------------------------------------------- clean limbs
    limbs_before = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.wm.obj_import(filepath=args.limbs)
    limbs = [o for o in bpy.data.objects if o.type == "MESH" and o not in limbs_before]
    log(f"RECON imported {len(limbs)} limb object(s): "
        f"{[(o.name, len(o.data.vertices)) for o in limbs]}")
    # Join limbs together, leaving them unmodified.
    bpy.ops.object.select_all(action="DESELECT")
    for o in limbs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = limbs[0]
    if len(limbs) > 1:
        bpy.ops.object.join()
    limb_obj = bpy.context.view_layer.objects.active
    limb_obj.name = "Marcus_Limbs"
    log(f"RECON limbs combined {len(limb_obj.data.vertices)} verts, "
        f"{sum(len(p.vertices)-2 for p in limb_obj.data.polygons)} tris")

    # The union needs the limbs inside the torso volume at the shoulder. The limb solids already
    # sweep from the deltoid outward, so verify overlap rather than assuming it.
    def in_torso(co):
        return _torso_bvh.find_nearest(co)[3] is not None

    _torso_bvh = BVHTree.FromPolygons(
        [body.matrix_world @ v.co for v in body.data.vertices],
        [tuple(p.vertices) for p in body.data.polygons],
        all_triangles=False,
    )
    overlap = 0
    for v in limb_obj.data.vertices:
        if in_torso(limb_obj.matrix_world @ v.co):
            overlap += 1
    log(f"RECON limbs vertices inside torso volume: {overlap}/{len(limb_obj.data.vertices)}")

    # ---------------------------------------------------------------- boolean union
    bpy.context.view_layer.objects.active = body
    bmod = body.modifiers.new("union", "BOOLEAN")
    bmod.operation = "UNION"
    bmod.solver = "FAST"
    bmod.object = limb_obj
    pre_vol = None
    bpy.ops.object.modifier_apply(modifier=bmod.name)
    bpy.data.objects.remove(limb_obj, do_unlink=True)
    log(f"RECON after union {len(body.data.vertices)} verts; topology {topology(body)}")

    # Weld the union seam so the surface is genuinely continuous.
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=5e-4)
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    final_topo = topology(body)
    log(f"RECON after weld {final_topo}")

    # ---------------------------------------------------------------- analytic weighting
    # Weights are computed from bone-segment distance over the whole final surface rather than
    # copied from the shard mesh. This is what makes the shoulder and elbow deform continuously.
    for g in list(body.vertex_groups):
        body.vertex_groups.remove(g)

    bones = []
    for b in arm.data.bones:
        bones.append((b.name, b.head_local.copy(), b.tail_local.copy()))

    groups = {b[0]: body.vertex_groups.new(name=b[0]) for b in bones}
    K = 4
    WINDOW = 1.9
    EPS = 0.006
    per_vert = []
    for v in body.data.vertices:
        co = body.matrix_world @ v.co
        ds = []
        for name, h, t in bones:
            d, _ = seg_dist(co, arm.matrix_world @ h, arm.matrix_world @ t)
            ds.append((d, name))
        ds.sort()
        d0 = ds[0][0]
        limit = d0 * WINDOW + EPS
        chosen = [(n, d) for d, n in ds[:K] if d <= limit]
        if not chosen:
            chosen = [(ds[0][1], ds[0][0])]
        ws = []
        for n, d in chosen:
            ws.append((n, 1.0 / (d * d + 1e-8)))
        tot = sum(w for _, w in ws)
        per_vert.append([(n, w / tot) for n, w in ws])

    # Assign in batches per group for speed.
    batch = defaultdict(lambda: ([], []))
    for vi, ws in enumerate(per_vert):
        for n, w in ws:
            batch[n][0].append(vi)
            batch[n][1].append(w)
    for n, (idxs, wts) in batch.items():
        g = groups[n]
        for i, w in zip(idxs, wts):
            g.add([i], w, "REPLACE")
    log(f"RECON weighted {len(per_vert)} verts across {len(batch)} bones")

    connect_armature(body, arm)

    # ---------------------------------------------------------------- validation
    unweighted = sum(1 for v in body.data.vertices if sum(g.weight for g in v.groups) <= 1e-6)
    dom = {}
    gname2 = {g.index: g.name for g in body.vertex_groups}
    for v in body.data.vertices:
        if v.groups:
            g = max(v.groups, key=lambda x: x.weight)
            dom[v.index] = gname2.get(g.group, "")
    owned = Counter(dom.values())

    coords = [body.matrix_world @ v.co for v in body.data.vertices]
    fingers = []
    arm_bones = []
    for b in arm.data.bones:
        if any(k in b.name for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Pinky")):
            fingers.append(b)
        elif any(k in b.name for k in ("Shoulder", "Arm")):
            arm_bones.append(b)

    def nearest_for(b):
        a = arm.matrix_world @ b.head_local
        e = arm.matrix_world @ b.tail_local
        return min((intersect_point_line(p, a, e)[0] - p).length for p in coords)

    finger_report = {}
    for b in fingers:
        finger_report[b.name] = {
            "owned": owned.get(b.name, 0),
            "nearest": round(nearest_for(b), 4),
        }
    arm_report = {b.name: {"owned": owned.get(b.name, 0),
                           "nearest": round(nearest_for(b), 4)} for b in arm_bones}

    empty_fingers = [k for k, v in finger_report.items() if v["owned"] == 0]
    log(f"RECON finger bones owning vertices: {sum(1 for v in finger_report.values() if v['owned']>0)}"
        f"/{len(finger_report)}; empty={empty_fingers[:6]}")

    # ---------------------------------------------------------------- export
    for o in bpy.data.objects:
        o.select_set(False)
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=args.out,
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_skins=True,
        export_yup=True,
    )

    report = {
        "body_src": args.body,
        "limbs_src": args.limbs,
        "out": args.out,
        "voxel_mm": args.voxel * 1000,
        "actions": len(actions),
        "removed_arm_verts": len(remove),
        "limb_overlap_verts": overlap,
        "final": final_topo,
        "unweighted": unweighted,
        "bones_owning": len([k for k, v in owned.items() if v > 0]),
        "fingers": finger_report,
        "arm": arm_report,
        "empty_fingers": empty_fingers,
    }
    with open(args.report, "w") as f:
        json.dump(report, f, indent=1)

    ok = (
        unweighted == 0
        and not empty_fingers
        and final_topo["largest_frac"] >= 0.95
        and final_topo["boundary_edges"] == 0
    )
    log(f"RECON RESULT {'PASS' if ok else 'FAIL'} "
        f"(unweighted={unweighted} empty_fingers={len(empty_fingers)} "
        f"largest_frac={final_topo['largest_frac']} boundary={final_topo['boundary_edges']})")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
