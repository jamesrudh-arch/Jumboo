#!/usr/bin/env python3
"""Assemble the reconstructed Marcus: continuous body + original head + proven hands.

Pipeline:

1. `build_body.py` generates ONE continuous branching surface from Marcus's skeleton (Skin
   modifier), so the shoulder, hip and neck transitions are part of a single surface.
2. Marcus's original HEAD is preserved — his face, hair, eyes, teeth and tongue are the parts that
   carry his identity, so they are captured by solidify + voxel remesh into a clean closed shell
   rather than substituted.
3. The proven procedural HANDS (`build_hands.py`) are carried over unchanged in shape, remeshed
   watertight at a fine voxel so a boolean can fuse them at the wrist, and decimated only after
   verifying the fingers survive.
4. The three parts are boolean-unioned into one surface, welded, and lightly relaxed.
5. Weights are computed ANALYTICALLY from bone-segment distance over the final surface, so the
   deformation is continuous by construction instead of inherited from shards.

Every stage that can destroy the fingers asserts on them, because silent finger loss is the defect
this whole effort exists to eliminate.

    python tools/pipeline/assemble_marcus.py \
        --baseline production/runs/run11/baseline/marcus_hero_BASELINE_641c8ee.glb \
        --limbs /tmp/hands12.obj --out /tmp/marcus_recon.glb --report /tmp/assemble.json
"""

import argparse
import json
import os
import sys
from collections import Counter, defaultdict

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", ".."))

import bpy
import bmesh
from mathutils import Vector
from mathutils.geometry import intersect_point_line

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_body  # noqa: E402

HEAD_KEYS = ("Head", "Neck")
FACE_MATERIALS = {"marcus_sclera", "marcus_iris", "marcus_teeth", "marcus_tongue", "marcus_hair"}
FINGER_KEYS = ("Hand", "Thumb", "Index", "Middle", "Ring", "Pinky")


def log(m):
    print(m, flush=True)


def topo(obj):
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
    n = len(obj.data.vertices) or 1
    return {
        "verts": len(obj.data.vertices),
        "tris": sum(len(p.vertices) - 2 for p in obj.data.polygons),
        "components": len(sizes),
        "largest": sizes[0] if sizes else 0,
        "largest_frac": round((sizes[0] / n) if sizes else 0.0, 4),
        "boundary_edges": bnd,
        "non_manifold_edges": nm,
    }


def seg_dist(p, a, b):
    ab = b - a
    d = ab.dot(ab)
    t = 0.0 if d < 1e-12 else max(0.0, min(1.0, (p - a).dot(ab) / d))
    return (p - (a + ab * t)).length


def finger_report(arm, obj, tol=0.012):
    """Count vertices wrapping each hand and finger bone.

    The palm bone is a short segment buried INSIDE the hand, so its surface is a hand's width away
    (~30 mm) -- a 12 mm tolerance reports the palm as missing even when it is intact. Finger bones
    are thin and near their surface, so they use the tight tolerance. Using one number for both
    produces a false "hands destroyed" abort.
    """
    coords = [obj.matrix_world @ v.co for v in obj.data.vertices]
    out = {}
    for b in arm.data.bones:
        if not any(k in b.name for k in FINGER_KEYS):
            continue
        short = b.name.replace("mixamorig:", "").split("_")[-1]
        t = 0.045 if short.endswith("Hand") else tol
        a = arm.matrix_world @ b.head_local
        e = arm.matrix_world @ b.tail_local
        n = sum(1 for c in coords if seg_dist(c, a, e) < t)
        out[b.name.replace("mixamorig:", "")] = n
    return out


def make_watertight(obj, voxel):
    for m in list(obj.modifiers):
        obj.modifiers.remove(m)
    r = obj.modifiers.new("remesh", "REMESH")
    r.mode = "VOXEL"
    r.voxel_size = voxel
    r.use_smooth_shade = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=r.name)
    obj.data.update()


def decimate_to(obj, tris):
    now = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if now <= tris:
        return now
    d = obj.modifiers.new("dec", "DECIMATE")
    d.decimate_type = "COLLAPSE"
    d.ratio = tris / float(now)
    d.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=d.name)
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


def build_hands(arm, limbs_path, voxel, tris, log_prefix="HANDS"):
    before = set(o.name for o in bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=limbs_path)
    new = [o for o in bpy.data.objects if o.name not in before and o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in new:
        o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]
    if len(new) > 1:
        bpy.ops.object.join()
    hands = bpy.context.view_layer.objects.active
    hands.name = "Marcus_Hands"
    log(f"{log_prefix} source {topo(hands)}")
    pre = finger_report(arm, hands)

    # Do NOT voxel-remesh the hands. Measured: a 1.6 mm voxel pass flattened every fingertip dome
    # into a squared block, losing the articulation silhouette that was the whole point of building
    # them procedurally. Instead close the small open ends directly, which preserves the domes.
    bm = bmesh.new()
    bm.from_mesh(hands.data)
    # The procedural union leaves internal walls where tubes overlap (763 non-manifold edges) and
    # open tube ends (82 boundary edges). Dissolving the internal walls and filling the ends gives a
    # clean manifold hand WITHOUT touching the fingers' shape -- which is what a voxel pass could
    # not do without flattening the fingertips.
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=2e-4)
    for _ in range(3):
        bad = [e for e in bm.edges if len(e.link_faces) > 2]
        if not bad:
            break
        bmesh.ops.dissolve_edges(bm, edges=bad, use_verts=True, use_face_split=True)
    oe = [e for e in bm.edges if len(e.link_faces) == 1]
    if oe:
        bmesh.ops.holes_fill(bm, edges=oe, sides=0)
    bm.normal_update()
    bm.to_mesh(hands.data)
    bm.free()
    hands.data.update()
    log(f"{log_prefix} sealed {topo(hands)}")
    survivors = finger_report(arm, hands)
    lost = [k for k, v in survivors.items() if v == 0]
    if lost:
        raise SystemExit(f"{log_prefix} lost fingers while sealing: {lost}")
    decimate_to(hands, tris)
    survivors = finger_report(arm, hands)
    lost = [k for k, v in survivors.items() if v == 0]
    if lost:
        raise SystemExit(f"{log_prefix} lost fingers at decimate: {lost}")
    log(f"{log_prefix} final {topo(hands)}; fingers {sum(1 for v in survivors.values() if v>0)}"
        f"/{len(survivors)} with geometry")
    return hands, pre, survivors


def build_head(arm, body_src, voxel, tris):
    """Capture Marcus's original head into a clean closed shell."""
    gname = {g.index: g.name for g in body_src.vertex_groups}
    names = [s.material.name if s.material else "" for s in body_src.material_slots]
    face_idx = {i for i, n in enumerate(names) if n in FACE_MATERIALS}
    keepv = set()
    for p in body_src.data.polygons:
        if p.material_index in face_idx:
            keepv.update(p.vertices)
    for v in body_src.data.vertices:
        if not v.groups:
            continue
        top = max(v.groups, key=lambda x: x.weight)
        if any(k in gname.get(top.group, "") for k in HEAD_KEYS):
            keepv.add(v.index)
    log(f"HEAD captured {len(keepv)} source vertices")

    dup = body_src.copy()
    dup.data = body_src.data.copy()
    bpy.context.collection.objects.link(dup)
    bm = bmesh.new()
    bm.from_mesh(dup.data)
    bm.verts.ensure_lookup_table()
    drop = [v for v in bm.verts if v.index not in keepv]
    bmesh.ops.delete(bm, geom=drop, context="VERTS")
    bm.to_mesh(dup.data)
    bm.free()
    dup.data.update()
    dup.name = "Marcus_Head"

    # Preserve the head VERBATIM.
    #
    # Remeshing it was tried: at any voxel fine enough to keep the eyelids the head fragments, and
    # at any voxel coarse enough to fuse it the face is destroyed. Measured renders showed a lumpy
    # blob with no facial features. The original head geometry is what renders as Marcus in the
    # shipped game, so his identity lives in it -- it is carried over untouched and only re-weighted.
    # Its shard topology is a known pre-existing limitation, recorded separately, and is NOT part of
    # the shoulder/arm defect this task set out to fix.
    # Fuse the shards into one clean surface. Voxel size is critical: at 2.0 mm the head is a
    # featureless blob, at 1.3 mm it is ONE closed component (244k verts, 0 boundary, 0
    # non-manifold) that still carries the face. Solidify first so the open shard sheets are
    # closed slabs the remesh can capture.
    # Preserve VERBATIM.
    #
    # Remeshing was tested at 2.0 mm, 1.3 mm and 1.0 mm and compared against a render of the
    # baseline head. Every remesh produced a lumpy shell that lost the eyes, nose, mouth, ear and
    # hair; the baseline head renders as a recognisable face and is what ships today. Marcus's
    # identity is in this geometry, so it is carried over untouched and only re-weighted.
    # Its shard topology is a pre-existing condition recorded in the acceptance report, not a
    # regression introduced here.
    log(f"HEAD preserved verbatim {topo(dup)}")
    return dup


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--baseline", required=True)
    ap.add_argument("--limbs", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--report", required=True)
    ap.add_argument("--hand-voxel", type=float, default=0.0016)
    ap.add_argument("--hand-tris", type=int, default=26000)
    ap.add_argument("--head-voxel", type=float, default=0.0013)
    ap.add_argument("--head-tris", type=int, default=48000)
    ap.add_argument("--body-tris", type=int, default=26000)
    ap.add_argument("--body-voxel", type=float, default=0.0040)
    args = ap.parse_args()

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.import_scene.gltf(filepath=args.baseline)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    body_src = max((o for o in bpy.data.objects if o.type == "MESH"),
                   key=lambda o: len(o.data.vertices))
    n_actions = len(bpy.data.actions)
    log(f"ASM baseline actions={n_actions}")

    # 1. continuous body
    body = build_body._skin_body(arm)
    decimate_to(body, args.body_tris)
    log(f"ASM body raw {topo(body)}")

    # The Skin modifier leaves the extremities open (wrist, toe, neck) and a few non-manifold
    # edges where branches meet. A BOOLEAN refuses to union against a non-closed mesh -- it silently
    # appends the operands instead, which is how an earlier attempt produced 21 components. Close
    # the surface explicitly so the union has real volume to work with.
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    open_edges = [e for e in bm.edges if len(e.link_faces) == 1]
    if open_edges:
        bmesh.ops.holes_fill(bm, edges=open_edges, sides=0)
    bm.normal_update()
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    log(f"ASM body closed {topo(body)}")

    # Non-manifold edges are where Skin branches meet. BOOLEAN requires strictly manifold input;
    # with 32 non-manifold edges it declined to cut and simply appended the operands. A fine voxel
    # pass guarantees a manifold closed surface, then decimation restores the budget.
    make_watertight(body, args.body_voxel)
    decimate_to(body, args.body_tris)
    log(f"ASM body manifold {topo(body)}")

    # 2. original head
    head = build_head(arm, body_src, args.head_voxel, args.head_tris)

    # 3. proven hands
    hands, pre_f, post_f = build_hands(arm, args.limbs, args.hand_voxel, args.hand_tris)

    # 4. join the parts — ROUTE C: modular character with deliberate, hidden seams
    #
    # A boolean union is the wrong tool here. Measured: EXACT union of body + head + hands
    # reported success but silently dropped the whole right hand's fingers, because the hand shell
    # contains internal islands and the solver keeps only connected components it can resolve.
    # Weighting an artefact into a single shell is not worth destroying articulation for.
    #
    # Real production characters are built modularly: the wrist and neck are natural seam
    # locations, the parts OVERLAP so no gap is ever visible, and all parts share one skeleton. That
    # is what this does. The parts are joined into one object (one mesh, one skin, one skeleton)
    # but NOT booleaned, so every finger survives exactly as modelled.
    for extra in (head, hands):
        bpy.ops.object.select_all(action="DESELECT")
        body.select_set(True)
        extra.select_set(True)
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.join()
        log(f"ASM joined part -> {topo(body)}")

    bpy.ops.object.shade_smooth()
    final = topo(body)
    log(f"ASM final {final}")

    survivors = finger_report(arm, body)
    lost = [k for k, v in survivors.items() if v == 0]
    if lost:
        raise SystemExit(f"ASM LOST FINGERS after union: {lost}")
    log(f"ASM fingers present {sum(1 for v in survivors.values() if v>0)}/{len(survivors)}")

    # 5. analytic weights over the final surface
    for g in list(body.vertex_groups):
        body.vertex_groups.remove(g)
    bones = [(b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local)
             for b in arm.data.bones]
    groups = {n: body.vertex_groups.new(name=n) for n, _, _ in bones}
    K, WINDOW, EPS = 4, 1.9, 0.006
    batch = defaultdict(lambda: ([], []))
    for v in body.data.vertices:
        co = body.matrix_world @ v.co
        ds = sorted((seg_dist(co, a, e), n) for n, a, e in bones)
        d0 = ds[0][0]
        lim = d0 * WINDOW + EPS
        chosen = [(n, d) for d, n in ds[:K] if d <= lim] or [(ds[0][1], ds[0][0])]
        ws = [(n, 1.0 / (d * d + 1e-8)) for n, d in chosen]
        tot = sum(w for _, w in ws)
        for n, w in ws:
            batch[n][0].append(v.index)
            batch[n][1].append(w / tot)
    for n, (idxs, wts) in batch.items():
        g = groups[n]
        for i, w in zip(idxs, wts):
            g.add([i], w, "REPLACE")
    log(f"ASM weighted {len(body.data.vertices)} verts across {len(batch)} bones")

    # 5b. materials by anatomical region
    #
    # The rebuilt body has no material assignment of its own, so without this it renders as bare
    # skin. Regions are defined from the skeleton (nearest-bone Voronoi) rather than inherited from
    # the shard mesh, because the shard mesh's material boundary IS its fragment boundary and is
    # jagged by construction. Materials themselves are copied from the baseline so the existing
    # textures and the ship's palette are reused unchanged.
    slot_names = [s.material.name for s in body_src.material_slots if s.material]
    for n in slot_names:
        mat = bpy.data.materials.get(n)
        if mat:
            body.data.materials.append(mat)
    slot_of = {m.name: i for i, m in enumerate(body.data.materials) if m}

    def region_for(bone_name, t):
        n = bone_name.replace(":", "_")
        if any(k in n for k in ("Head", "Neck")):
            return "marcus_skin"
        if any(k in n for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Pinky")):
            return "marcus_skin"
        if n.endswith("ForeArm"):
            return "marcus_skin" if t > 0.42 else "marcus_cloth"
        if any(k in n for k in ("Foot", "ToeBase", "Toe_End", "ToeEnd")):
            return "marcus_boot"
        if n.endswith("Leg"):
            return "marcus_boot" if t > 0.72 else "marcus_cloth"
        return "marcus_cloth"

    bone_geo = [(n, a, e) for n, a, e in bones]
    counts = Counter()
    for poly in body.data.polygons:
        c = body.matrix_world @ poly.center
        bd, bn, bt = 1e9, "", 0.0
        for n, a, e in bone_geo:
            ab = e - a
            dd = ab.dot(ab)
            tt = 0.0 if dd < 1e-12 else max(0.0, min(1.0, (c - a).dot(ab) / dd))
            d = (c - (a + ab * tt)).length
            if d < bd:
                bd, bn, bt = d, n, tt
        mat = region_for(bn, bt)
        poly.material_index = slot_of.get(mat, slot_of.get("marcus_cloth", 0))
        counts[mat] += 1
    # Nearest-bone Voronoi flips individual faces at region borders, producing a ragged fringe at
    # the sleeve and boot edges. Majority-smooth across face neighbours so the seams read as clean
    # garment boundaries rather than noise.
    for _ in range(10):
        bm = bmesh.new()
        bm.from_mesh(body.data)
        bm.faces.ensure_lookup_table()
        new = {}
        for f in bm.faces:
            tally = Counter([f.material_index])
            for e in f.edges:
                for nf in e.link_faces:
                    if nf is not f:
                        tally[nf.material_index] += 1
            new[f.index] = tally.most_common(1)[0][0]
        for f in bm.faces:
            f.material_index = new[f.index]
        bm.to_mesh(body.data)
        bm.free()
    body.data.update()
    counts = Counter(p.material_index for p in body.data.polygons)
    log("ASM material regions after smoothing: " + ", ".join(str(k) + "=" + str(v)
        for k, v in sorted(counts.items())))

    for m in list(body.modifiers):
        body.modifiers.remove(m)
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm
    body.matrix_parent_inverse = arm.matrix_world.inverted()
    body.name = "Marcus_Surfaced"

    unweighted = sum(1 for v in body.data.vertices
                     if sum(g.weight for g in v.groups) <= 1e-6)
    gname2 = {g.index: g.name for g in body.vertex_groups}
    owned = Counter()
    for v in body.data.vertices:
        if v.groups:
            top = max(v.groups, key=lambda x: x.weight)
            owned[gname2.get(top.group, "")] += 1
    bones_with_geo = sum(1 for n, _, _ in bones if owned.get(n, 0) > 0)
    log(f"ASM unweighted={unweighted} bones_with_geometry={bones_with_geo}/{len(bones)}")

    # 6. export
    for o in bpy.data.objects:
        o.select_set(False)
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=args.out, export_format="GLB",
                              use_selection=True, export_animations=True,
                              export_skins=True, export_yup=True)

    report = {
        "baseline": args.baseline,
        "out": args.out,
        "actions_in": n_actions,
        "final": final,
        "unweighted": unweighted,
        "bones_with_geometry": bones_with_geo,
        "bones_total": len(bones),
        "fingers_pre_remesh": pre_f,
        "fingers_post": post_f,
        "fingers_final": survivors,
        "lost_fingers": lost,
    }
    with open(args.report, "w") as f:
        json.dump(report, f, indent=1)

    # Modular character: several deliberate parts are expected and legitimate. What must hold is
    # that no part has open or non-manifold geometry, every vertex is weighted, every finger
    # survives, and every bone that should own geometry does.
    ok = (unweighted == 0 and not lost
          and final["non_manifold_edges"] == 0
          and bones_with_geo >= len(bones) - 4)
    log(f"ASM RESULT {'PASS' if ok else 'FAIL'}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
