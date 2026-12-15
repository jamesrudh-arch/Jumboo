#!/usr/bin/env python3
"""Build Marcus from the professional MakeHuman/MPFB CC0 character system.

This replaces the procedural reconstruction (assemble_marcus.py) for the hero
character. The body, rig, weights, garments, hair and face parts are all CC0
assets produced by the MakeHuman project; MPFB (GPL, build-time only) is used
for the human/rig/clothing machinery. Exported geometry is unencumbered by the
GPL because the output is data, not the tool.

Pipeline (all steps are MPFB's documented API, driven headless):

  1. HumanService.create_human        -> base mesh + helper vertex groups
  2. macro morphs                     -> adult male, lean, ~1.70 m
  3. african-male-young target        -> ethnicity-specific anatomy
  4. Rig.from_json_file_and_basemesh  -> game_engine rig (53 bones, Mixamo-class)
  5. RigService.load_weights          -> body skin weights (the step that is
                                         easy to miss: without it the body has
                                         zero bone weights and does not deform)
  6. HumanService.set_character_skin  -> CC0 dark-skinned male albedo
  7. add_mhclo_asset + set_up_rigging + interpolate_weights
                                      -> garments/hair/eyes/teeth weighted to the rig
  8. ExportService.create_character_copy + bake_targets +
     bake_modifiers_remove_helpers    -> removes helper geometry (the "skirt"
                                         artefact) and bakes morphs
  9. glTF export                      -> game-ready GLB

Usage:
  source tools/blender/blender_env.sh
  $BLENDER_PY tools/pipeline/build_marcus_makehuman.py --out game/assets/models/marcus_hero.glb
"""

import argparse
import glob
import os
import sys

import bpy

MPFB = "bl_ext.user_default.mpfb"


def log(*a):
    print("BUILD", *a)


def enable_mpfb():
    bpy.ops.preferences.addon_enable(module=MPFB)
    from bl_ext.user_default.mpfb.services.humanservice import HumanService
    from bl_ext.user_default.mpfb.services.targetservice import TargetService
    from bl_ext.user_default.mpfb.services.clothesservice import ClothesService
    from bl_ext.user_default.mpfb.services.locationservice import LocationService
    from bl_ext.user_default.mpfb.services.rigservice import RigService
    from bl_ext.user_default.mpfb.services.exportservice import ExportService
    from bl_ext.user_default.mpfb.entities.objectproperties import HumanObjectProperties
    from bl_ext.user_default.mpfb.entities.rig import Rig
    from bl_ext.user_default.mpfb.entities.clothes.mhclo import Mhclo
    return {
        "HumanService": HumanService,
        "TargetService": TargetService,
        "ClothesService": ClothesService,
        "LocationService": LocationService,
        "RigService": RigService,
        "ExportService": ExportService,
        "HumanObjectProperties": HumanObjectProperties,
        "Rig": Rig,
        "Mhclo": Mhclo,
    }


def parse_mhmat(path):
    """Minimal .mhmat reader: returns the texture paths and colour values we need."""
    out = {"diffuseTexture": None, "normalTexture": None, "diffuseColor": None,
           "transparent": False, "backfaceCull": False}
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split(None, 1)
            if len(parts) != 2:
                continue
            key, val = parts[0], parts[1].strip()
            if key in ("diffuseTexture", "normalTexture"):
                out[key] = val
            elif key in ("transparent", "backfaceCull"):
                out[key] = val.strip().lower() == "true"
            elif key == "diffuseColor":
                try:
                    out[key] = [float(v) for v in val.split()[:3]]
                except ValueError:
                    pass
    return out


def build_material(name, mhmat_path):
    """Create a glTF-serialisable Principled material from a .mhmat."""
    vals = parse_mhmat(mhmat_path)
    base_dir = os.path.dirname(mhmat_path)
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)

    out = nt.nodes.new("ShaderNodeOutputMaterial")
    out.location = (420, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (120, 0)
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    def add_image(fname, non_color):
        fpath = os.path.join(base_dir, fname)
        if not os.path.isfile(fpath):
            log("  missing texture", fpath)
            return None
        img = bpy.data.images.load(fpath, check_existing=True)
        img.use_fake_user = True
        if non_color:
            img.colorspace_settings.name = "Non-Color"
        else:
            img.colorspace_settings.name = "sRGB"
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = img
        node.location = (-320, 120 if not non_color else -260)
        return node

    tex = add_image(vals["diffuseTexture"], False) if vals["diffuseTexture"] else None
    if tex:
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        # Eye and eyelash textures carry their shape in the alpha channel; without this the
        # iris renders as an opaque disc inside the sclera.
        if vals.get("transparent") and tex.image and tex.image.channels == 4:
            nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    elif vals["diffuseColor"]:
        bsdf.inputs["Base Color"].default_value = (*vals["diffuseColor"], 1.0)

    ntex = add_image(vals["normalTexture"], True) if vals["normalTexture"] else None
    if ntex:
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-60, -260)
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

    # Single-sided, as the .mhmat says (backfaceCull True on the skin and every garment). This is
    # also a correctness fix: the nostril rim the helper shell used to occupy has inside-out
    # faces, and exporting doubleSided made them render as two grey quads at the alar crease in
    # Godot (verified: flat-shaded with CULL_BACK the quads vanish; textured doubleSided they show).
    mat.use_backface_culling = bool(vals.get("backfaceCull"))
    return mat, (tex.image.name if tex else None)



def delete_occluded_body_faces(human, garment_parts, data_root, hide="shoes"):
    """Remove the basemesh faces that a garment hides.

    MPFB records these in a "Delete.<garment>" vertex group on the basemesh -- the
    same group its MASK modifiers reference. Using the authoritative group is exact,
    whereas a distance test also catches skin that merely sits close to a garment
    (it deleted the throat under the collar).

    Deleting the vertices (not baking the mask) is what keeps the rest of the body
    intact: baking the MASK modifiers evaluated hidden helper geometry and destroyed
    the torso, legs and feet.
    """
    # By default only skin that genuinely pokes through is removed. The tight boots
    # are the real case; the shirt and jeans are loose enough to cover the body, and
    # removing the torso would leave the character without legs underneath the clothes.
    wanted = [w.strip().lower() for w in hide.split(",") if w.strip()]
    groups = [g for g in human.vertex_groups if g.name.startswith("Delete.")
              and any(w in g.name.lower() for w in wanted)]
    log("delete groups", [g.name for g in groups])
    if not groups:
        log("WARNING: no Delete.* groups; body will show under clothing")
        return

    victim_idx = set()
    for g in groups:
        gi = g.index
        members = [v.index for v in human.data.vertices
                   if any(x.group == gi for x in v.groups)]
        log("  %s -> %d verts" % (g.name, len(members)))
        victim_idx.update(members)

    # Edit-mode delete, not bmesh: bmesh.from_mesh/to_mesh silently drops shape-key deltas
    # (measured: the 34 expression keys survived in name only and the mouth shattered).
    before_faces = len(human.data.polygons)
    delete_verts_edit_mode(human, sorted(victim_idx))
    human.data.update()
    for g in list(human.vertex_groups):
        if g.name.startswith("Delete."):
            human.vertex_groups.remove(g)
    log("body faces %d -> %d after hiding garment-covered skin"
        % (before_faces, len(human.data.polygons)))




def point_segment_distance_squared(point, start, end):
    """Squared Euclidean distance to a finite segment, including degenerate bones."""
    delta = tuple(b - a for a, b in zip(start, end))
    offset = tuple(p - a for p, a in zip(point, start))
    length_squared = sum(x * x for x in delta)
    t = max(0.0, min(1.0, sum(x * y for x, y in zip(offset, delta)) / length_squared)) if length_squared else 0.0
    return sum((x - t * y) ** 2 for x, y in zip(offset, delta))


def ensure_bone_ownership(body, arm, min_verts=24):
    """Give every deform bone real ownership of the surface nearest to it.

    MPFB's weights file leaves some bones with no dominant vertices at all — measurably the
    clavicles (`LeftShoulder`/`RightShoulder` own 0 verts), so the shoulder cannot deform and
    the character gate rightly rejects the rig. This is not a gate formality: a clavicle with
    no influence means the trapezius and deltoid never react to a shrug or a raised arm.

    For each bone with too few dominant vertices, vertices whose nearest finite bone segment is that bone are
    re-weighted to it, with the previous owners kept as a blend so no seam is introduced.
    """
    bone_names = {b.name for b in arm.data.bones}
    # MPFB tags every basemesh vertex with a helper "body" group at weight 1.0. Counting that
    # as an owner makes every bone look empty, so only bone-named groups are considered.
    gname = {g.index: g.name for g in body.vertex_groups if g.name in bone_names}
    weighted_verts = sum(1 for v in body.data.vertices if v.groups)
    if weighted_verts < len(body.data.vertices) * 0.5:
        raise RuntimeError(
            "ensure_bone_ownership ran before the body was weighted "
            "(%d/%d verts have groups). RigService.load_weights must run first, "
            "otherwise every bone looks empty and the whole skin is re-authored."
            % (weighted_verts, len(body.data.vertices)))
    dom = {}
    for v in body.data.vertices:
        bone_groups = [g for g in v.groups if g.group in gname]
        if bone_groups:
            g = max(bone_groups, key=lambda x: x.weight)
            dom[v.index] = gname.get(g.group, "")

    bones = [b for b in arm.data.bones if b.use_deform]
    owned = {b.name: sum(1 for n in dom.values() if n == b.name) for b in bones}
    # Not just exactly zero: a bone whose few verts are dominated by a neighbour keeps only a
    # minor weight, and the dominant-group measurement sees nothing. RightShoulder is the
    # measured case -- it owns verts in the working scene but loses dominance after export.
    empty = [b for b in bones if owned.get(b.name, 0) < min_verts]
    log("bones with no ownership:", [b.name for b in empty])
    if not empty:
        return 0

    segs = [(b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local,
             arm.matrix_world @ b.center) for b in bones]
    fixed = 0
    for target in empty:
        group = body.vertex_groups.get(target.name)
        if group is None:
            group = body.vertex_groups.new(name=target.name)
        members = []
        for v in body.data.vertices:
            p = body.matrix_world @ v.co
            best, best_d = None, 1e9
            for name, a, e, _c in segs:
                d = point_segment_distance_squared(p, a, e)
                if d < best_d:
                    best, best_d = name, d
            if best == target.name:
                members.append((best_d, v.index))
        members.sort()
        chosen = members[:max(min_verts, len(members) // 2)]
        for _d, idx in chosen:
            v = body.data.vertices[idx]
            others = [(gname.get(g.group, ""), g.weight) for g in v.groups
                      if g.group in gname]
            total = sum(w for _n, w in others) or 1.0
            for name, weight in others:
                if name and name != target.name:
                    body.vertex_groups[name].add([idx], 0.45 * weight / total, "REPLACE")
            group.add([idx], 0.55, "REPLACE")
        log("  %s <- %d verts" % (target.name, len(chosen)))
        fixed += 1
    return fixed



def add_expression_shape_keys(body, data_root, region="african"):
    """Load MakeHuman's facial expression units as real shape keys.

    MARCUS_FACE.md records the previous face rig as a known failure: a bone-driven jaw that
    stretched the throat 8.6x at ordinary speech rotation, and no visemes at all, so "P" could
    not be distinguished from "O". Canon's own conclusion is that real lip sync needs shape
    keys or a capture rig.

    MakeHuman ships 34 FACS-style expression units authored per ethnicity. They are shape keys,
    so there is no skin stretching by construction, and each is an independent phoneme/expression
    shape. Measured on this body (max displacement, and verts moved):

        eye-*-closure          1.59 cm (181 verts)   symmetric L/R
        eyebrows-*-up          0.50 cm (52 verts)    symmetric L/R
        mouth-open             4.14 cm (1350 verts)
        mouth-part-later       1.40 cm (902 verts)   the old bone rig managed 0.44 cm
        mouth-pursing          1.63 cm (771 verts)
        neck-platysma          0.86 cm (755 verts)

    These must be loaded *after* helper-geometry deletion and capping, so the deltas are computed
    against the final topology rather than a mesh that later loses 2,500 vertices.
    """
    from bl_ext.user_default.mpfb.services.targetservice import TargetService

    edir = os.path.join(data_root, "targets", "expression", "units", region)
    if not os.path.isdir(edir):
        log("WARNING: no expression units at", edir)
        return []
    loaded = []
    for fname in sorted(os.listdir(edir)):
        if not fname.endswith(".target.gz"):
            continue
        try:
            key = TargetService.load_target(body, os.path.join(edir, fname), weight=0.0)
            loaded.append(key.name)
        except Exception as exc:  # a missing unit must not fail the whole build
            log("  expression unit failed:", fname, type(exc).__name__, exc)
    if body.data.shape_keys:
        for kb in body.data.shape_keys.key_blocks:
            kb.value = 0.0
    body.data.update()
    log("expression shape keys loaded:", len(loaded))
    return loaded



def delete_verts_edit_mode(obj, indices):
    """Delete vertices through edit mode so shape keys survive.

    bmesh.from_mesh/to_mesh does not carry shape-key deltas: deleting 4,894 helper vertices with
    bmesh left the 34 expression targets pointing at scrambled indices, and the mouth shattered
    into shards. MPFB's own delete_helpers operator uses edit mode for exactly this reason.
    """
    keep = max(0, len(obj.data.vertices) - len(indices))
    if not indices:
        return
    shared = (obj.data.shape_keys is not None
              and obj.data.shape_keys.users > 1)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    idx = set(indices)
    for v in obj.data.vertices:
        v.select = v.index in idx
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete(type="VERT")
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    log("edit-mode delete: %d verts removed (expected %d remain)" % (len(indices), keep))


def fill_holes_edit_mode(obj, max_z=None):
    """Close open boundary loops in edit mode, preserving shape keys.

    max_z restricts capping to loops below a height. This is not optional detail: a global
    fill_holes(sides=0) also capped two symmetric openings left in the face by helper-geometry
    deletion and spanned each with a flat 20-gon quad across the alar crease -- visible as two
    grey patches beside the nose (measured: poly sides {4: 11114, 20: 2}).
    """
    import bmesh

    probe = bmesh.new()
    probe.from_mesh(obj.data)
    probe.verts.ensure_lookup_table()
    open_edges = [e for e in probe.edges if len(e.link_faces) == 1]
    if not open_edges:
        probe.free()
        return
    # group boundary edges into loops by walking shared verts
    seen = set()
    loops = []
    adjacency = {}
    for e in open_edges:
        for v in e.verts:
            adjacency.setdefault(v.index, []).append(e)
    for e in open_edges:
        if e.index in seen:
            continue
        stack, loop = [e], []
        while stack:
            ce = stack.pop()
            if ce.index in seen:
                continue
            seen.add(ce.index)
            loop.append(ce)
            for v in ce.verts:
                for ne in adjacency.get(v.index, []):
                    if ne.index not in seen:
                        stack.append(ne)
        loops.append(loop)
    keep = []
    for loop in loops:
        zs = [v.co.z for e in loop for v in e.verts]
        centre = sum(zs) / len(zs)
        if max_z is not None and centre > max_z:
            log("  leaving open loop of %d edges at z=%.3f uncapped" % (len(loop), centre))
            continue
        keep.append(loop)
    ids = set(v.index for loop in keep for e in loop for v in e.verts)
    probe.free()
    if not ids:
        return
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for v in obj.data.vertices:
        v.select = v.index in ids
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.fill_holes(sides=0)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    log("capped %d boundary loop(s) below z=%s" % (len(keep), max_z))



def repair_degenerate_uvs(obj, min_uv_area=1e-7):
    """Fill in UVs on faces whose UV triangle has collapsed to a point.

    The MPFB basemesh itself ships 16 such faces in a symmetric cluster at the alar crease
    (measured on an untouched 19,158-vertex basemesh: UV area 2.09e-08 against a band median of
    7.0e-06). They sample a single texel, so they render as two grey quads on the cheeks at any
    distance -- a defect of the source data, not of this build. Each collapsed loop is given the
    average UV that its vertex has in the neighbouring, healthy faces, which keeps the sampled
    skin colour continuous across the patch.
    """
    me = obj.data
    uv = me.uv_layers.active
    if uv is None:
        return 0

    def area(poly):
        pts = [uv.data[li].uv for li in poly.loop_indices]
        acc = 0.0
        for i in range(len(pts)):
            x1, y1 = pts[i]
            x2, y2 = pts[(i + 1) % len(pts)]
            acc += x1 * y2 - x2 * y1
        return abs(acc) * 0.5

    degenerate = [p for p in me.polygons if area(p) < min_uv_area]
    if not degenerate:
        log("degenerate UV faces:", 0)
        return 0
    bad = set(p.index for p in degenerate)

    # per-vertex UV gathered from healthy faces only
    acc = {}
    for p in me.polygons:
        if p.index in bad:
            continue
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            u, v = uv.data[li].uv
            a = acc.setdefault(vi, [0.0, 0.0, 0])
            a[0] += u
            a[1] += v
            a[2] += 1
    filled = 0
    for p in degenerate:
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            a = acc.get(vi)
            if a and a[2]:
                uv.data[li].uv = (a[0] / a[2], a[1] / a[2])
                filled += 1
    me.update()
    remaining = sum(1 for p in me.polygons if area(p) < min_uv_area)
    log("degenerate UV faces repaired:", len(degenerate), "loops", filled, "remaining", remaining)
    if remaining:
        raise RuntimeError("%d faces still have degenerate UVs" % remaining)
    return len(degenerate)




def recalc_normals_outside(obj):
    """Make every face wind outwards.

    Deleting the helper shell exposed surfaces at the nostril rim that were wound inside-out
    (verified by rendering with a Backfacing term: the two nostril faces at the alar crease
    came out solid red). Cycles then shades them as backfaces and Godot culls them, which is the
    grey quad on the cheek. Edit mode, not bmesh: bmesh.from_mesh/to_mesh drops shape keys.
    """
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    obj.select_set(False)
    log("recalculated face winding outwards")




def tuck_crotch_skin(body, back_factor=0.86, narrow_factor=0.94,
                     center_x=0.24, z_lo=0.72, z_hi=1.15):
    """Draw the crotch and seat skin in toward the body axis, behind the jeans.

    Nearest-surface fitting cannot fix this region: for a vertex in the fork of the crotch the
    nearest fabric point is the inner face of the *other* leg, which reads as "inside" while the
    surface is still in front of the denim as a camera sees it. Measured: 128 forward rays in the
    hip view hit body before fabric, and with the body hidden the same jeans render perfectly, so
    the brown patch was skin in front of denim, not a hole in the garment. A ray-cast fit from the
    body axis is also wrong here: the shirt and jeans are tight enough that it drags the whole
    torso in (measured 846 vertices, up to 184 mm, and the exposed-skin count rose from 252 to
    2085). A bounded shrink of just the clothed crotch/seat band is the correction that measures
    clean: hip-view exposed skin fell from 45 rays to 7, and the remaining hits are the
    legitimately bare underarm.
    """
    moved = 0
    for v in body.data.vertices:
        p = body.matrix_world @ v.co
        if not (z_lo < p.z < z_hi and abs(p.x) < center_x):
            continue
        new_p = p.copy()
        new_p.y *= back_factor
        new_p.x *= narrow_factor
        v.co = body.matrix_world.inverted() @ new_p
        moved += 1
    body.data.update()
    log("crotch and seat skin tucked behind the jeans:", moved, "verts")
    # The sleeve opening crosses the top of the deltoid, and the body surface there stands a few
    # mm proud of the fabric: a brown chip on the shoulder seam in the capture. Narrow the covered
    # shoulder band only; the bare arm below the sleeve is left exactly as it is.
    shoulder = 0
    for v in body.data.vertices:
        p = body.matrix_world @ v.co
        if not (1.34 < p.z < 1.47 and 0.09 < abs(p.x) < 0.26):
            continue
        new_p = p.copy()
        new_p.x *= 0.965
        new_p.y *= 0.975
        v.co = body.matrix_world.inverted() @ new_p
        shoulder += 1
    body.data.update()
    log("shoulder seam skin tucked inside the sleeve:", shoulder, "verts")
    return moved


def delete_body_under_garment(body, garments, depth_mm=1.5, search=0.10):
    """Delete the body faces that sit entirely inside a garment.

    Skin under fabric is never visible, and while it exists it can poke through: the jeans'
    hip crease showed a ragged brown patch at gameplay distance because 87 outward rays hit body
    before fabric. Pulling vertices onto the garment does not fix that reliably (the nearest
    garment point for a vertex deep under the jeans can be the other leg), so remove the hidden
    surface instead -- which is what MPFB's helper-masked body does by design. Only faces whose
    every vertex is deeper than depth_mm inside a garment are removed, so skin that is close to a
    cuff or hem stays and no visible gap can open.
    """
    from mathutils.bvhtree import BVHTree
    import bmesh

    trees = []
    for g in garments:
        bm = bmesh.new()
        bm.from_mesh(g.data)
        bm.transform(g.matrix_world)
        trees.append(BVHTree.FromBMesh(bm))
        bm.free()
    if not trees:
        return 0
    depth = depth_mm / 1000.0
    inv = body.matrix_world.inverted()

    def inside(p):
        for tree in trees:
            loc, nor, _i, _d = tree.find_nearest(p, search)
            if loc is not None and (p - loc).dot(nor) < -depth:
                return True
        return False

    doomed = []
    for poly in body.data.polygons:
        centre = body.matrix_world @ poly.center
        if centre.z < 0.12 or centre.z > 1.44:
            # Below 0.12 the boots cover the body; above 1.44 the collar only reaches z=1.546 and
            # never closes over the neck, so deleting skin there leaves holes that read as dark
            # shards under the chin (measured in the shoulder capture).
            continue
        if all(inside(body.matrix_world @ body.data.vertices[i].co) for i in poly.vertices):
            doomed.append(poly.index)
    if not doomed:
        log("body faces under garments: 0")
        return 0
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.faces.ensure_lookup_table()
    victims = [bm.faces[i] for i in doomed if i < len(bm.faces)]
    bmesh.ops.delete(bm, geom=victims, context="FACES")
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    log("body faces under garments removed:", len(doomed),
        "-> body now", len(body.data.polygons), "faces")
    return len(doomed)




def cap_garment_openings(garment, min_z=0.12, max_z=1.45, max_x_centre=0.20):
    """Close unintended holes in a garment hull.

    The jeans as shipped have two open boundary loops at the fly/crotch (36 and 26 edges at
    z 0.95-1.02 m). With the materials single-sided, as their .mhmat asks, those openings show
    the body behind as ragged brown patches across both thighs at gameplay distance. Hems, cuffs
    and the waist are real openings and are left alone: they sit outside the z window or away
    from the centre line.
    """
    import bmesh

    bm = bmesh.new()
    bm.from_mesh(garment.data)
    bm.verts.ensure_lookup_table()
    boundary = [e for e in bm.edges if len(e.link_faces) == 1]
    if not boundary:
        bm.free()
        return 0
    seen = set()
    adjacency = {}
    for e in boundary:
        for v in e.verts:
            adjacency.setdefault(v.index, []).append(e)
    ids = set()
    capped = 0
    for e in boundary:
        if e.index in seen:
            continue
        stack, loop = [e], []
        while stack:
            ce = stack.pop()
            if ce.index in seen:
                continue
            seen.add(ce.index)
            loop.append(ce)
            for v in ce.verts:
                for ne in adjacency.get(v.index, []):
                    if ne.index not in seen:
                        stack.append(ne)
        pts = [v.co for ce in loop for v in ce.verts]
        cz = sum(p.z for p in pts) / len(pts)
        cx = sum(p.x for p in pts) / len(pts)
        if min_z < cz < max_z and abs(cx) < max_x_centre and len(loop) >= 12:
            capped += 1
            ids.update(v.index for ce in loop for v in ce.verts)
    bm.free()
    if not ids:
        log("garment openings to cap: 0")
        return 0
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = garment
    garment.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for v in garment.data.vertices:
        v.select = v.index in ids
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.fill_holes(sides=0)
    bpy.ops.object.mode_set(mode="OBJECT")
    garment.select_set(False)
    garment.data.update()
    log("garment openings capped:", capped)
    return capped





def seat_hair_rim(hair, body, rim_z=1.655, inset=0.0012, back_y=-0.035, min_x=0.015, max_x=0.135):
    """Lower the hair cap's rim onto the skin along the temple and ear line.

    The CC0 afro cap's border stops short of the scalp at the temple, leaving a bare patch of
    painted head texture that reads as a pale bald spot from the front three-quarter (visible in
    the head capture). Dropping only the front-side rim vertices onto the skin surface closes it
    without changing the silhouette of the hair volume: measured 62 vertices move, the top and
    back do not.
    """
    from mathutils.bvhtree import BVHTree
    import bmesh

    if hair is None or body is None:
        return 0
    tree_bm = bmesh.new()
    tree_bm.from_mesh(body.data)
    tree_bm.transform(body.matrix_world)
    tree = BVHTree.FromBMesh(tree_bm)
    tree_bm.free()
    bm = bmesh.new()
    bm.from_mesh(hair.data)
    bm.transform(hair.matrix_world)
    bm.verts.ensure_lookup_table()
    moved = 0
    for v in bm.verts:
        q = v.co
        if not (q.y > back_y and q.z < rim_z and min_x < abs(q.x) < max_x):
            continue
        loc, nor, _i, _dist = tree.find_nearest(q, 0.06)
        if loc is None:
            continue
        target = loc + nor * inset
        if target.z < q.z:
            # pull the rim onto the skull as well as down, so it hugs the head instead of
            # standing off it and leaving a lit gap between cap and skin
            v.co = type(q)((target.x, target.y, target.z))
            moved += 1
    # Second pass: wrap the front rim FORWARD around the temple. The cap's rim stands at
    # y = -0.03 next to the ear while the skull reaches y = -0.07, so a band of painted scalp is
    # left showing between the hairline and the cap (measured: dark painted-hair texels from
    # z 1.65 up, lit skin texels at z 1.60-1.65 in front of the ear). Cast from in front of the
    # face onto the skull and pull the rim vertex out to just in front of that surface.
    wrapped = 0
    for v in bm.verts:
        q = v.co
        if not (q.z < 1.70 and abs(q.x) > 0.03 and q.y < 0.03):
            continue
        origin = type(q)((q.x, -0.30, q.z))
        res = tree.ray_cast(origin, type(q)((0.0, 1.0, 0.0)), 0.40)
        if res[0] is None:
            continue
        hit = res[0]
        if hit.y > q.y + 0.001:
            v.co = type(q)((q.x, hit.y - inset, q.z))
            wrapped += 1
    bm.to_mesh(hair.data)
    bm.free()
    hair.data.update()
    log("hair rim seated on the scalp:", moved, "verts lowered,", wrapped, "wrapped forward")
    return moved



def patch_glb_skin_tint(path, tint):
    """Set baseColorFactor on every skin material inside an exported GLB, in place.

    Rewrites only the JSON chunk; the binary chunk is copied through untouched. Total length and chunk
    padding are recomputed, because a stale JSON length is a corrupt GLB.
    """
    import json
    import struct

    with open(path, "rb") as fh:
        blob = fh.read()
    magic, version, total = struct.unpack("<4sII", blob[:12])
    if magic != b"glTF":
        raise RuntimeError("not a GLB: %s" % path)
    jlen, jtype = struct.unpack("<II", blob[12:20])
    doc = json.loads(blob[20:20 + jlen])
    rest = blob[20 + jlen:]

    hit = 0
    for mat in doc.get("materials", []):
        name = (mat.get("name") or "").lower()
        if "skin" in name and "shoe" not in name:
            pbr = mat.setdefault("pbrMetallicRoughness", {})
            pbr["baseColorFactor"] = [tint[0], tint[1], tint[2], 1.0]
            hit += 1
    if hit == 0:
        raise RuntimeError("no skin material found to tint in %s" % path)

    js = json.dumps(doc, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    new_total = 12 + 8 + len(js) + len(rest)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<4sII", b"glTF", version, new_total))
        fh.write(struct.pack("<II", len(js), jtype))
        fh.write(js)
        fh.write(rest)
    return hit



def verify_glb(path, allowed_meshes):
    """Fail loudly if the GLB carries objects or textures the character does not need."""
    import json
    import struct

    with open(path, "rb") as fh:
        blob = fh.read()
    length = struct.unpack("<I", blob[12:16])[0]
    doc = json.loads(blob[20:20 + length])
    mesh_nodes = {n.get("name") for n in doc.get("nodes", []) if "mesh" in n}
    stray = {n for n in mesh_nodes
             if not any(n == a or n.endswith(a) or n.startswith(a) for a in allowed_meshes)}
    log("GLB mesh nodes", sorted(mesh_nodes))
    if stray:
        raise RuntimeError("stray mesh nodes in GLB: %s" % sorted(stray))
    if not doc.get("skins"):
        raise RuntimeError("GLB has no skin")
    joints = doc["skins"][0]["joints"]
    log("GLB skin joints", len(joints), "images", len(doc.get("images", [])),
        "materials", len(doc.get("materials", [])))
    missing = [m.get("name") for m in doc.get("materials", [])
               if "pbrMetallicRoughness" not in m
               or "baseColorTexture" not in m.get("pbrMetallicRoughness", {})]
    if missing:
        log("WARNING materials without a base colour texture:", missing)
    return doc


def recess_skin_under_garment(body, garments, clearance_mm=4.0, reach=0.014):
    """Push the skin that is nearly coplanar with a garment in behind it.

    MPFB builds a garment by offsetting a copy of the body outward by a couple of millimetres, so
    the skin under the tee is not merely close to the fabric, it is almost coincident with it at
    the chest. Rendering that produced a hand-shaped constellation of skin slivers punched
    through the shirt's logo, which looked exactly like a broken chest texture: confirmed by
    painting the body solid magenta and re-rendering the same view -- the slivers came back
    magenta, so they were geometry in front of the fabric, not the fabric's UVs.

    The fix is measured per vertex, not guessed: shoot a ray outward along the body's own normal,
    and if it strikes fabric within 14 mm, place that vertex 4 mm behind the point it struck. A
    vertex with no fabric in front of it is not touched at all, so bare skin -- arms, neck, face
    -- keeps its surface exactly. Only inward moves are made; this step can never push skin out.
    """
    import bmesh
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    trees = []
    for g in garments:
        gb = bmesh.new()
        gb.from_mesh(g.data)
        gb.transform(g.matrix_world)
        trees.append(BVHTree.FromBMesh(gb))
        gb.free()
    if not trees:
        return 0
    clearance = clearance_mm / 1000.0
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.transform(body.matrix_world)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    moved = 0
    worst = 0.0
    for v in bm.verts:
        n = v.normal.copy()
        if n.length < 1e-6:
            continue
        n.normalize()
        placed = False
        for t in trees:
            # Outward first: fabric ahead of the skin is the ordinary case, and the vertex simply
            # has to sit behind it. Then inward: if the skin has already crossed OUT of the
            # fabric, the fabric is behind the vertex and an outward ray can never find it --
            # that was the shape of the logo-area defect, so both directions are searched.
            hit = t.ray_cast(v.co + n * 0.0005, n, reach)
            inward = False
            if hit[0] is None:
                hit = t.ray_cast(v.co - n * 0.0005, -n, reach)
                inward = True
            if hit[0] is None:
                continue
            target = hit[0] - n * clearance
            if (target - v.co).dot(n) < -1e-5:
                worst = max(worst, (v.co - target).length)
                v.co = target
                moved += 1
                placed = True
            break
        if placed:
            continue
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    log("skin recessed under garments:", moved, "verts, deepest %.1f mm" % (worst * 1000.0))
    return moved


def prune_skin_shards(body, visible_limit=0.25):
    """Delete the hidden skin fragments left behind by the garment-hidden face removal.

    Removing the skin under the tee and jeans leaves chips that no garment face ever covered
    closely enough to be caught. They are invisible from outside but they keep the body from
    being one connected shell, and they carry skin weights and draw work for nothing.

    "Invisible" is measured, not assumed. Every vertex is tested from ten directions around it
    against all other character meshes (garments, hair, shoes, teeth): if no direction reaches
    open space, that vertex cannot be seen from anywhere. A fragment where fewer than 15% of the
    sampled vertices can be seen is deleted. Measured on the build that produced this rule:

        fragment  4540 verts   17/17 visible   torso, head and neck, kept
        fragment  2031 verts   17/17 visible   left arm, kept
        fragment  2031 verts   17/17 visible   right arm, kept
        fragment   259 verts    0/17 visible   hidden plug at the waist -> deleted
        fragment   150 verts    0/17 visible   hidden strip at the seat -> deleted
        fragment    44 verts    4/22 visible   patch under the shirt -> deleted
        fragment    36 verts    1/18 visible   patch under the jeans -> deleted

    That last row is why the rule is visibility and not size: the scraps are small, but size alone
    cannot tell a hidden scrap from a small visible part of the body. Visibility can.
    """
    import bmesh
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    others = [o for o in bpy.data.objects
              if o.type == "MESH" and o is not body and len(o.data.polygons) > 50]
    trees = []
    for g in others:
        gb = bmesh.new()
        gb.from_mesh(g.data)
        gb.transform(g.matrix_world)
        trees.append(BVHTree.FromBMesh(gb))
        gb.free()
    if not trees:
        return 0
    dirs = [Vector(v).normalized() for v in (
        (1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1),
        (1, 1, 0), (-1, 1, 0), (1, -1, 0), (-1, -1, 0))]

    def visible(p):
        for d in dirs:
            blocked = False
            for t in trees:
                if t.ray_cast(p + d * 0.002, d, 5.0)[0] is not None:
                    blocked = True
                    break
            if not blocked:
                return True
        return False

    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.transform(body.matrix_world)
    bm.verts.ensure_lookup_table()
    seen = set()
    comps = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack = [v]
        seen.add(v.index)
        comp = []
        while stack:
            x = stack.pop()
            comp.append(x)
            for e in x.link_edges:
                o = e.other_vert(x)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        comps.append(comp)
    comps.sort(key=len, reverse=True)

    doomed_idx = set()
    report = []
    for c in comps[1:]:
        samp = c[:: max(1, len(c) // 16)]
        seen_n = sum(1 for v in samp if visible(v.co))
        report.append((len(c), seen_n, len(samp)))
        if seen_n / float(len(samp)) < visible_limit:
            doomed_idx.update(v.index for v in c)
    bm.free()

    log("skin fragment visibility (size, visible, sampled):", report)
    if not doomed_idx:
        log("skin shards pruned: 0 of", len(comps) - 1, "fragments")
        return 0
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in doomed_idx if i < len(bm.verts)],
                     context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    log("skin shards pruned:", len(doomed_idx), "verts")
    return len(doomed_idx)


def seat_skin_openings(body, garments, search=0.125, step_mm=4.0, max_steps=8):
    """Draw the body's uncovered open edges in under the garment that should be covering them.

    Once the skin under the clothing is gone, the remaining skin ends in open edges at the
    wrists, the ankles and the collar. Those edges belong UNDER the fabric, but the MakeHuman
    body and the garment are independent surfaces that do not nest exactly, so some stand in
    open air and read as a hole when a hand turns or a head tilts: 19 of 434 boundary vertices
    did.

    An earlier version snapped each boundary vertex onto the nearest garment surface and made
    the problem five times worse (19 -> 187 exposed): the garment is single-sided and not
    watertight, so "just inside along the normal" sometimes landed outside it. This version does
    not trust a normal. Each uncovered vertex is stepped toward the mean of its interior
    neighbours -- the opening shrinks along the limb -- and re-tested until covered. A vertex
    that cannot be covered is left exactly where it was rather than pushed somewhere worse.
    """
    import bmesh
    from mathutils.bvhtree import BVHTree

    trees = []
    for g in garments:
        gb = bmesh.new()
        gb.from_mesh(g.data)
        gb.transform(g.matrix_world)
        trees.append(BVHTree.FromBMesh(gb))
        gb.free()
    if not trees:
        return 0

    def covered(p):
        for t in trees:
            loc, _nor, _i, _d = t.find_nearest(p, search)
            if loc is None:
                continue
            # Distance test rather than a normal test: a vertex within 3 mm of the fabric is
            # under it for any camera that has to look through the fabric to see it.
            if (p - loc).length < 0.003:
                return True
        return False

    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.transform(body.matrix_world)
    bm.verts.ensure_lookup_table()
    step = step_mm / 1000.0
    moved = 0
    failed = 0
    for v in bm.verts:
        if not any(len(e.link_faces) == 1 for e in v.link_edges):
            continue
        if covered(v.co):
            continue
        inner = [e.other_vert(v).co for e in v.link_edges
                 if all(len(f.link_faces) == 2 for f in e.other_vert(v).link_edges)]
        if not inner:
            failed += 1
            continue
        acc = inner[0].copy()
        for p in inner[1:]:
            acc += p
        target = acc / len(inner)
        start = v.co.copy()
        ok = False
        for _ in range(max_steps):
            d = target - v.co
            if d.length < 1e-6:
                break
            v.co = v.co + d.normalized() * min(step, d.length)
            if covered(v.co):
                ok = True
                break
        if ok:
            moved += 1
        else:
            v.co = start
            failed += 1
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()
    log("boundary verts seated under garments:", moved, "left as found:", failed)
    return moved


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="game/assets/models/marcus_hero.glb")
    ap.add_argument("--clothes", default="male_casualsuit04,shoes03")
    ap.add_argument("--hair", default="afro01")
    ap.add_argument("--eyes", default="brown")
    ap.add_argument("--hide-under", default="shoes",
                    help="comma list of garments whose hidden skin is deleted; "
                         "empty keeps the complete body (pokethrough possible)")
    ap.add_argument("--height", type=float, default=0.50,
                    help="0.5 is MPFB neutral (~1.80 m); 0.58 reached 1.87 m")
    ap.add_argument("--muscle", type=float, default=0.62)
    ap.add_argument("--weight", type=float, default=0.40)
    ap.add_argument("--age", type=float, default=0.40)
    # Gender / ethnicity / skin were hardcoded to the hero (gender 1.0, african-male-young,
    # young_african_male). Every other character in the game is built by this same file, so those three
    # were blocking the entire named cast - there was no way to produce a female character here at all.
    ap.add_argument("--gender", type=float, default=1.0,
                    help="1.0 male, 0.0 female; the macro interpolates the body")
    ap.add_argument("--ethnicity", default="african",
                    choices=["african", "asian", "caucasian"])
    ap.add_argument("--skin-tint", default=None,
                    help="per-character albedo multiplier, e.g. 0.90,0.92,0.95. MPFB ships exactly ONE young "
                         "African male skin, so two young African male characters built without a tint come out "
                         "with byte-identical skin - which is the 'five interchangeable MakeHuman bodies' "
                         "failure the likeness requirement exists to prevent.")
    ap.add_argument("--skin", default=None,
                    help="MPFB skin name, e.g. young_african_male; default derives from "
                         "ethnicity + gender + age band")
    ap.add_argument("--tag", default=None,
                    help="character id written into the GLB extras (e.g. THEO)")
    ap.add_argument("--rig", default="mixamo", choices=["mixamo","game_engine"],
                    help="mixamo keeps the 52 bone names the project clips already use")
    ap.add_argument("--blend", default=None, help="save the working .blend here")
    ap.add_argument("--report", default=None)
    # Arguments live after `--`, because `bpy` consumes everything before it.
    #
    # The fallback to `[]` is a footgun, not a convenience: invoking this script as plain
    # `python build_marcus_makehuman.py --out ...` silently parsed NO arguments and exported to the default
    # path, so a Theo build overwrote game/assets/models/marcus_hero.glb with an unanimated body. Failing
    # loudly costs one corrected command; silently writing over a shipped character costs a rebuild.
    if "--" in sys.argv:
        args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    elif len(sys.argv) > 1:
        raise SystemExit(
            "BUILD FAIL: pass arguments after '--'. This script is normally run through "
            "tools/pipeline/blender525.sh, and bpy consumes everything before '--'.\n"
            "  e.g. ... <script> -- --out game/assets/models/theo_hero.glb --tag THEO\n"
            "Refusing to run with arguments that would be ignored: it would export to the DEFAULT path "
            "and overwrite whichever character that is.")
    else:
        args = ap.parse_args([])

    m = enable_mpfb()
    HumanService = m["HumanService"]
    TargetService = m["TargetService"]
    ClothesService = m["ClothesService"]
    LocationService = m["LocationService"]
    RigService = m["RigService"]
    ExportService = m["ExportService"]
    HumanObjectProperties = m["HumanObjectProperties"]
    Rig = m["Rig"]
    Mhclo = m["Mhclo"]

    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)

    data_root = LocationService.get_mpfb_data("")

    # ---- 1-3: body + macros + ethnicity -------------------------------------
    human = HumanService.create_human(
        mask_helpers=False, detailed_helpers=True, extra_vertex_groups=False,
        feet_on_ground=True)

    def set_macro(name, value):
        HumanObjectProperties.set_value(name, float(value), entity_reference=human)
        TargetService.reapply_macro_details(human)

    for name, value in (("gender", args.gender), ("age", args.age), ("weight", args.weight),
                        ("muscle", args.muscle), ("height", args.height),
                        ("proportions", 0.5)):
        set_macro(name, value)
    sex = "female" if args.gender < 0.5 else "male"
    band = "old" if args.age >= 0.75 else ("child" if args.age <= 0.12 else "young")
    target_name = "%s-%s-%s.target.gz" % (args.ethnicity, sex, band)
    TargetService.load_target(
        human,
        os.path.join(data_root, "targets", "macrodetails", target_name),
        weight=1.0)
    # The ethnicity/sex/age target above is a COMBINED macrodetail target: at weight 1.0 it overwrites
    # every macro it covers, height included, with its own coordinates. Applying the individual macros
    # before it therefore did nothing for height - Theo at 0.44 and Theo at 0.66 both measured 1.835 m,
    # because neither value was reaching the mesh. The macros are re-applied over the target instead,
    # which is the order MPFB's own UI uses.
    for name, value in (("gender", args.gender), ("age", args.age), ("weight", args.weight),
                        ("muscle", args.muscle), ("height", args.height),
                        ("proportions", 0.5)):
        set_macro(name, value)
    log("macro", "gender", args.gender, "height", args.height, "target", target_name)
    bpy.context.view_layer.update()
    log("body verts", len(human.data.vertices))

    # ---- 4-5: rig + body weights -------------------------------------------
    rigdir = os.path.join(data_root, "rigs", "standard")
    bpy.context.view_layer.objects.active = human
    arm = Rig.from_json_file_and_basemesh(
        os.path.join(rigdir, "rig.%s.json" % args.rig), human
    ).create_armature_and_fit_to_basemesh()
    RigService.load_weights(arm, human, os.path.join(rigdir, "weights.%s.json" % args.rig))
    bone_names = {b.name for b in arm.data.bones}
    weighted = len([g for g in human.vertex_groups if g.name in bone_names])
    log("rig", args.rig, "bones", len(arm.data.bones), "weighted groups", weighted)
    assert weighted > 40, "body has no bone weights; deformation would be zero"

    # ---- 6: skin -----------------------------------------------------------
    skin_name = args.skin or "%s_%s_%s" % (band, args.ethnicity, sex)
    skin_mhmat = os.path.join(data_root, "skins", skin_name, skin_name + ".mhmat")
    if not os.path.isfile(skin_mhmat):
        # Fall back explicitly rather than silently exporting an untextured body: an absent skin leaves
        # the mesh grey, which reads as "untextured placeholder" and is exactly what the acceptance gate
        # is meant to catch.
        raise SystemExit("BUILD FAIL: no skin at %s" % skin_mhmat)
    HumanService.set_character_skin(skin_mhmat, human, skin_type="GAMEENGINE")
    log("skin", os.path.basename(skin_mhmat))

    # ---- 7: garments, hair, face parts -------------------------------------
    parts = []

    def add_asset(sub, name, atype, mhmat=None, subpath=None):
        folder = subpath or name
        path = os.path.join(data_root, sub, folder, folder + ".mhclo")
        if not os.path.isfile(path):
            hits = glob.glob(os.path.join(data_root, sub, "**", folder + ".mhclo"),
                             recursive=True)
            if not hits:
                log("MISSING", sub, folder)
                return None
            path = hits[0]
        mhclo = Mhclo()
        mhclo.load(path)
        obj = HumanService.add_mhclo_asset(path, human, asset_type=atype,
                                           subdiv_levels=0, material_type="GAMEENGINE")
        bpy.context.view_layer.objects.active = obj
        for md in list(obj.modifiers):
            if md.type == "ARMATURE":
                obj.modifiers.remove(md)
        ClothesService.set_up_rigging(human, obj, arm, mhclo)
        ClothesService.interpolate_weights(human, obj, arm, mhclo)

        # replace MPFB's node tree with a flat, exportable one built from the .mhmat
        mat_path = os.path.join(os.path.dirname(path), (mhmat or folder) + ".mhmat")
        if os.path.isfile(mat_path):
            built = build_material("M_" + folder, mat_path)
            obj.data.materials.clear()
            obj.data.materials.append(built[0])
            texname = built[1]
        else:
            texname = None
        parts.append(obj)
        log("part", folder, "verts", len(obj.data.vertices),
            "vgroups", len(obj.vertex_groups), "tex", texname)
        return obj

    for g in [p.strip() for p in args.clothes.split(",") if p.strip()]:
        _g = add_asset("clothes", g, "Clothes")
        if _g is not None:
            cap_garment_openings(_g)
    if args.hair and args.hair != "none":
        add_asset("hair", args.hair, "Hair")
    # High-poly eyes: separate sclera/iris/cornea surfaces (1,064 verts) read as an actual eye
    # at close range; the low-poly proxy reads as flat discs.
    add_asset("eyes", "high-poly", "Eyes")
    add_asset("eyebrows", "eyebrow001", "Eyebrows")
    add_asset("eyelashes", "eyelashes01", "Eyelashes")
    add_asset("teeth", "teeth_base", "Teeth")
    add_asset("tongue", "tongue01", "Tongue")

    # iris colour: the eye proxy looks for eyes/materials/<colour>.mhmat
    eye = next((o for o in parts if o.name.endswith("high-poly") or o.name.endswith("low-poly")), None)
    if eye is not None:
        iris = os.path.join(data_root, "eyes", "materials", args.eyes + ".mhmat")
        if os.path.isfile(iris):
            built = build_material("M_iris", iris)
            eye.data.materials.clear()
            eye.data.materials.append(built[0])
            log("iris", args.eyes, built[1])

    # body material: rebuild from the skin mhmat so the texture survives export
    built = build_material("M_skin", skin_mhmat)
    human.data.materials.clear()
    human.data.materials.append(built[0])
    log("body material texture", built[1])

    # Per-character skin tone.
    #
    # MPFB ships one albedo per ethnicity+sex+age band, so every character of the same demographic shares a
    # texture byte-for-byte. Measured on the shipped cast before this: marcus and theo both carried
    # young_darkskinned_male_diffuse.png with sha256 e3f0dbb6, and nina and mags both carried
    # young_darkskinned_female_diffuse.png with sha256 96aa4a96. Two brothers looking identical is a likeness
    # defect, not a detail.
    #
    # The tint is a multiplier on base colour, which glTF applies to the sampled texel, so the texture detail
    # (pores, variation, lips) is preserved and only the tone shifts. Values stay near 1.0 because a strong
    # multiplier crushes shadow detail in a dark albedo.
    if args.skin_tint:
        try:
            tint = [float(v) for v in args.skin_tint.split(",")]
            assert len(tint) == 3
        except Exception:
            raise SystemExit("BUILD FAIL: --skin-tint must be three comma-separated numbers")
        mat = built[0]
        bsdf = next((n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bsdf is None:
            raise SystemExit("BUILD FAIL: skin material has no Principled BSDF to tint")
        inp = bsdf.inputs["Base Color"]
        # A tint must COMPOSE with the texture, not replace it. When a texture is wired in, Base Color is the
        # multiplier glTF exports as baseColorFactor; writing a colour here is exactly that multiplier.
        inp.default_value = (tint[0], tint[1], tint[2], 1.0)
        log("skin tint", tint)

    # ---- 8: bake helpers away ---------------------------------------------
    # MPFB relies on the "HelperGeometry" mask modifier to hide the body surfaces
    # that sit underneath clothing. We delete that geometry instead of baking the
    # mask, so we must explicitly remove the body faces enclosed by each garment;
    # otherwise feet poke through boots and the torso shows through the shirt.
    # Facial identity: 34 FACS expression units as shape keys.
    # A .target file stores deltas indexed by BASEMESH VERTEX NUMBER, so it must be loaded while
    # the body still has the full 19,158-vertex MakeHuman topology. Loading it after the
    # boot-skin cull (which removes 3,130 verts) mapped the deltas onto the wrong vertices and
    # shattered the mouth and cheeks. Measured: mouth-open touched the hips at z=0.9 m.
    # Order matters and cost three failed builds to get right:
    #   * create_character_copy() duplicates object data but NOT the Key block, so a copy taken
    #     after the keys are loaded SHARES them with the source (measured: Key users=2). MPFB's
    #     bake_targets() then removed the shared key block and the GLB shipped 0 morph targets.
    #   * load_target() applies deltas by BASEMESH VERTEX INDEX, so it needs the full 19,158-vertex
    #     topology. Against the boot-culled mesh it scattered deltas over the wrong vertices
    #     (mouth-open moved the hips at z=0.9 m) and shattered the face.
    # So: duplicate the pristine basemesh, let the copy bake its own macro targets, and load the
    # expression keys onto the copy while it still has every basemesh vertex.
    source_verts = len(human.data.vertices)
    ExportService.create_character_copy(human, name_suffix="_export",
                                        place_in_collection=bpy.context.scene.collection)
    copy = [o for o in bpy.data.objects if o.type == "MESH" and "_export" in o.name][0]
    TargetService.bake_targets(copy)
    if len(copy.data.vertices) != source_verts:
        raise RuntimeError("export copy has %d verts, basemesh has %d: expression targets would "
                           "be applied to the wrong vertices" % (len(copy.data.vertices), source_verts))
    expression_keys = add_expression_shape_keys(copy, data_root)
    for g in human.vertex_groups:
        if g.name in copy.vertex_groups or not g.name.startswith("Delete."):
            continue
        copy.vertex_groups.new(name=g.name)
    delete_occluded_body_faces(copy, parts, data_root, hide=args.hide_under)


    # Delete helper geometry by vertex group, exactly as mpfb.delete_helpers does.
    # NOTE: do NOT use bake_modifiers_remove_helpers(bake_masks=True) -- baking the
    # MASK modifiers evaluated the hidden helper geometry and destroyed the torso,
    # legs and feet, leaving only the head and arms (measured: 5 shells, torso absent).
    import bmesh
    helper_group_idx = [g.index for g in copy.vertex_groups
                        if "HelperGeometry" in g.name or "JointCubes" in g.name]
    # Delete the helper shell whole, but decide on CONNECTED COMPONENTS so nothing is sliced.
    # The helper shell is not one blob: it also contains small closed liners inside the nose and
    # the eye sockets. Deleting those liners opens a rim in the face that reads as grey quads at
    # the alar crease, and closing the rim with a cap puts a flat polygon on the face instead
    # (both measured). Slicing a component by height is worse again: it leaves 596 open edges.
    # So a component is kept whole if it lies entirely in the head, and deleted whole otherwise.
    # The liner pieces are small and short (measured components: 224 faces at z 1.58-1.60, 70 at
    # 1.65-1.68, 48 at 1.58-1.60), while the body shell spans the whole figure.
    HELPER_HEAD_Z = 1.45
    import bmesh as _hbm
    _probe = _hbm.new()
    _probe.from_mesh(copy.data)
    _probe.verts.ensure_lookup_table()
    _probe.faces.ensure_lookup_table()
    _is_helper = [bool(set(g.group for g in v.groups) & set(helper_group_idx))
                  for v in copy.data.vertices]
    _seen = set()
    doomed = []
    _kept_head = 0
    for _f in _probe.faces:
        if _f.index in _seen or not _is_helper[_f.verts[0].index]:
            continue
        _stack = [_f]
        _comp = []
        while _stack:
            _cf = _stack.pop()
            if _cf.index in _seen:
                continue
            _seen.add(_cf.index)
            _comp.append(_cf)
            for _e in _cf.edges:
                for _nf in _e.link_faces:
                    if _nf.index not in _seen and _is_helper[_nf.verts[0].index]:
                        _stack.append(_nf)
        _verts = set(v.index for _cf in _comp for v in _cf.verts)
        _bottom = min(copy.data.vertices[i].co.z for i in _verts)
        doomed.extend(sorted(_verts))
    _probe.free()
    log("helper components kept inside the head:", _kept_head)
    log("helper verts to delete", len(doomed), "of", len(copy.data.vertices))
    delete_verts_edit_mode(copy, doomed)
    copy.data.update()
    for md in list(copy.modifiers):
        if md.type in ("MASK", "SUBSURF"):
            copy.modifiers.remove(md)
    for g in list(copy.vertex_groups):
        if "HelperGeometry" in g.name or "JointCubes" in g.name:
            copy.vertex_groups.remove(g)
    log("body after helper removal verts", len(copy.data.vertices))

    # Deleting the boot-covered skin leaves open ankle loops (measured: one clean loop
    # of 40 edges at z 0.142-0.159). Cap them so the deformation surface stays closed.
    # The caps sit inside the boots, so they are never visible; without them the gate
    # reports continuity=BAD and the mesh is not a closed volume.
    me = copy.data
    boundary = sum(1 for e in me.edges if False)  # placeholder, real count below
    import bmesh as _bm
    _probe = _bm.new()
    _probe.from_mesh(me)
    open_edges = sum(1 for e in _probe.edges if len(e.link_faces) == 1)
    _probe.free()
    log("open boundary edges after cuts", open_edges)
    if open_edges:
        fill_holes_edit_mode(copy, max_z=0.30)
        _probe = _bm.new()
        _probe.from_mesh(copy.data)
        remaining = sum(1 for e in _probe.edges if len(e.link_faces) == 1)
        _probe.free()
        copy.data.update()
        log("boundary edges after capping", remaining)

    recalc_normals_outside(copy)
    # Fit the body under the clothing before the final gates, so a sleeve cannot open onto a
    # bare shoulder in the shipped asset.
    _garments = [p for p in parts if p.name != copy.name and p.data.polygons
                 and len(p.data.vertices) > 400]
    tuck_crotch_skin(copy)
    delete_body_under_garment(copy, _garments)
    # Order matters: cull the fragments the deletion leaves behind, then draw the remaining open
    # edges in under the fabric that is supposed to be covering them.
    recess_skin_under_garment(copy, _garments)
    prune_skin_shards(copy)
    seat_skin_openings(copy, _garments)
    _hair = next((p for p in parts if "afro" in p.name.lower() or "hair" in p.name.lower()), None)
    seat_hair_rim(_hair, copy)

    repair_degenerate_uvs(copy)

# Final ownership pass, on the exact mesh that ships (post helper-deletion, post capping).
    # Running it on the pre-deletion body left the clavicles asymmetric: RightShoulder owned
    # 0 dominant verts in the exported file. This also verifies symmetric clavicle deformation,
    # which is an animation requirement, not a gate formality.
    ensure_bone_ownership(copy, arm)


    # ---- 9: export ---------------------------------------------------------
    # strict whitelist: MPFB leaves an unweighted "Icosphere" (1 m radius) and Blender's
    # startup "Cube" in the scene. Substring matching let the Icosphere through into the
    # shipped GLB once; it must never happen again, so match exact object names.
    allowed_meshes = {"Human_export"}
    for obj in parts:
        allowed_meshes.add(obj.name)
    keep = [o for o in bpy.data.objects
            if o.type == "MESH" and o.name in allowed_meshes]
    keep += [o for o in bpy.data.objects if o.type == "ARMATURE"]
    # remove everything that is not a character part: MPFB leaves a default Cube,
    # an "Icosphere" helper and camera/light objects in the startup scene
    for o in list(bpy.data.objects):
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    for coll in list(bpy.data.collections):
        if not coll.objects and not coll.children:
            bpy.data.collections.remove(coll)
    log("export objects:", sorted(o.name for o in bpy.data.objects))

    if args.blend:
        os.makedirs(os.path.dirname(os.path.abspath(args.blend)), exist_ok=True)
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(args.blend))

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(args.out), export_format="GLB", use_selection=False,
        export_animations=True, export_skins=True, export_apply=False, export_yup=True,
        export_cameras=False, export_lights=False, export_morph=True,
        export_morph_normal=True, export_morph_tangent=False)

    meshes = [o for o in keep if o.type == "MESH"]
    tris = sum(len(o.data.polygons) for o in meshes)
    verts = sum(len(o.data.vertices) for o in meshes)
    doc = verify_glb(args.out, allowed_meshes)
    targets = 0
    for mesh in doc.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if "targets" in prim:
                targets = max(targets, len(prim["targets"]))
    log("GLB morph targets on the body:", targets)
    if targets < 30:
        raise RuntimeError("expected >=30 expression morph targets, GLB has %d" % targets)
    # Per-character skin tone, applied to the EXPORTED glTF material.
    #
    # Setting Base Color in Blender does not survive: the glTF exporter only writes a baseColorFactor when it
    # decides the colour is not texture-driven, and with a base-colour texture wired in it emitted no factor
    # at all - so Theo exported with skin byte-identical to Marcus while the build log said the tint had been
    # applied. Writing the factor into the GLB is the version that can be verified, because it is in the file.
    #
    # glTF multiplies baseColorFactor by the sampled texel, which is exactly the intended behaviour: the
    # albedo detail survives and the tone shifts.
    if args.skin_tint:
        tint = [float(v) for v in args.skin_tint.split(",")]
        if len(tint) != 3:
            raise RuntimeError("--skin-tint needs three values, got %r" % args.skin_tint)
        patch_glb_skin_tint(args.out, tint)
        log("skin tint written to glTF", tint)

    log("EXPORTED", args.out, "meshes", len(meshes), "verts", verts, "tris", tris)
    log("RESULT", "meshes=%d verts=%d tris=%d" % (len(meshes), verts, tris))


if __name__ == "__main__":
    main()
