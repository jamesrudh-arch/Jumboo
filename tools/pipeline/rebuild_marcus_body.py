#!/usr/bin/env python3
"""Rebuild Marcus's body as one continuous, properly connected skinned surface.

## Why this exists

The shipped Marcus mesh is not a body. Measured: 27,505 vertices spread over **2,165 disconnected
components**, 1,590 of them 8 vertices or fewer, with **23,018 boundary edges**. The largest single
component is 789 vertices -- under 3% of the mesh. What reads as a torso at gameplay distance is a
shell of overlapping shards.

That is why the arms could never be attached properly. The earlier limb rebuild produced correct
geometry and correct weights (verified: 0 pre-existing weights changed, 0 empty finger joints,
nearest-bone distance 0.0014-0.0612 m) and still looked wrong in close-up, because a limb welded to
**shards** has nothing continuous to weld to. The measured consequence in the shoulder close-up: the
arm floats clear of the torso with a visible gap.

So this stage reconstructs the body itself:

1. Take the merged GLB (body + rebuilt limbs) as the *shape source*.
2. Voxel-remesh the skin/cloth/boot/hair shell into a single watertight surface. Voxel remesh
   unions overlapping shards into one solid, which is exactly the operation the mesh needed.
3. Decimate to a production triangle budget, preserving the silhouette and the fingers.
4. Transfer UVs, material assignment and **vertex weights** from the original mesh by nearest
   surface point, so the existing rig and all 46 clips keep working unchanged.
5. Keep the eyes, teeth and tongue as their own parts -- those are legitimately separate surfaces.

Weight transfer by nearest point is what fixes the deformation: weights become continuous across
the shoulder and elbow because they are sampled from a continuous surface, instead of being
per-vertex assignments inherited from shards.

## Usage

    python tools/pipeline/rebuild_marcus_body.py \
        --src /tmp/m2.glb --out /tmp/marcus_body.glb --report /tmp/body_report.json

Emit `BODY REBUILD RESULT PASS|FAIL` on the last line.
"""

import argparse
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# Materials that belong to the body shell and get remeshed into one surface.
SHELL_MATERIALS = {"marcus_skin", "marcus_cloth", "marcus_boot", "marcus_hair"}
# Passed through untouched: genuinely separate surfaces, not shards of the body.
DETAIL_MATERIALS = {"marcus_sclera", "marcus_iris", "marcus_teeth", "marcus_tongue"}

VOCEL_DEFAULT = 0.0035
TRI_BUDGET_DEFAULT = 60000


def log(msg):
    print(msg, flush=True)


def wipe():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)


def component_count(mesh):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    seen = set()
    comps = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack = [v]
        seen.add(v.index)
        n = 0
        while stack:
            x = stack.pop()
            n += 1
            for e in x.link_edges:
                o = e.other_vert(x)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        comps.append(n)
    boundary = sum(1 for e in bm.edges if len(e.link_faces) == 1)
    nonman = sum(1 for e in bm.edges if len(e.link_faces) > 2)
    bm.free()
    comps.sort(reverse=True)
    return {
        "components": len(comps),
        "largest": comps[0] if comps else 0,
        "top5": comps[:5],
        "boundary_edges": boundary,
        "non_manifold_edges": nonman,
    }


def split_by_material(obj, keep_names):
    """Return a new object holding only faces whose material is in keep_names."""
    names = [s.material.name if s.material else "" for s in obj.material_slots]
    keep_idx = {i for i, n in enumerate(names) if n in keep_names}
    dup = obj.copy()
    dup.data = obj.data.copy()
    bpy.context.collection.objects.link(dup)
    bm = bmesh.new()
    bm.from_mesh(dup.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(
        bm, geom=[f for f in bm.faces if f.material_index not in keep_idx], context="FACES"
    )
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(dup.data)
    bm.free()
    dup.data.update()
    return dup


def assign_materials_by_region(arm, dst_obj):
    """Assign materials by ANATOMICAL REGION, using the skeleton as the partition.

    Inheriting the source's material assignment cannot give a clean boundary: the source's
    boundary IS the boundary between fragments, so it is jagged by construction and smoothing it
    only relocates the jaggedness.

    Instead each face is assigned to its NEAREST BONE -- the natural Voronoi segmentation a
    skinning solver uses -- and each bone maps to a garment region. Boundaries therefore fall on
    the anatomical bisectors (ankle, wrist, sleeve edge) and are clean and repeatable.
    """
    slot_of = {s.material.name: i for i, s in enumerate(dst_obj.material_slots) if s.material}

    def seg_dist(p, a, b):
        ab = b - a
        denom = ab.dot(ab)
        t = 0.0 if denom < 1e-12 else max(0.0, min(1.0, (p - a).dot(ab) / denom))
        return (p - (a + ab * t)).length, t

    bones = []
    for b in arm.data.bones:
        bones.append((b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local))

    # Sleeve ends partway down the forearm; boots start at the ankle.
    SLEEVE_T = 0.45
    BOOT_SHIN_T = 0.80

    def material_for(bone_name, t):
        n = bone_name.replace(":", "_")
        if any(k in n for k in ("Head", "Neck")):
            return "marcus_skin"
        # Test the full name: "mixamorig_LeftHandIndex1" does not start with "Hand".
        if any(k in n for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Pinky")):
            return "marcus_skin"
        if n.endswith("ForeArm"):
            return "marcus_skin" if t > SLEEVE_T else "marcus_cloth"
        if any(k in n for k in ("Foot", "ToeBase", "Toe_End", "ToeEnd")):
            return "marcus_boot"
        if n.endswith("Leg"):
            return "marcus_boot" if t > BOOT_SHIN_T else "marcus_cloth"
        return "marcus_cloth"

    bm = bmesh.new()
    bm.from_mesh(dst_obj.data)
    bm.faces.ensure_lookup_table()
    counts = {}
    for f in bm.faces:
        co = dst_obj.matrix_world @ f.calc_center_median()
        best_d = 1e9
        best_name = ""
        best_t = 0.0
        for name, a, b in bones:
            d, t = seg_dist(co, a, b)
            if d < best_d:
                best_d, best_name, best_t = d, name, t
        mat = material_for(best_name, best_t)
        f.material_index = slot_of.get(mat, slot_of.get("marcus_cloth", 1))
        counts[mat] = counts.get(mat, 0) + 1
    bm.to_mesh(dst_obj.data)
    bm.free()
    dst_obj.data.update()
    log("BODY material regions: " + ", ".join(f"{k}={v}" for k, v in sorted(counts.items())))


def transfer_uvs(src_obj, dst_obj):
    """Copy UVs from the source surface to the remeshed surface."""
    mod = dst_obj.modifiers.new("uv_transfer", "DATA_TRANSFER")
    mod.object = src_obj
    mod.use_loop_data = True
    mod.data_types_loops = {"UV"}
    mod.loop_mapping = "POLYINTERP_NEAREST"
    bpy.context.view_layer.objects.active = dst_obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def transfer_weights(src_obj, dst_obj):
    """Resample every vertex group from the source surface by nearest point.

    This is the step that makes the deformation continuous: the weights follow from a continuous
    surface instead of being inherited shard-by-shard, so the shoulder and elbow bend smoothly.
    """
    mod = dst_obj.modifiers.new("weight_transfer", "DATA_TRANSFER")
    mod.object = src_obj
    mod.use_vert_data = True
    mod.data_types_verts = {"VGROUP_WEIGHTS"}
    # NEAREST, not POLYINTERP_NEAREST. Interpolated mapping averages the corner weights of the
    # nearest polygon, and on a thin finger that averaging blends each finger's bone weight away
    # into Hand -- measured result: every finger joint dropped to 0 dominant vertices and the
    # fingers stopped curling. Copying the single nearest source vertex preserves the per-finger
    # assignment exactly.
    mod.vert_mapping = "NEAREST"
    mod.layers_vgroup_select_src = "ALL"
    mod.layers_vgroup_select_dst = "NAME"
    # The transfer needs data layers on both sides to write into existing groups by name.
    bpy.ops.object.modifier_apply(modifier=mod.name)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="merged GLB (body + rebuilt limbs)")
    ap.add_argument("--out", required=True)
    ap.add_argument("--report", required=True)
    ap.add_argument("--voxel", type=float, default=VOCEL_DEFAULT)
    ap.add_argument("--tris", type=int, default=TRI_BUDGET_DEFAULT)
    args = ap.parse_args()

    wipe()
    bpy.ops.import_scene.gltf(filepath=args.src)
    arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
    body = max(
        (o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices)
    )
    src_verts = len(body.data.vertices)
    src_topo = component_count(body.data)
    log(f"BODY source verts={src_verts} components={src_topo['components']} "
        f"largest={src_topo['largest']} boundary={src_topo['boundary_edges']}")

    # --- Split the body shell from the legitimate detail parts -------------------------------
    shell = split_by_material(body, SHELL_MATERIALS)
    detail = split_by_material(body, DETAIL_MATERIALS)
    log(f"BODY split shell={len(shell.data.vertices)}v detail={len(detail.data.vertices)}v")

    # --- Remesh the shell into one watertight surface ---------------------------------------
    # Remove EVERY modifier before doing geometry work, including the Armature.
    #
    # Applying a modifier that is not first in the stack forces Blender to evaluate the ones above
    # it first and bake their result -- so "apply decimate" with an Armature above it baked a
    # POSED deformation into the mesh. Measured consequence: after separation and rejoin, the
    # hands sat 0.0747 m from the finger bone instead of ~0.005 m. The Armature modifier is
    # re-created at the end; that is also what makes the glTF exporter treat the mesh as skinned,
    # so it must exist at export time.
    for m in list(shell.modifiers):
        shell.modifiers.remove(m)
    for m in list(detail.modifiers):
        detail.modifiers.remove(m)
    rm = shell.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = args.voxel
    rm.use_smooth_shade = True
    bpy.context.view_layer.objects.active = shell
    bpy.ops.object.modifier_apply(modifier=rm.name)
    rem_topo = component_count(shell.data)
    log(f"BODY remeshed voxel={args.voxel*1000:.1f}mm verts={len(shell.data.vertices)} "
        f"components={rem_topo['components']} largest={rem_topo['largest']} "
        f"boundary={rem_topo['boundary_edges']}")

    # Drop any stray islands the remesh left behind (specks, detached bits).
    bm = bmesh.new()
    bm.from_mesh(shell.data)
    seen = set()
    comps = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack = [v]
        seen.add(v.index)
        group = []
        while stack:
            x = stack.pop()
            group.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        comps.append(group)
    comps.sort(key=len, reverse=True)
    if len(comps) > 1:
        keep = set(id(v) for v in comps[0])
        drop = [v for v in bm.verts if id(v) not in keep]
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        log(f"BODY dropped {len(drop)} verts in {len(comps)-1} stray islands")
    bm.to_mesh(shell.data)
    bm.free()
    shell.data.update()

    # --- Decimate to budget, protecting the hands -------------------------------------------
    # The remesh emits quads, so the polygon count is ~half the triangle count. Budget in
    # triangles or the result overshoots by 2x.
    #
    # The hands MUST be excluded from decimation. A collapse decimate distributed over the whole
    # body at this budget removes the fingers completely: measured 0 vertices within 12 mm of any
    # hand or finger bone, i.e. the hands vanished, and with them all finger articulation. So a
    # protect group is written for every vertex within reach of a hand or finger bone and the
    # decimate ratio is scaled by it.
    tris_now = sum(len(p.vertices) - 2 for p in shell.data.polygons)
    hand_obj = None
    if tris_now > args.tris:
        from mathutils.geometry import intersect_point_line as _ipl

        # A collapse decimate cannot be trusted to leave a small region intact: its vertex-group
        # weighting only biases collapse cost, and at an 87% reduction the fingers are still
        # removed (measured: all 32 hand/finger bones left with zero vertices). So the hands are
        # SEPARATED into their own object, which makes it structurally impossible for the
        # decimation to touch them, and welded back afterwards.
        hand_bones = []
        for b in arm.data.bones:
            # Substring test on the FULL name. split("_")[-1] of "mixamorig:LeftHandIndex1" is
            # "LeftHandIndex1", which does not start with "Hand" -- a startswith test finds
            # nothing and the protection silently protects zero vertices.
            if any(k in b.name for k in ("Hand", "Thumb", "Index", "Middle", "Ring", "Pinky")):
                hand_bones.append((arm.matrix_world @ b.head_local,
                                   arm.matrix_world @ b.tail_local))

        def near_hand(co):
            return any((_ipl(co, a, e)[0] - co).length < 0.055 for a, e in hand_bones)

        hand_idx = [v.index for v in shell.data.vertices
                    if near_hand(shell.matrix_world @ v.co)]
        _b0 = arm.data.bones["mixamorig:LeftHandIndex1"]
        _a0 = arm.matrix_world @ _b0.head_local
        _e0 = arm.matrix_world @ _b0.tail_local
        _mind = sorted((_ipl(shell.matrix_world @ v.co, _a0, _e0)[0]
                        - (shell.matrix_world @ v.co)).length for v in shell.data.vertices)[:2]
        log(f"BODY DEBUG pre-sep verts={len(shell.data.vertices)} "
            f"min_dist_to_Index1={[round(x,4) for x in _mind]} "
            f"mw={tuple(round(x,3) for x in shell.matrix_world.translation)} "
            f"parent={shell.parent.name if shell.parent else None}")
        log(f"BODY separating {len(hand_idx)} hand vertices before decimation")

        bpy.ops.object.select_all(action="DESELECT")
        shell.select_set(True)
        bpy.context.view_layer.objects.active = shell
        # Set the selection in OBJECT mode and then enter edit mode. Calling
        # bpy.ops.mesh.select_mode() after selecting RESETS the selection, which silently
        # separated the wrong region -- the hands never left the body and the "protected" object
        # contained unrelated geometry.
        bpy.ops.object.mode_set(mode="OBJECT")
        for v in shell.data.vertices:
            v.select = False
        for i in hand_idx:
            shell.data.vertices[i].select = True
        shell.data.update()
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.separate(type="SELECTED")
        bpy.ops.object.mode_set(mode="OBJECT")
        hand_obj = next(o for o in bpy.context.selected_objects if o is not shell)
        log(f"BODY hands separated: {len(hand_obj.data.vertices)} verts, "
            f"{len(shell.data.vertices)} body verts remain")

        rest_tris = sum(len(p.vertices) - 2 for p in shell.data.polygons)
        hand_tris = sum(len(p.vertices) - 2 for p in hand_obj.data.polygons)
        target_rest = max(2000, args.tris - hand_tris)
        ratio = min(1.0, target_rest / float(rest_tris))
        dec = shell.modifiers.new("decimate", "DECIMATE")
        dec.decimate_type = "COLLAPSE"
        dec.ratio = ratio
        dec.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = shell
        bpy.ops.object.modifier_apply(modifier=dec.name)
        after = sum(len(p.vertices) - 2 for p in shell.data.polygons)
        log(f"BODY decimated body {rest_tris} -> {after} tris (ratio {ratio:.3f}); "
            f"hands kept intact at {hand_tris} tris")

        _b = arm.data.bones["mixamorig:LeftHandIndex1"]
        _a = arm.matrix_world @ _b.head_local
        _e = arm.matrix_world @ _b.tail_local
        _hd = sorted((_ipl(shell.matrix_world @ v.co, _a, _e)[0] - (shell.matrix_world @ v.co)).length
                     for v in hand_obj.data.vertices)[:2]
        log(f"BODY DEBUG hand_obj mw={tuple(round(x,3) for x in hand_obj.matrix_world.translation)} "
            f"nearest={[round(x,4) for x in _hd]}")

        # Weld the hands back into the body and close the seam.
        bpy.ops.object.select_all(action="DESELECT")
        shell.select_set(True)
        hand_obj.select_set(True)
        bpy.context.view_layer.objects.active = shell
        bpy.ops.object.join()
        bm = bmesh.new()
        bm.from_mesh(shell.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bm.to_mesh(shell.data)
        bm.free()
        shell.data.update()
        _jd = sorted((_ipl(shell.matrix_world @ v.co, _a, _e)[0] - (shell.matrix_world @ v.co)).length
                     for v in shell.data.vertices)[:2]
        log(f"BODY DEBUG after join nearest={[round(x,4) for x in _jd]} "
            f"verts={len(shell.data.vertices)}")

        # Prove the hands survived. Silent finger loss is the defect this stage exists to fix,
        # so it is asserted rather than eyeballed.
        co_list = [shell.matrix_world @ v.co for v in shell.data.vertices]
        _b = arm.data.bones["mixamorig:LeftHandIndex1"]
        _a = arm.matrix_world @ _b.head_local
        _e = arm.matrix_world @ _b.tail_local
        _d = sorted((_ipl(c, _a, _e)[0] - c).length for c in co_list)[:5]
        log(f"BODY DEBUG verts={len(co_list)} shell_mw_scale={shell.matrix_world.to_scale()} "
            f"nearest5_to_LeftHandIndex1={[round(x,4) for x in _d]} bone_head={_a}")
        lost = []
        for b in arm.data.bones:
            if not any(k in b.name for k in
                       ("Hand", "Thumb", "Index", "Middle", "Ring", "Pinky")):
                continue
            a = arm.matrix_world @ b.head_local
            e = arm.matrix_world @ b.tail_local
            n = sum(1 for c in co_list if (_ipl(c, a, e)[0] - c).length < 0.012)
            if n == 0:
                lost.append(b.name.replace("mixamorig:", ""))
        if lost:
            log(f"BODY HANDS LOST: {lost}")
            raise SystemExit("decimation destroyed the hands - refusing to export")
        log("BODY hands verified present after decimation")

    # --- Relax the surface ---------------------------------------------------------------
    # The remesh faithfully reproduces the shard geometry, which includes every 2-5 mm bump where
    # the original shells overlapped. A light Laplacian relax removes those bumps while preserving
    # the overall form, so the result reads as anatomy rather than as fused debris.
    # Corrective smooth rather than plain Laplacian: it removes the shard-scale bumps while
    # holding volume, so limbs do not thin out the way plain smoothing makes them.
    for _ in range(2):
        cs = shell.modifiers.new("relax", "CORRECTIVE_SMOOTH")
        cs.factor = 0.85
        cs.iterations = 14
        cs.smooth_type = "LENGTH_WEIGHTED"
        cs.use_only_smooth = True
        bpy.context.view_layer.objects.active = shell
        bpy.ops.object.modifier_apply(modifier=cs.name)
    log(f"BODY relaxed surface ({len(shell.data.vertices)} verts)")

    # --- Resample materials, UVs and weights from the original -----------------------------
    assign_materials_by_region(arm, shell)
    transfer_uvs(body, shell)
    transfer_weights(body, shell)
    log("BODY transferred material indices, UVs and vertex weights")

    # Continuity is a property of the body shell. The eyes, teeth and tongue are separate
    # surfaces by design and legitimately have open edges, so measure BEFORE reuniting them.
    shell_topo = component_count(shell.data)
    shell_verts = len(shell.data.vertices)
    log(f"BODY shell verts={shell_verts} tris={len(shell.data.polygons)} "
        f"components={shell_topo['components']} largest={shell_topo['largest']} "
        f"boundary={shell_topo['boundary_edges']} nonman={shell_topo['non_manifold_edges']}")

    # --- Reunite the detail parts ----------------------------------------------------------
    # The eyes, teeth, tongue and hair are separate surfaces by design, but they arrive just as
    # fragmented as the body (the sclera alone is 57 shells of ~30 verts). Each is remeshed at a
    # fine voxel so it becomes a clean closed shell, then given back its weights.
    if len(detail.data.polygons) > 0:
        d_before = component_count(detail.data)
        for m in list(detail.modifiers):
            detail.modifiers.remove(m)
        drm = detail.modifiers.new("remesh", "REMESH")
        drm.mode = "VOXEL"
        # Fine enough to keep eyelids and teeth apart, coarse enough to weld the fragments.
        drm.voxel_size = args.voxel * 0.45
        drm.use_smooth_shade = True
        bpy.context.view_layer.objects.active = detail
        bpy.ops.object.modifier_apply(modifier=drm.name)
        detail.data.update()
        transfer_uvs(body, detail)
        transfer_weights(body, detail)
        d_after = component_count(detail.data)
        log(f"BODY detail remeshed components {d_before['components']} -> {d_after['components']} "
            f"verts={len(detail.data.vertices)} boundary={d_after['boundary_edges']}")
    else:
        log("BODY detail parts empty - skipped")

    for o in bpy.data.objects:
        o.select_set(False)
    shell.select_set(True)
    detail.select_set(True)
    bpy.context.view_layer.objects.active = shell
    bpy.ops.object.join()

    final = shell
    bpy.data.objects.remove(body, do_unlink=True)
    final.name = "Marcus_Surfaced"

    # Guarantee the armature binding is intact and points at this armature.
    amod = None
    for m in final.modifiers:
        if m.type == "ARMATURE":
            amod = m
            break
    if amod is None:
        amod = final.modifiers.new("Armature", "ARMATURE")
        log("BODY re-added missing Armature modifier")
    amod.object = arm
    amod.use_vertex_groups = True
    if final.parent is None:
        final.parent = arm
        final.matrix_parent_inverse = arm.matrix_world.inverted()

    fin_topo = component_count(final.data)
    unweighted = 0
    for v in final.data.vertices:
        if sum(g.weight for g in v.groups) <= 1e-6:
            unweighted += 1
    log(f"BODY final verts={len(final.data.vertices)} tris={len(final.data.polygons)} "
        f"components={fin_topo['components']} largest={fin_topo['largest']} "
        f"boundary={fin_topo['boundary_edges']} unweighted={unweighted}")

    # --- Export ----------------------------------------------------------------------------
    for o in bpy.data.objects:
        o.select_set(False)
    final.select_set(True)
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
        "src": args.src,
        "out": args.out,
        "voxel_mm": args.voxel * 1000,
        "source": {"verts": src_verts, "topology": src_topo},
        "remeshed": rem_topo,
        "shell": {"verts": shell_verts, "topology": shell_topo},
        "final": {
            "verts": len(final.data.vertices),
            "tris": len(final.data.polygons),
            "topology": fin_topo,
            "unweighted_verts": unweighted,
        },
    }
    with open(args.report, "w") as f:
        json.dump(report, f, indent=1)

    # A continuous body means one dominant, closed shell that is fully weighted.
    ok = (
        shell_topo["boundary_edges"] == 0
        and shell_topo["non_manifold_edges"] == 0
        and shell_topo["largest"] > shell_verts * 0.95
        and unweighted == 0
    )
    log("BODY REBUILD RESULT " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
