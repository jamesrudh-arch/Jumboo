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
    out = {"diffuseTexture": None, "normalTexture": None, "diffuseColor": None}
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
    elif vals["diffuseColor"]:
        bsdf.inputs["Base Color"].default_value = (*vals["diffuseColor"], 1.0)

    ntex = add_image(vals["normalTexture"], True) if vals["normalTexture"] else None
    if ntex:
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-60, -260)
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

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
    import bmesh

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

    bm = bmesh.new()
    bm.from_mesh(human.data)
    bm.verts.ensure_lookup_table()
    before_faces = len(bm.faces)
    victims = [bm.verts[i] for i in sorted(victim_idx) if i < len(bm.verts)]
    bmesh.ops.delete(bm, geom=victims, context="VERTS")
    bm.to_mesh(human.data)
    bm.free()
    human.data.update()
    for g in list(human.vertex_groups):
        if g.name.startswith("Delete."):
            human.vertex_groups.remove(g)
    log("body faces %d -> %d after hiding garment-covered skin"
        % (before_faces, len(human.data.polygons)))




def ensure_bone_ownership(body, arm, min_verts=24):
    """Give every deform bone real ownership of the surface nearest to it.

    MPFB's weights file leaves some bones with no dominant vertices at all — measurably the
    clavicles (`LeftShoulder`/`RightShoulder` own 0 verts), so the shoulder cannot deform and
    the character gate rightly rejects the rig. This is not a gate formality: a clavicle with
    no influence means the trapezius and deltoid never react to a shrug or a raised arm.

    For each bone that owns nothing, the vertices whose nearest bone segment IS that bone are
    re-weighted to it, with the previous owners kept as a blend so no seam is introduced.
    """
    from mathutils import Vector
    from mathutils.geometry import intersect_point_line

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
                d = (intersect_point_line(p, a, e)[0] - p).length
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
    ap.add_argument("--rig", default="mixamo", choices=["mixamo","game_engine"],
                    help="mixamo keeps the 52 bone names the project clips already use")
    ap.add_argument("--blend", default=None, help="save the working .blend here")
    ap.add_argument("--report", default=None)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])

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

    for name, value in (("gender", 1.0), ("age", args.age), ("weight", args.weight),
                        ("muscle", args.muscle), ("height", args.height),
                        ("proportions", 0.5)):
        set_macro(name, value)
    TargetService.load_target(
        human,
        os.path.join(data_root, "targets", "macrodetails", "african-male-young.target.gz"),
        weight=1.0)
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
    skin_mhmat = os.path.join(data_root, "skins", "young_african_male",
                              "young_african_male.mhmat")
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
        add_asset("clothes", g, "Clothes")
    if args.hair and args.hair != "none":
        add_asset("hair", args.hair, "Hair")
    add_asset("eyes", "low-poly", "Eyes")
    add_asset("eyebrows", "eyebrow001", "Eyebrows")
    add_asset("eyelashes", "eyelashes01", "Eyelashes")
    add_asset("teeth", "teeth_base", "Teeth")
    add_asset("tongue", "tongue01", "Tongue")

    # iris colour: the eye proxy looks for eyes/materials/<colour>.mhmat
    eye = next((o for o in parts if o.name.endswith("low-poly")), None)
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

    # ---- 8: bake helpers away ---------------------------------------------
    # MPFB relies on the "HelperGeometry" mask modifier to hide the body surfaces
    # that sit underneath clothing. We delete that geometry instead of baking the
    # mask, so we must explicitly remove the body faces enclosed by each garment;
    # otherwise feet poke through boots and the torso shows through the shirt.
    delete_occluded_body_faces(human, parts, data_root, hide=args.hide_under)
    ExportService.create_character_copy(human, name_suffix="_export",
                                        place_in_collection=bpy.context.scene.collection)
    copy = [o for o in bpy.data.objects if o.type == "MESH" and "_export" in o.name][0]
    TargetService.bake_targets(copy)

    # Delete helper geometry by vertex group, exactly as mpfb.delete_helpers does.
    # NOTE: do NOT use bake_modifiers_remove_helpers(bake_masks=True) -- baking the
    # MASK modifiers evaluated the hidden helper geometry and destroyed the torso,
    # legs and feet, leaving only the head and arms (measured: 5 shells, torso absent).
    import bmesh
    helper_group_idx = [g.index for g in copy.vertex_groups
                        if "HelperGeometry" in g.name or "JointCubes" in g.name]
    doomed = [v.index for v in copy.data.vertices
              if any(g.group in helper_group_idx for g in v.groups)]
    log("helper verts to delete", len(doomed), "of", len(copy.data.vertices))
    bm = bmesh.new()
    bm.from_mesh(copy.data)
    bm.verts.ensure_lookup_table()
    victims = [bm.verts[i] for i in doomed if i < len(bm.verts)]
    bmesh.ops.delete(bm, geom=victims, context="VERTS")
    bm.to_mesh(copy.data)
    bm.free()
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
    bm = bmesh.new()
    bm.from_mesh(copy.data)
    boundary = [e for e in bm.edges if len(e.link_faces) == 1]
    log("open boundary edges after cuts", len(boundary))
    if boundary:
        bmesh.ops.holes_fill(bm, edges=boundary, sides=0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(copy.data)
        copy.data.update()
        remaining = sum(1 for e in bm.edges if len(e.link_faces) == 1)
        log("boundary edges after capping", remaining)
    bm.free()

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
        export_cameras=False, export_lights=False)

    meshes = [o for o in keep if o.type == "MESH"]
    tris = sum(len(o.data.polygons) for o in meshes)
    verts = sum(len(o.data.vertices) for o in meshes)
    verify_glb(args.out, allowed_meshes)
    log("EXPORTED", args.out, "meshes", len(meshes), "verts", verts, "tris", tris)
    log("RESULT", "meshes=%d verts=%d tris=%d" % (len(meshes), verts, tris))


if __name__ == "__main__":
    main()
