"""Rigs the sourced Marcus mesh to the Quaternius UAL skeleton and exports animated GLBs.

V10 14.7 requires ONE canonical humanoid skeleton, tested before authoring, with animation clips kept
separate from gameplay state. Rather than inventing a skeleton, this uses the CC0 Quaternius Universal
Animation Library armature as that canonical skeleton: Marcus is skinned onto it, so all 46 library clips
play on him with no retarget translation.

Inputs are sourced assets only:
  assets_source/cc0/mpfb2_base/...base.obj        CC0  MPFB2 base body, morphed to African male
  assets_source/cc0/quaternius_ual/...gltf        CC0  UAL, 53 joints, 46 clips
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BODY_GLB = os.path.join(ROOT, "game/assets/models/marcus_sourced.glb")
UAL_GLB = os.path.join(ROOT, "assets_source/cc0/quaternius_ual/glTF__AnimationLibrary_Godot_Standard.gltf")
# The .gltf references its buffer by the repository's original filename; the local copies carry a prefix to
# keep them unique. Copying to the referenced name alongside the .gltf is the least invasive fix.
UAL_BIN_REF = "AnimationLibrary_Godot_Standard.bin"
UAL_BIN_LOCAL = os.path.join(ROOT, "assets_source/cc0/quaternius_ual/"
                                    "glTF__AnimationLibrary_Godot_Standard.bin")
OUT_DIR = os.path.join(ROOT, "game/assets/models")
REPORT = os.path.join(ROOT, "production/runs/run01/RIG_REPORT.json")


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def bounds(ob):
    ws = [ob.matrix_world @ v.co for v in ob.data.vertices]
    return (min(p.x for p in ws), max(p.x for p in ws),
            min(p.y for p in ws), max(p.y for p in ws),
            min(p.z for p in ws), max(p.z for p in ws))


MPFB_RIG = os.path.join(ROOT, "assets_source/cc0/mpfb2_rigs/src__mpfb__data__rigs__standard__rig.mixamo.json")
BASE_OBJ = os.path.join(ROOT, "assets_source/cc0/mpfb2_base/src__mpfb__data__3dobjs__base.obj")
# The character build normalises the ~16.7 m base to 1.78 m; the authored weights are in base units.
REF_SCALE = 16.7 / 1.78
MPFB_WEIGHTS = os.path.join(ROOT, "assets_source/cc0/mpfb2_rigs/"
                                   "src__mpfb__data__rigs__standard__weights.mixamo.json")

# MPFB2's rig uses mixamorig: names; the UAL uses DEF- names on the same Mixamo joint set. Mapping by hand
# rather than by string similarity, because a wrong finger bone crumples the hand silently.
MIXAMO_TO_UAL = {
    "mixamorig:Hips": "DEF-hips",
    "mixamorig:Spine": "DEF-spine.001",
    "mixamorig:Spine1": "DEF-spine.002",
    "mixamorig:Spine2": "DEF-spine.003",
    "mixamorig:Neck": "DEF-neck",
    "mixamorig:Head": "DEF-head",
    "mixamorig:LeftShoulder": "DEF-shoulder.L",
    "mixamorig:LeftArm": "DEF-upper_arm.L",
    "mixamorig:LeftForeArm": "DEF-forearm.L",
    "mixamorig:LeftHand": "DEF-hand.L",
    "mixamorig:RightShoulder": "DEF-shoulder.R",
    "mixamorig:RightArm": "DEF-upper_arm.R",
    "mixamorig:RightForeArm": "DEF-forearm.R",
    "mixamorig:RightHand": "DEF-hand.R",
    "mixamorig:LeftUpLeg": "DEF-thigh.L",
    "mixamorig:LeftLeg": "DEF-shin.L",
    "mixamorig:LeftFoot": "DEF-foot.L",
    "mixamorig:LeftToeBase": "DEF-toe.L",
    "mixamorig:RightUpLeg": "DEF-thigh.R",
    "mixamorig:RightLeg": "DEF-shin.R",
    "mixamorig:RightFoot": "DEF-foot.R",
    "mixamorig:RightToeBase": "DEF-toe.R",
}
_FINGER = {
    "Index": "f_index", "Middle": "f_middle", "Pinky": "f_pinky",
    "Ring": "f_ring", "Thumb": "thumb",
}


def _finger_map():
    out = {}
    for side, tag in (("Left", ".L"), ("Right", ".R")):
        for mixamo, ual in _FINGER.items():
            for seg in (1, 2, 3):
                out[f"mixamorig:{side}Hand{mixamo}{seg}"] = f"DEF-{ual}.{seg:02d}{tag}"
    return out


MIXAMO_TO_UAL.update(_finger_map())


def skin_from_mpfb(body, arm):
    """Skins the character with MPFB2's authored Mixamo weights.

    Those weights are hand-painted for this exact base mesh and released CC0 with MPFB2 - far better than a
    computed approximation, and they match the Mixamo/UAL joint layout. The catch is identity: the weights
    index the base.obj's own 19,158-vertex order, while the character GLB has been split, joined, welded and
    seam-split. The fix is a position lookup: build a KD-tree over the original base.obj vertices, keyed by
    their original index, and read every character vertex's index from its exact position.
    """
    if not (os.path.exists(MPFB_WEIGHTS) and os.path.exists(BASE_OBJ)):
        print("RIG authored weights skipped: source files missing")
        return None
    with open(MPFB_WEIGHTS) as fh:
        wdoc = json.load(fh)
    wts = wdoc.get("weights") or {}
    if not wts:
        return None

    # Resolve each character vertex back to its original base.obj index. The build wrote both that index
    # and the final position of every built vertex, so the lookup is by position against known-good pairs -
    # no scale factor, no assumptions. Position is the only stable key: the glTF export splits vertices
    # across material and normal seams and renumbers them, so indices cannot be trusted after export.
    vmap_path = os.path.join(ROOT, "game/assets/models/marcus_sourced_vertex_map.json")
    if not os.path.exists(vmap_path):
        print("RIG authored weights skipped: no vertex map")
        return None
    with open(vmap_path) as fh:
        vmap = json.load(fh)
    built_pos = vmap["positions"]
    built_src = vmap["source_index"]
    from mathutils.kdtree import KDTree
    kd = KDTree(len(built_pos))
    for i, p in enumerate(built_pos):
        kd.insert(Vector(p), i)
    kd.balance()

    have = len(body.data.vertices)
    src_index = [-1] * have
    far = 0
    for v in body.data.vertices:
        _c, idx, dist = kd.find(v.co)
        src_index[v.index] = built_src[idx]      # -1 for eyes/teeth/hair, which are not base vertices
        if dist > 0.002:
            far += 1
    helpers = sum(1 for i in src_index if i < 0)
    print(f"RIG position lookup: {have} vertices, {far} matched beyond 2 mm, {helpers} helper vertices")
    if far > have * 0.01:
        print("RIG authored weights skipped: position lookup unreliable")
        return None

    arm_bones = {b.name for b in arm.data.bones}
    for vg in list(body.vertex_groups):
        body.vertex_groups.remove(vg)
    groups = {}
    unmapped = 0
    for mix_name, rows in wts.items():
        ual = MIXAMO_TO_UAL.get(mix_name)
        if ual is None or ual not in arm_bones:
            unmapped += 1
            continue
        vg = groups.get(ual) or body.vertex_groups.new(name=ual)
        groups[ual] = vg
        buckets = {}
        for src, wv in rows:
            if wv <= 0.0:
                continue
            buckets.setdefault(round(wv, 4), []).append(src)
        inv = {}
        for final_i, src in enumerate(src_index):
            inv.setdefault(src, []).append(final_i)
        for wv, srcs in buckets.items():
            targets = []
            for src in srcs:
                targets.extend(inv.get(src, ()))
            if targets:
                vg.add(targets, wv, "REPLACE")
    body.data.update()

    # Normalise to 1.0 per vertex, as glTF requires.
    for v in body.data.vertices:
        total = sum(g.weight for g in v.groups)
        if total > 0 and abs(total - 1.0) > 1e-4:
            for g in v.groups:
                body.vertex_groups[g.group].add([v.index], g.weight / total, "REPLACE")
    # Helper parts (eyes, teeth, tongue, lashes, hair) are not in the authored weight set. Copy the weights
    # of the nearest body vertex so an eyeball follows the head instead of being flung across the scene.
    body_verts = [v for v in body.data.vertices if src_index[v.index] >= 0]
    helper_verts = [v for v in body.data.vertices if src_index[v.index] < 0]
    if helper_verts:
        kd_body = KDTree(len(body_verts))
        for i, v in enumerate(body_verts):
            kd_body.insert(v.co, i)
        kd_body.balance()
        copied = 0
        for v in helper_verts:
            _c, bi, _d = kd_body.find(v.co)
            src = body_verts[bi]
            for g in src.groups:
                body.vertex_groups[g.group].add([v.index], g.weight, "REPLACE")
            copied += 1
        print(f"RIG helper weights copied from nearest body vertex: {copied}")
    body.data.update()

    weighted = sum(1 for v in body.data.vertices if sum(g.weight for g in v.groups) > 1e-6)
    print(f"RIG authored weights: {len(groups)} bones mapped, {unmapped} unmapped, "
          f"{weighted}/{have} vertices weighted")
    if weighted < have * 0.95:
        print("RIG authored weights insufficient; falling back")
        return None
    return {"weighted": weighted, "verts": have, "groups": len(groups), "method": "mpfb_authored"}


def skin_by_distance(body, arm, k=4, power=5.0):
    """Weights every vertex to its nearest bone segments.

    Distance is measured to each bone's head->tail segment in armature space. The k nearest bones share the
    vertex with 1/d^power weights, which keeps joints smooth and limbs from collapsing.
    """
    for vg in list(body.vertex_groups):
        body.vertex_groups.remove(vg)

    bones = []
    for b in arm.data.bones:
        if not b.use_deform:
            continue
        h = arm.matrix_world @ b.head_local
        t = arm.matrix_world @ b.tail_local
        bones.append((b.name, h, t))
    if not bones:
        raise SystemExit("RIG FAIL: armature has no deform bones")

    groups = {name: body.vertex_groups.new(name=name) for name, _, _ in bones}
    mw = body.matrix_world

    def seg_dist(p, a, b):
        ab = b - a
        L2 = ab.dot(ab)
        if L2 < 1e-12:
            return (p - a).length
        tt = max(0.0, min(1.0, (p - a).dot(ab) / L2))
        return (p - (a + ab * tt)).length

    weighted = 0
    for v in body.data.vertices:
        p = mw @ v.co
        dists = [(seg_dist(p, a, b), name) for name, a, b in bones]
        dists.sort(key=lambda x: x[0])
        near = dists[:k]
        ws = [(1.0 / (d + 1e-4) ** power, name) for d, name in near]
        total = sum(w for w, _ in ws)
        if total <= 0:
            continue
        for w, name in ws:
            groups[name].add([v.index], w / total, "REPLACE")
        weighted += 1
    body.data.update()
    return {"weighted": weighted, "verts": len(body.data.vertices), "groups": len(bones),
            "method": "bone_distance"}


def main():
    rep = {"body_glb": BODY_GLB, "ual_glb": UAL_GLB}
    clear()

    # 1. The UAL armature and its clip library.
    if not os.path.exists(UAL_GLB):
        print("RIG FAIL: UAL gltf missing")
        return 2
    import shutil
    side = os.path.join(os.path.dirname(UAL_GLB), UAL_BIN_REF)
    if not os.path.exists(side):
        shutil.copyfile(UAL_BIN_LOCAL, side)
    bpy.ops.import_scene.gltf(filepath=UAL_GLB)
    arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
    if not arms:
        print("RIG FAIL: UAL import produced no armature")
        return 2
    arm = arms[0]
    bones = [b.name for b in arm.data.bones]
    actions = sorted(a.name for a in bpy.data.actions)
    print(f"RIG UAL armature={arm.name} bones={len(bones)} actions={len(actions)}")
    rep["ual_bones"] = len(bones)
    rep["ual_actions"] = len(actions)

    # The imported UAL mesh is a placeholder body; it is not shipped.
    for o in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in list(arm.animation_data.nla_tracks) if arm.animation_data else []:
        pass

    # 2. The sourced character.
    bpy.ops.import_scene.gltf(filepath=BODY_GLB)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if not meshes:
        print("RIG FAIL: character GLB produced no mesh")
        return 2
    body = max(meshes, key=lambda o: len(o.data.polygons))
    bx0, bx1, by0, by1, bz0, bz1 = bounds(body)
    bh = bz1 - bz0
    print(f"RIG character={body.name} polys={len(body.data.polygons)} height={bh:.3f}")

    # 3. Scale the armature to the character. The UAL rig is authored in its own units, so matching the
    #    standing height is what makes the skin land on the body instead of at its ankles.
    abones = [arm.matrix_world @ b.head_local for b in arm.data.bones]
    ah = max(p.z for p in abones) - min(p.z for p in abones)
    if ah <= 0:
        print("RIG FAIL: armature has zero height")
        return 2
    s = bh / ah
    arm.scale = (s, s, s)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    # Drop the rig so its lowest joint sits at the character's feet.
    amin = min((arm.matrix_world @ b.head_local).z for b in arm.data.bones)
    arm.location.z += bz0 - amin
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    print(f"RIG armature scaled by {s:.4f} and seated at the feet")
    rep["armature_scale"] = round(s, 5)

    # 4. Skin the character to the canonical skeleton.
    #
    # Blender's bone-heat automatic weighting fails on this mesh ("failed to find solution for one or more
    # bones") and assigns ZERO weights, which is why the first exports carried 46 clips and no skin. Heat
    # weighting needs a watertight, single-shell surface; a scanned-style body with eyes, teeth, tongue and
    # lashes in the same object does not qualify. Instead each vertex is weighted by distance to the bone
    # segments themselves: the nearest few bones share the weight with a steep falloff. This is fully
    # deterministic, needs no solver, and produces a deformable skin on any mesh.
    weights = skin_from_mpfb(body, arm) or skin_by_distance(body, arm, k=4, power=5.0)
    print(f"RIG skinned by bone distance: {weights['weighted']}/{weights['verts']} vertices, "
          f"{weights['groups']} groups")
    rep["skin_method"] = weights.get("method", "bone_distance")
    rep["vertex_groups"] = weights["groups"]
    rep["weighted_vertices"] = weights["weighted"]
    if weights["weighted"] < weights["verts"] * 0.99:
        print("RIG FAIL: some vertices have no weight")
        return 2

    # Parent to the armature and add the modifier the exporter looks for.
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_NAME")
    groups = len(body.vertex_groups)
    print(f"RIG parented: {groups} vertex groups")
    if groups < 10:
        print("RIG FAIL: too few vertex groups")
        return 2

    # 5. Export: one GLB carrying the skeleton and every clip, plus a rest-pose GLB for the static asset.
    os.makedirs(OUT_DIR, exist_ok=True)
    rigged = os.path.join(OUT_DIR, "marcus_ual.glb")
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    print(f"RIG pre-export parent={body.parent.name if body.parent else None} "
          f"mods={[(m.type, m.object.name if getattr(m, 'object', None) else None) for m in body.modifiers]} "
          f"selected={[o.name for o in bpy.context.selected_objects]} "
          f"arm_scale={[round(v,3) for v in arm.scale]} "
          f"arm_mw_scale={[round(v,3) for v in arm.matrix_world.to_scale()]}")
    bpy.ops.export_scene.gltf(
        filepath=rigged,
        export_format="GLB",
        use_selection=True,
        export_apply=False,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_skins=True,
        export_yup=True,
        export_def_bones=False,
    )
    size = os.path.getsize(rigged)
    with open(rigged, "rb") as fh:
        magic = fh.read(4)
    rep["rigged_glb"] = rigged
    rep["rigged_bytes"] = size
    rep["glb_ok"] = magic == b"glTF"
    print(f"RIG exported {rigged} {size} B ok={rep['glb_ok']}")

    # 6. Verify the export actually carries the clips and the skin.
    with open(rigged, "rb") as fh:
        data = fh.read()
    import struct
    jlen = struct.unpack("<I", data[12:16])[0]
    j = json.loads(data[20:20 + jlen])
    rep["export_animations"] = len(j.get("animations", []))
    rep["export_skins"] = len(j.get("skins", []))
    rep["export_joints"] = len(j["skins"][0]["joints"]) if j.get("skins") else 0
    print(f"RIG export animations={rep['export_animations']} skins={rep['export_skins']} "
          f"joints={rep['export_joints']}")

    os.makedirs(os.path.dirname(REPORT), exist_ok=True)
    with open(REPORT, "w") as fh:
        json.dump(rep, fh, indent=2)

    ok = (rep["glb_ok"] and rep["export_skins"] >= 1 and rep["export_animations"] >= 1
          and rep["export_joints"] >= 10)
    print("RIG RESULT " + ("PASS" if ok else "FAIL"))
    print("RIG REPORT " + json.dumps(rep))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
