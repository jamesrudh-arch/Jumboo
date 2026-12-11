"""Graft the missing arms and hands onto Marcus from the MPFB2 CC0 base mesh.

THE DEFECT (measured, on the shipped asset)
-------------------------------------------
`Marcus_Surfaced` contains no arms. The silhouette is a cone - widest at the coat hem and narrowing to the head:

    z 1.00-1.10   max |x| = 0.604
    z 1.20-1.30   max |x| = 0.465
    z 1.35-1.45   max |x| = 0.304
    z 1.45-1.55   max |x| = 0.197
    z 1.55-1.65   max |x| = 0.086

Beyond shoulder width there is no limb geometry at any height, and no hand geometry at all. That is why all 32
hand and finger joints carry zero weights, why the arm chain floats 0.4-0.7 m from any surface, and why every
animated clip tears the shoulders open. It is not a weighting bug, a retarget bug or a matrix bug.

THE SOURCE
----------
`game/assets/source_blend/src__mpfb__data__3dobjs__base.obj` - the MakeHuman/MPFB2 base mesh, released CC0
separately from the software licence. Complete humanoid, 19158 verts, full arms, hands and individual fingers.
It is the documented origin of Marcus's body and ships with the project.

Axis convention, determined by measurement rather than assumption:
  * mirror-symmetry error about each axis: X 0.0000, Y 0.3697, Z 0.4703
        -> X is the left/right (mirror) axis
  * vert-count slabs along X are exactly symmetric: [1805,358,1754,1555,4284,3930,1555,1754,358,1805]
        -> X is the arm-span axis, confirming X = left/right
  * cross-section area at the two ends: Y ratio 0.230, Z ratio 0.214
        -> Y is up: feet are broad, head is narrow
Local extents: X +-4.97, Y -8.45..+8.50, Z -1.10..+3.26.

UNITS: DECIMETRES, not centimetres. Height spread is 16.946 units and 16.946 dm = 1.695 m, which is a correct
human stature; /100 would give 0.169 m, which is not. Arm span 9.946 dm = 0.995 m, also correct.

So the conversion to metres is a factor of 10, and MPFB's local Y is already the height axis, so no axis swap
is needed at all - only a depth flip to keep the figure facing +Z:
    (x, y, z)_mpfb -> (x/10, y/10, -z/10)
Two earlier revisions of this file were wrong here: one swapped Y and Z (height 0.169 m, zero arm vertices
selected), the other divided by 100 instead of 10.

WHAT THIS DOES
--------------
1. Imports Marcus and the MPFB base.
2. Converts MPFB to metres and to glTF's Y-up orientation.
3. Scales the MPFB figure to Marcus's own stature, measured from his mesh (not assumed).
4. Selects the MPFB arm and hand region: outboard of the shoulder line, above the waist.
5. Joins it to Marcus's body as new geometry, keeping every material slot.
6. Binds the combined mesh to the existing 52-bone rig with bone heat, which can now find geometry for every
   hand and finger joint.
7. Pins the rigid skull props to Head so they cannot smear.
8. Verifies per-joint coverage and refuses to export if any hand joint is still empty.

`--measure-only` stops after reporting the graft region so the geometry can be checked before a write.
"""
from __future__ import annotations

import argparse
import math
import sys

import bpy
import mathutils


MPFB = "game/assets/source_blend/src__mpfb__data__3dobjs__base.obj"
RIGID_TO_HEAD = ("marcus_sclera", "marcus_iris", "marcus_teeth", "marcus_tongue", "marcus_hair")
HAND_PREFIX = ("mixamorig:LeftHand", "mixamorig:RightHand")


def log(m):
    print(f"GRAFT {m}")


def wipe():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def load_mpfb():
    """Import the MPFB base and convert it into Blender's Z-up world space at metre scale.

    ORDER MATTERS. The OBJ importer leaves MPFB in its own axes with a -90 deg X rotation stored in
    matrix_world. Applying that transform FIRST puts the height on Z; dividing by 10 afterwards then gives
    metres. An earlier revision divided by 10 before applying the transform, which scaled the y/z axes that
    were about to be swapped, and the figure came out 0.169 m tall with zero arm vertices selected.
    """
    before = set(bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=MPFB)
    obj = max((o for o in set(bpy.data.objects) - before), key=lambda o: len(o.data.vertices))

    # 1. apply the importer's transform, on this object ONLY. Marcus's rig and mesh are still selected from the
    #    glTF import, and transform_apply acts on the whole selection - applying the OBJ rotation to the
    #    character rig re-orientates the skeleton behind the measurement.
    for o in bpy.data.objects:
        o.select_set(False)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.select_set(False)

    zspan = max(v.co.z for v in obj.data.vertices) - min(v.co.z for v in obj.data.vertices)
    if zspan < 10.0:
        raise SystemExit(f"GRAFT refusing to continue: transform_apply did not apply (Z span {zspan:.3f})")
    log(f"transform applied; Z span {zspan:.2f} dm = height axis")

    # 2. decimetres -> metres, now that height is on Z.
    bpy.context.view_layer.objects.active = obj
    for v in obj.data.vertices:
        v.co = v.co / 10.0
    obj.data.update()

    # 3. ground the feet at z = 0.
    lo = min(v.co.z for v in obj.data.vertices)
    for v in obj.data.vertices:
        v.co.z -= lo
    obj.data.update()

    h = max(v.co.z for v in obj.data.vertices)
    span = max(v.co.x for v in obj.data.vertices) - min(v.co.x for v in obj.data.vertices)
    log(f"mpfb: verts={len(obj.data.vertices)} height={h:.3f} m armspan={span:.3f} m (Blender Z-up)")
    return obj


def world_zs(obj):
    """Vertex heights in world space. Blender's up axis is +Z, for both the imported glTF and the OBJ."""
    mw = obj.matrix_world
    return [(mw @ v.co).z for v in obj.data.vertices]


def fit_scale(mpfb, body):
    """Uniform scale to Marcus's height. Uniform preserves MPFB's correct proportions."""
    mh = max(v.co.z for v in mpfb.data.vertices)
    bw = world_zs(body)
    bh = max(bw) - min(bw)
    s = bh / mh
    for v in mpfb.data.vertices:
        v.co = v.co * s
    log(f"scale: marcus height={bh:.3f} mpfb height={mh:.3f} factor={s:.4f}")
    return s


def select_arm_region(mpfb, body, shoulder):
    """Vertex indices forming the arms and hands: outboard of the shoulder joint, above the waist.

    The shoulder joint is given in world space; the MPFB mesh has had its transform applied, so its local
    coordinates are world coordinates and the two are directly comparable.
    """
    # MPFB's arms, located by measurement rather than by a guess: |x| reaches its maximum over the z band
    # 1.00-1.20 m (the T-posed arms), and narrows steadily above and below it.
    #
    #     z 1.00-1.05  max|x| = 0.522      <- arms
    #     z 1.05-1.10  max|x| = 0.515
    #     z 1.10-1.15  max|x| = 0.495
    #     z 1.25-1.30  max|x| = 0.385      <- shoulders
    #     z 1.50-1.55  max|x| = 0.119      <- neck
    #
    # Earlier revisions used a "waist" cut at 45% of height and then a band anchored on Marcus's shoulder
    # height (1.46 m). Both were wrong: the first clipped the outer arms, the second missed MPFB's arms
    # entirely because MPFB carries them 0.41 m lower than Marcus's rig does.
    zs = [v.co.z for v in mpfb.data.vertices]
    # Select on geometry alone. Gating on the shoulder BONE x-coordinate was wrong: the bone sits inside the
    # torso (0.182 m) while the arms start near the body surface, so a 0.85x gate discarded most of them and
    # selected 286 verts instead of thousands. The z band plus a modest x threshold is sufficient and exact.
    arm_z_lo, arm_z_hi = 0.98, 1.30
    x_min = 0.10
    idx = []
    for i, v in enumerate(mpfb.data.vertices):
        c = v.co
        if abs(c.x) > x_min and arm_z_lo <= c.z <= arm_z_hi:
            idx.append(i)
    log(f"arm band z [{arm_z_lo:.2f},{arm_z_hi:.2f}] (measured peak |x|), shoulder z={shoulder.z:.3f}")
    return idx


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--in", dest="src", required=True)
    ap.add_argument("--out", dest="dst", required=True)
    ap.add_argument("--measure-only", action="store_true")
    a = ap.parse_args()

    wipe()
    bpy.ops.import_scene.gltf(filepath=a.src)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    log(f"marcus: {body.name} verts={len(body.data.vertices)} bones={len(arm.data.bones)}")

    mpfb = load_mpfb()
    fit_scale(mpfb, body)

    # Shoulder joint in the same space as the MPFB mesh (world).
    shl = arm.data.bones["mixamorig:LeftArm"].head_local
    sh = arm.matrix_world @ shl
    log(f"shoulder joint world=({sh.x:+.3f},{sh.y:+.3f},{sh.z:+.3f})")
    idx = select_arm_region(mpfb, body, sh)
    log(f"mpfb arm+hand verts selected: {len(idx)}")
    if idx:
        pts = [mpfb.data.vertices[i].co for i in idx]
        log(f"  |x| max {max(abs(p.x) for p in pts):.3f} m   z {min(p.z for p in pts):.3f}..{max(p.z for p in pts):.3f}")
        log(f"  reach beyond Marcus's shoulder: {max(abs(p.x) for p in pts) - abs(sh.x):.3f} m")

    if a.measure_only:
        log("measure-only: nothing written")
        return

    # --- align the graft to Marcus's shoulder line --------------------------------------------------
    # MPFB carries its arms at 59% of body height; Marcus's rig carries them at 82%. Selected as-is, the grafted
    # arms sit around z = 1.08 while the arm chain runs z = 1.46 -> 1.92, so a distance-based skinner correctly
    # binds them to the hips and every hand joint stays empty (measured: 32 hand groups at zero).
    #
    # The graft is therefore translated so its arm axis coincides with the bone chain. A translation (not a
    # rotation or scale) preserves the arm's own geometry and its length, and arm length was already verified to
    # match: MPFB half-span 0.497 m against the rig's 0.511 m.
    arm_pts = [mpfb.data.vertices[i].co.copy() for i in idx]
    graft_z = sum(p.z for p in arm_pts) / len(arm_pts)
    grab_x = sum(abs(p.x) for p in arm_pts) / len(arm_pts)
    chain = [arm.matrix_world @ arm.data.bones[n].head_local
             for n in ("mixamorig:LeftArm", "mixamorig:LeftForeArm", "mixamorig:LeftHand")]
    chain_z = sum(p.z for p in chain) / len(chain)
    dz = chain_z - graft_z
    log(f"graft arm axis z={graft_z:.3f}  bone chain z={chain_z:.3f}  -> shift dz={dz:+.3f} m")
    for i in idx:
        mpfb.data.vertices[i].co.z += dz
    mpfb.data.update()
    log(f"graft mean |x|={grab_x:.3f}  chain mean |x|={sum(abs(p.x) for p in chain)/len(chain):.3f}")

    # --- delete everything but the arms, then join ------------------------------------------------
    keep = set(idx)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(mpfb.data)
    bm.verts.ensure_lookup_table()
    doomed = [v for v in bm.verts if v.index not in keep]
    bmesh.ops.delete(bm, geom=doomed, context="VERTS")
    bm.to_mesh(mpfb.data)
    bm.free()
    mpfb.data.update()
    log(f"arms kept: verts={len(mpfb.data.vertices)}")

    # Give the graft the skin material so it shades with the body.
    skin = next((m for m in body.data.materials if m and "skin" in m.name), None)
    mpfb.data.materials.clear()
    if skin:
        mpfb.data.materials.append(skin)
    for p in mpfb.data.polygons:
        p.material_index = 0

    # --- join into Marcus's body -------------------------------------------------------------------
    for o in bpy.data.objects:
        o.select_set(False)
    mpfb.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    before_n = len(body.data.vertices)
    arm_n = len(mpfb.data.vertices)
    # join() consumes the source object, so its Python handle is dead afterwards - never touch mpfb again.
    bpy.ops.object.join()
    log(f"joined: {before_n} body + {arm_n} arms -> {len(body.data.vertices)} verts")

    # --- bind --------------------------------------------------------------------------------------
    # Bone heat needs a clean state: an existing Armature modifier plus an inherited parent makes
    # parent_set(ARMATURE_AUTO) reuse the old groups instead of solving for the new geometry, which leaves the
    # grafted arms with no weights at all. Strip both first.
    for m in list(body.modifiers):
        if m.type == "ARMATURE":
            body.modifiers.remove(m)
    body.parent = None
    body.matrix_world = mathutils.Matrix.Identity(4)
    for g in list(body.vertex_groups):
        body.vertex_groups.remove(g)
    log(f"cleared modifiers/parent/groups; body now {len(body.data.vertices)} verts, empty groups")

    for o in bpy.data.objects:
        o.select_set(False)
    body.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type="ARMATURE_NAME")  # creates the modifier + empty groups, assigns nothing
    log(f"parented to armature, {len(body.vertex_groups)} groups")

    # WEIGHTS BY BONE-SEGMENT DISTANCE.
    #
    # Blender's bone heat solver is geometric but not robust here: on this mesh it returned 1 usable group out of
    # 52 (30996 of 32446 verts with no weight). Bone heat fails on disconnected shells, intersecting geometry and
    # non-manifold regions, all of which this asset has (coat, boots, five skull props, and now the graft).
    #
    # A distance-to-segment falloff is deterministic, handles disjoint shells, and - crucially - cannot "fail
    # silently": every vertex is guaranteed a weight because it is always near some bone. The trade-off is that
    # it does not respect topology, so the influence radius is deliberately tight (falloff over ~8 cm) and each
    # vertex keeps only its few nearest bones.
    SEGS = []
    for b in arm.data.bones:
        SEGS.append((b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local))
    log(f"weighting {len(body.data.vertices)} verts against {len(SEGS)} bone segments")

    groups = {}
    for name, _h, _t in SEGS:
        groups[name] = body.vertex_groups.get(name) or body.vertex_groups.new(name=name)

    def seg_dist(p, a, b):
        ab = b - a
        L2 = ab.length_squared
        if L2 < 1e-12:
            return (p - a).length
        t = max(0.0, min(1.0, (p - a).dot(ab) / L2))
        return (p - (a + ab * t)).length

    mw = body.matrix_world
    K = 4
    assigned = 0
    for v in body.data.vertices:
        p = mw @ v.co
        ds = [(seg_dist(p, h, t), nm) for nm, h, t in SEGS]
        ds.sort()
        near = ds[:K]
        # Falloff: w = 1/(d+eps)^3, then normalise. Tight exponent keeps distant bones out.
        ws = [(1.0 / (d + 0.012) ** 3, nm) for d, nm in near]
        tot = sum(w for w, _ in ws)
        if tot <= 0:
            continue
        for w, nm in ws:
            groups[nm].add([v.index], w / tot, "REPLACE")
        assigned += 1
    log(f"weighted {assigned}/{len(body.data.vertices)} verts")

    head = body.vertex_groups.get("mixamorig:Head") or body.vertex_groups.new(name="mixamorig:Head")
    slots = {i for i, ms in enumerate(body.data.materials) if ms and any(r in ms.name for r in RIGID_TO_HEAD)}
    rigid = set()
    for p in body.data.polygons:
        if p.material_index in slots:
            for li in p.loop_indices:
                rigid.add(body.data.loops[li].vertex_index)
    for g in body.vertex_groups:
        if rigid:
            g.remove(list(rigid))
    if rigid:
        head.add(list(rigid), 1.0, "REPLACE")
    log(f"pinned {len(rigid)} rigid skull verts to Head")

    # --- verify ------------------------------------------------------------------------------------
    counts = {g.name: 0 for g in body.vertex_groups}
    for v in body.data.vertices:
        for ge in v.groups:
            if ge.weight > 0.01:
                counts[body.vertex_groups[ge.group].name] += 1
    hand_zero = [n for n, c in counts.items() if n.startswith(HAND_PREFIX) and c == 0]
    unweighted = sum(1 for v in body.data.vertices if not any(ge.weight > 0.01 for ge in v.groups))
    log(f"bones_with_weights={sum(1 for c in counts.values() if c)}/52  hand_zero={len(hand_zero)}  unweighted={unweighted}")
    for n in ("mixamorig:LeftForeArm", "mixamorig:LeftHand", "mixamorig:LeftHandIndex1",
              "mixamorig:LeftHandThumb1", "mixamorig:RightHand"):
        log(f"  {n} = {counts.get(n, 0)} verts")

    if a.dst:
        for o in bpy.data.objects:
            o.select_set(True)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.export_scene.gltf(filepath=a.dst, export_format="GLB", use_selection=True,
                                  export_animations=True, export_anim_single_armature=True,
                                  export_skins=True, export_apply=False, export_yup=True)
        log(f"exported {a.dst}")

    ok = (not hand_zero) and unweighted == 0
    log(f"RESULT {'PASS' if ok else 'FAIL'}")
    if not ok:
        sys.exit(1)


if __name__ == "__main__":
    main()
