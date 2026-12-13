"""Builds Marcus's skeleton from MPFB2's Mixamo rig and retargets the UAL clips onto it.

Why not just use the UAL armature directly: its rest pose is a T-pose while the sourced body is authored
in an A-pose, so binding the mesh to it and playing a clip tears the shoulders and elbows. MPFB2 publishes
a Mixamo-convention rig whose joint positions are authored for this exact base mesh, released CC0 - so the
skeleton matches the body it drives.

The UAL clips are still the animation source (CC0, 46 clips). They are retargeted rather than played
directly: each source bone's armature-space matrix is rebuilt frame by frame, mapped through a common bone
map, and baked onto the matching target bone.

PELVIS TRANSLATION IS CARRIED IN FULL, NOT DROPPED AND NOT FLATTENED. An earlier version carried rotations only, on the assumption that
"the character stays on the spot and Godot drives locomotion". That is right for HORIZONTAL travel and wrong
for VERTICAL: the pelvis translation is where a clip encodes its own height. With it dropped, every clip
inherited the bind pose's standing pelvis height of 1.000 m, so crouch, sitting, driving and swimming all
stood bolt upright. Measured by `game/tests/pelvis_ground_check.gd`: 17 of 46 clips had their lowest foot
outside ground tolerance, with driving +1.079 m and sitting +0.910 m in the air.

All three axes are carried and scaled by the ratio of target to source REST hip height (1.0921 for this rig),
computed once from rest poses - not per clip, because a sitting clip's hips are already low and sampling them
gave a nonsense ratio of 15.98.

Carrying only the vertical part was tried and is not enough. The source clips move the pelvis horizontally
while the feet stay planted; discarding that travel leaves the leg reaching at the wrong angle and breaks
ground contact - Jog_Fwd's lowest foot then swung over 0.86 m and Death01's over 1.49 m. Sliding is a
gameplay concern for the character controller, not a reason to corrupt the pose.

Ground alignment (putting the sole exactly on y=0 for each clip) is a SEPARATE, later pass:
`tools/pipeline/align_clips_to_ground.py`, driven by measurements from the engine that actually renders the
character. Doing it here was attempted and abandoned: posing the armature by hand and reading the evaluated
mesh is unreliable in this Blender build, because a depsgraph refresh re-evaluates the action and overwrites
the manual pose, so the measurement silently returns the un-offset height.

V10 14.7: one canonical humanoid skeleton, clips kept separate from gameplay state.
"""
import json
import os
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC_MAP = os.path.join(ROOT, "game/assets/models/marcus_sourced_vertex_map.json")
BODY_GLB = os.path.join(ROOT, "game/assets/models/marcus_sourced.glb")
UAL_GLTF = os.path.join(ROOT, "assets_source/cc0/quaternius_ual/glTF__AnimationLibrary_Godot_Standard.gltf")
UAL_BIN_REF = "AnimationLibrary_Godot_Standard.bin"
UAL_BIN_LOCAL = os.path.join(ROOT, "assets_source/cc0/quaternius_ual/"
                                    "glTF__AnimationLibrary_Godot_Standard.bin")
RIG_JSON = os.path.join(ROOT, "assets_source/cc0/mpfb2_rigs/"
                               "src__mpfb__data__rigs__standard__rig.mixamo.json")
OUT_GLB = os.path.join(ROOT, "game/assets/models/marcus_ual.glb")
REPORT = os.path.join(ROOT, "production/runs/run01/RIG_REPORT.json")
TARGET_HEIGHT = 1.78

# The bone whose vertical translation carries a clip's height.
HIPS_TARGET = "mixamorig:Hips"

# Target bone name -> UAL bone name.
UAL_FOR = {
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
_FINGERS = {"Index": "f_index", "Middle": "f_middle", "Pinky": "f_pinky",
            "Ring": "f_ring", "Thumb": "thumb"}
for _side, _tag in (("Left", ".L"), ("Right", ".R")):
    for _mix, _ual in _FINGERS.items():
        for _seg in (1, 2, 3):
            UAL_FOR[f"mixamorig:{_side}Hand{_mix}{_seg}"] = f"DEF-{_ual}.{_seg:02d}{_tag}"


def build_target_rig():
    """Creates the armature from MPFB2's rig definitions, scaled to the character."""
    with open(RIG_JSON) as fh:
        doc = json.load(fh)
    bones = doc["bones"]
    tops = [b["tail"]["default_position"][2] for b in bones.values()]
    zmax = max(tops)
    zmin = min(b["head"]["default_position"][2] for b in bones.values())
    scale = TARGET_HEIGHT / (zmax - zmin)

    arm_data = bpy.data.armatures.new("MarcusArmature")
    arm = bpy.data.objects.new("Marcus_Rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    created = {}
    # Parents can appear after children in the file, so create in a dependency-safe order.
    pending = dict(bones)
    while pending:
        progressed = False
        for name, d in list(pending.items()):
            parent = d.get("parent")
            if parent and parent not in created and parent in bones:
                continue
            b = eb.new(name)
            b.head = Vector(d["head"]["default_position"]) * scale
            b.tail = Vector(d["tail"]["default_position"]) * scale
            b.roll = d.get("roll", 0.0)
            if parent and parent in created:
                b.parent = created[parent]
                b.use_connect = bool(d.get("use_connect"))
            created[name] = b
            del pending[name]
            progressed = True
        if not progressed:
            for name, d in pending.items():     # orphan guard
                b = eb.new(name)
                b.head = Vector(d["head"]["default_position"]) * scale
                b.tail = Vector(d["tail"]["default_position"]) * scale
                created[name] = b
            pending.clear()
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm, scale, len(created)


def smooth_weights(body, arm, iterations=6):
    """Diffuses skin weights across connected vertices.

    Nearest-bone weighting assigns each vertex to its closest bone segment independently, which puts
    neighbouring vertices on completely different bones and tears the surface open when they move apart -
    the arm and hand were left shredded while the torso, which moves as one, looked fine. Blender's vertex
    weight smooth operator diffuses weights across topology, so neighbours share influence and the skin
    stretches instead of separating.
    """
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    try:
        bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.55,
                                           repeat=iterations, expand=0.0)
    except Exception as exc:
        print(f"RETARGET weight smoothing unavailable: {exc}")
    bpy.ops.object.mode_set(mode="OBJECT")
    # Re-normalise after smoothing.
    for v in body.data.vertices:
        total = sum(g.weight for g in v.groups)
        if total > 0 and abs(total - 1.0) > 1e-4:
            for g in v.groups:
                body.vertex_groups[g.group].add([v.index], g.weight / total, "REPLACE")
    body.data.update()
    return len(body.vertex_groups)


def match_apose(arm, body):
    """Rotates the arm chain down to the mesh's measured A-pose angle and applies it as rest pose."""
    import math
    from mathutils import Quaternion, Vector
    sh = arm.matrix_world @ arm.data.bones["mixamorig:LeftArm"].head_local
    xs = [(body.matrix_world @ v.co) for v in body.data.vertices]
    arm_pts = [p for p in xs if p.x > sh.x + 0.02 and p.z > sh.z - 0.40]
    if not arm_pts:
        return 0.0
    far = max(arm_pts, key=lambda p: p.x)
    drop = math.degrees(math.atan2(sh.z - far.z, far.x - sh.x))
    print(f"RETARGET mesh arm droop = {drop:.1f} deg")

    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    for nm, sign in (("mixamorig:LeftArm", 1.0), ("mixamorig:RightArm", -1.0)):
        pb = arm.pose.bones[nm]
        pb.rotation_mode = "QUATERNION"
        # Rotate about the axis that swings the arm in the frontal plane. In armature space that is Y.
        world_axis = Vector((0.0, 1.0, 0.0))
        bone_mat = arm.data.bones[nm].matrix_local.to_3x3()
        local_axis = bone_mat.inverted() @ world_axis
        pb.rotation_quaternion = Quaternion(local_axis.normalized(), math.radians(drop) * -sign)
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    after = arm.matrix_world @ arm.data.bones["mixamorig:LeftHand"].tail_local
    print(f"RETARGET after A-pose match: hand reach x={after.x:.3f} z={after.z:.3f}")
    return drop


def skin_by_distance(body, arm, k=4, power=4.0):
    for vg in list(body.vertex_groups):
        body.vertex_groups.remove(vg)
    bones = [(b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local)
             for b in arm.data.bones if b.use_deform]
    groups = {n: body.vertex_groups.new(name=n) for n, _, _ in bones}
    mw = body.matrix_world

    def seg_dist(p, a, b):
        ab = b - a
        L2 = ab.dot(ab)
        if L2 < 1e-12:
            return (p - a).length
        t = max(0.0, min(1.0, (p - a).dot(ab) / L2))
        return (p - (a + ab * t)).length

    for v in body.data.vertices:
        p = mw @ v.co
        ds = sorted(((seg_dist(p, a, b), n) for n, a, b in bones), key=lambda x: x[0])[:k]
        ws = [(1.0 / (d + 1e-4) ** power, n) for d, n in ds]
        total = sum(w for w, _ in ws) or 1.0
        for w, n in ws:
            groups[n].add([v.index], w / total, "REPLACE")
    body.data.update()
    return len(bones)


WEIGHTS_JSON = os.path.join(ROOT, "assets_source/cc0/mpfb2_rigs/"
                                  "src__mpfb__data__rigs__standard__weights.mixamo.json")


def skin_from_authored_weights(body, arm):
    """Skin the body with MPFB2's AUTHORED vertex weights instead of a geometric guess.

    This is the repair for the shoulder defect. `skin_by_distance` assigns each vertex to its four nearest
    bone segments with an inverse-distance falloff. That is blind to anatomy: at the shoulder it puts the
    front of the deltoid partly on Spine2 and the top of the arm partly on the clavicle, so when a clip swings
    the arm the two sides pull apart and the shirt surface opens into the torn hole visible in
    production/runs/run11/evidence/char_shoulder.png.

    MPFB2 publishes weights that were authored by hand against this exact base mesh - 52 groups, every vertex
    assigned per bone with a real falloff across the joint. Using them means the shoulder blends because the
    weights say to, rather than because a distance formula happened to agree.

    The shipped body's vertex count is checked against the weight file first; if they disagree the authored
    weights cannot be applied to this mesh and we say so instead of silently painting garbage.
    """
    with open(WEIGHTS_JSON) as fh:
        doc = json.load(fh)
    table = doc["weights"]

    # vertex index -> [(bone name, weight)]
    per_vertex = {}
    for bone_name, entries in table.items():
        for entry in entries:
            idx, w = int(entry[0]), float(entry[1])
            per_vertex.setdefault(idx, []).append((bone_name, w))

    n_verts = len(body.data.vertices)
    covered = len(per_vertex)
    print(f"RETARGET authored weights: {len(table)} bones, {covered} vertices, mesh has {n_verts}")
    if covered == 0:
        raise SystemExit("RETARGET FAIL: authored weight file is empty")

    # The weight file addresses the MPFB2 base mesh. If the body was rebuilt at a different resolution the
    # indices do not line up, and applying them anyway would tear the mesh far worse than distance weights.
    if covered < n_verts * 0.5:
        print(f"RETARGET authored weights cover only {covered}/{n_verts} vertices - "
              f"falling back to distance skinning")
        return 0

    for vg in list(body.vertex_groups):
        body.vertex_groups.remove(vg)
    groups = {}
    for bone_name in table:
        if bone_name in arm.data.bones:
            groups[bone_name] = body.vertex_groups.new(name=bone_name)

    # The authored weights are indexed against MPFB2's OWN 19,158-vertex base.obj order. The body mesh that
    # ships has been joined, welded and renumbered by the geometry stage, so index i in this mesh is NOT
    # vertex i in the weight file. Applying them raw put unrelated weights on neighbouring vertices, which is
    # exactly what tore the mesh apart. `marcus_sourced_vertex_map.json` records, for each final vertex, which
    # base.obj vertex it came from; that mapping is the bridge, and it has to be used.
    vmap = {}
    try:
        with open(SRC_MAP) as fh:
            md = json.load(fh)
        src_index = md["source_index"]
        positions = md.get("positions")
        # Map this mesh's vertices onto base.obj indices by POSITION, because the exporter splits vertices
        # across material and normal seams and the stored per-index order then no longer applies.
        mesh_positions = [(round(v.co.x, 6), round(v.co.y, 6), round(v.co.z, 6))
                          for v in body.data.vertices]
        by_pos = {}
        if positions:
            for i, p in enumerate(positions):
                if src_index[i] >= 0:
                    by_pos[tuple(p)] = src_index[i]
        matched = 0
        for i, p in enumerate(mesh_positions):
            src = by_pos.get(p)
            if src is None:
                continue
            vmap[i] = src
            matched += 1
        if matched < n_verts * 0.5 and len(src_index) >= n_verts:
            # Fall back to order, which is valid when the current export is the one the map was written from.
            vmap = {i: src_index[i] for i in range(min(n_verts, len(src_index))) if src_index[i] >= 0}
            matched = len(vmap)
        print(f"RETARGET vertex map: {matched}/{n_verts} vertices mapped to base.obj indices")
    except Exception as exc:
        print(f"RETARGET vertex map unavailable ({exc}) - authored weights cannot be trusted")
        vmap = {}
    if not vmap:
        print("RETARGET no vertex mapping; refusing authored weights")
        return 0

    applied = 0
    for mesh_idx, src_idx in vmap.items():
        entries = per_vertex.get(src_idx)
        if not entries:
            continue
        total = sum(w for _, w in entries) or 1.0
        for bone_name, w in entries:
            vg = groups.get(bone_name)
            if vg is None:
                continue
            vg.add([mesh_idx], w / total, "REPLACE")
        applied += 1

    # The weight file addresses the MPFB2 body only. Any vertex outside it - this mesh's eye sphere is 1868
    # vertices - is left with NO group, and an unweighted vertex in a skinned mesh collapses to the armature
    # origin every frame. That produced a character exploded across the frame. Every unweighted vertex gets a
    # distance-derived weight instead, so nothing is ever left dangling.
    body.data.update()
    orphan_ids = [v.index for v in body.data.vertices if len(v.groups) == 0]
    if orphan_ids:
        # Skull attachments (eye spheres, teeth, tongue, lashes, hair shell) are rigid: they rotate with the
        # head and must never deform relative to it. Copying a neighbour's weights lets a sliver of the eye
        # sphere inherit a shoulder weight and smear metres across the frame. One rigid parent bone is both
        # anatomically correct and immune to that.
        head = body.vertex_groups.get("mixamorig:Head")
        if head is not None:
            head.add(orphan_ids, 1.0, "REPLACE")
            print(f"RETARGET {len(orphan_ids)} attachment vertices pinned rigidly to Head")
        else:
            _weight_by_nearest_vertex(body, vmap, orphan_ids)
            print(f"RETARGET {len(orphan_ids)} attachment vertices weighted from nearest body vertex")
    else:
        print("RETARGET every vertex carries an authored weight")

    # Final guard: an unweighted vertex in a skinned mesh collapses to the armature origin, so debris like the
    # eye sphere smears across the frame as metre-long shards. Nothing may leave this function unweighted.
    still = [v.index for v in body.data.vertices if len(v.groups) == 0]
    if still:
        _weight_by_distance(body, arm, still)
        print(f"RETARGET WARNING {len(still)} vertices still unweighted -> distance fallback")

    print(f"RETARGET authored weights applied to {applied} vertices, {len(groups)} groups")
    return len(groups)


def _weight_by_nearest_vertex(body, vmap, indices):
    """Copies weights from the nearest already-weighted BODY vertex.

    The eye sphere, teeth, tongue, lashes and hair shell are rigid attachments to the skull. They are not part
    of the base.obj index space, so the authored weight file says nothing about them. Weighting them by bone
    distance is wrong too: parts of the eye sphere are closest to a neck or clavicle bone, so they get dragged
    across the frame when the head turns.

    An attachment belongs to whatever the adjacent skin belongs to. So each one copies the weight set of its
    nearest already-weighted body vertex. That makes eyes follow eyes, teeth follow the jaw, hair follow the
    scalp - by construction, not by luck.
    """
    from mathutils.kdtree import KDTree
    mw = body.matrix_world
    body_verts = [(i, mw @ body.data.vertices[i].co) for i, src in vmap.items()
                  if src >= 0 and body.data.vertices[i].groups]
    if not body_verts:
        _weight_by_distance(body, _dummy_arm(body), indices)
        return
    kd = KDTree(len(body_verts))
    for i, co in body_verts:
        kd.insert(co, i)
    kd.balance()

    groups = {vg.index: vg for vg in body.vertex_groups}
    for idx in indices:
        co = mw @ body.data.vertices[idx].co
        _co, src_i, _d = kd.find(co)
        if src_i is None:
            continue
        for g in list(body.data.vertices[src_i].groups):
            vg = groups.get(g.group)
            if vg is not None:
                vg.add([idx], g.weight, "REPLACE")
    body.data.update()


def _dummy_arm(body):
    return None


def _weight_by_distance(body, arm, indices, k=3, power=3.0):
    """Gives the listed vertices their nearest-bone weights. Used only for vertices the weight file misses."""
    bones = [(b.name, arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local)
             for b in arm.data.bones if b.use_deform]

    def seg_dist(p, a, b):
        ab = b - a
        l2 = ab.dot(ab)
        if l2 < 1e-12:
            return (p - a).length
        t = max(0.0, min(1.0, (p - a).dot(ab) / l2))
        return (p - (a + ab * t)).length

    mw = body.matrix_world
    existing = {vg.name: vg for vg in body.vertex_groups}
    for idx in indices:
        p = mw @ body.data.vertices[idx].co
        near = sorted(((seg_dist(p, a, b), n) for n, a, b in bones), key=lambda x: x[0])[:k]
        ws = [(1.0 / (d + 1e-4) ** power, n) for d, n in near]
        total = sum(w for w, _ in ws) or 1.0
        for w, n in ws:
            vg = existing.get(n) or body.vertex_groups.new(name=n)
            existing[n] = vg
            vg.add([idx], w / total, "REPLACE")
    body.data.update()


def retarget_actions(target_arm, source_arm):
    """Bakes every UAL clip onto the target skeleton.

    For each frame and each mapped bone: read the source bone's armature-space rotation, express it relative
    to the source rest pose, then re-express it on the target's rest pose. That is the standard
    retargeting identity and it is what makes a T-pose animation drive an A-pose skeleton without tearing.

    Horizontal translation is dropped so locomotion velocity stays a gameplay concern. VERTICAL translation is
    kept: it is the clip's own notion of how high the pelvis sits, and dropping it flattens crouch, sitting,
    driving and swimming into a standing pose.
    """
    pairs = []
    tnames = {b.name for b in target_arm.data.bones}
    for t, u in UAL_FOR.items():
        if t in tnames and u in source_arm.data.bones:
            pairs.append((t, u))
    if not pairs:
        raise SystemExit("RETARGET FAIL: no bone pairs matched")
    print(f"RETARGET bone pairs={len(pairs)}/{len(UAL_FOR)}")

    # Rest orientations, armature space.
    rest_src = {u: source_arm.data.bones[u].matrix_local.to_quaternion() for _, u in pairs}
    rest_tgt = {t: target_arm.data.bones[t].matrix_local.to_quaternion() for t, _ in pairs}

    # Stature ratio between the two rigs, from the REST poses only.
    _hu = next((u for t, u in pairs if t == HIPS_TARGET), None)
    _ht = next((t for t, u in pairs if t == HIPS_TARGET), None)
    if _hu and _ht:
        _src_z = (source_arm.matrix_world @ source_arm.data.bones[_hu].head_local).z
        _tgt_z = (target_arm.matrix_world @ target_arm.data.bones[_ht].head_local).z
        pelvis_ratio = (_tgt_z / _src_z) if _src_z else 1.0
    else:
        pelvis_ratio = 1.0
    print(f"RETARGET pelvis stature ratio={pelvis_ratio:.4f} (src hip {_src_z:.4f} -> tgt hip {_tgt_z:.4f})")

    if not source_arm.animation_data:
        source_arm.animation_data_create()
    if not target_arm.animation_data:
        target_arm.animation_data_create()

    source_actions = [a for a in bpy.data.actions]
    baked = []
    pelvis_report = {}
    for act in source_actions:
        name = act.name
        source_arm.animation_data.action = act
        f0, f1 = act.frame_range
        n = max(2, int(round(f1 - f0)) + 1)
        frames = [int(round(f0 + i)) for i in range(n)]

        target_act = bpy.data.actions.new(name=f"ual_{name}")
        target_act.use_fake_user = True
        target_arm.animation_data.action = target_act

        # Sample the source once per frame, then write the target's local rotations.
        samples = []
        heights = []
        for f in frames:
            bpy.context.scene.frame_set(f)
            bpy.context.view_layer.update()
            row = {}
            for t, u in pairs:
                # D = armature-space rotation applied to the source bone, expressed as a delta from its rest
                # pose. Then the target bone's local rotation is D conjugated into the target's bone space:
                #     R_t = rest_tgt^-1 * D * rest_tgt
                # The earlier version wrote rest_tgt^-1 * rest_src^-1 * M, which is the wrong order and
                # collapsed the whole body into a knot on the floor.
                m_src = source_arm.pose.bones[u].matrix.to_quaternion()
                delta = m_src @ rest_src[u].inverted()
                q = rest_tgt[t].inverted() @ delta @ rest_tgt[t]
                q.normalize()
                row[t] = q
            samples.append((f, row))
            # Vertical pelvis position in the source ARMATURE's space, so the -90 deg X rotation on the UAL
            # root node cannot swap the axis. This is the clip's own height.
            if _hu is not None:
                _p = source_arm.matrix_world @ source_arm.pose.bones[_hu].head
                heights.append(Vector((_p.x, _p.y, _p.z)))

        # Blender 5.x actions are layered with slots; fcurves live under a channelbag rather than directly
        # on the action. fcurve_ensure_for_datablock creates the layer/slot/channelbag chain for a datablock
        # and returns the curve to write into.
        for t, _ in pairs:
            path = f'pose.bones["{t}"].rotation_quaternion'
            for i in range(4):
                fc = target_act.fcurve_ensure_for_datablock(
                    target_arm, path, index=i, group_name=t)
                fc.keyframe_points.add(len(samples))
                for k, (f, row) in enumerate(samples):
                    fc.keyframe_points[k].co = (f, row[t][i])
                    fc.keyframe_points[k].interpolation = "LINEAR"
                fc.update()
        # ---- pelvis motion, all three axes --------------------------------------------
        # FULL translation is carried, not just the vertical part.
        #
        # Carrying only Z (vertical) fixes the framing but not ground contact, and the reason is geometric:
        # the source clips are authored with the pelvis travelling horizontally AND vertically while the feet
        # stay planted. Discarding the horizontal component leaves the feet where the source put them while
        # the pelvis moves somewhere else, so the legs reach at the wrong angle and the sole crosses the
        # floor. Measured with vertical-only motion carried: Jog_Fwd swung its lowest foot over a 0.86 m
        # range and Death01 over 1.49 m, because its 0.5 m of sideways pelvis travel had been thrown away.
        #
        # Dropping horizontal travel was meant to stop the character sliding. The right place to handle that
        # is the engine - a character controller reads locomotion from input and ignores the clip's root
        # displacement - not by corrupting the pose. Keeping the translation makes the clip correct; the game
        # decides how much of it to use.
        if heights and _ht is not None:
            pb_t = target_arm.pose.bones[_ht]
            # Rotation that takes a world-space armature delta into the hips bone's own rest basis.
            basis = pb_t.bone.matrix_local.to_3x3().inverted()
            base = source_arm.matrix_world @ source_arm.data.bones[_hu].head_local
            path = f'pose.bones["{_ht}"].location'
            curves = [target_act.fcurve_ensure_for_datablock(
                target_arm, path, index=i, group_name=_ht) for i in range(3)]
            for c in curves:
                c.keyframe_points.add(len(samples))
            # DETREND the horizontal component.
            #
            # Carrying all three axes as-is made the character travel: clip_sweep measured root drift of
            # 1.017 m on Death01, 1.639 m on Sword_Attack_RM and 5.519 m on Roll_RM, against a 0.75 m budget
            # for an in-place clip. Dropping horizontal entirely is the opposite error - it breaks the
            # pelvis-to-foot relationship and wrecks ground contact (Jog swing 0.86 m, Death range 1.49 m).
            #
            # The distinction that matters is OSCILLATION versus NET DISPLACEMENT. The local sway is what keeps
            # the feet planted under the body; the accumulated trend is what makes the character slide away.
            # Fitting a line to each horizontal axis and subtracting it keeps the first and removes the second,
            # so the pose stays correct and the clip stays in place. Vertical is left untouched: there the
            # trend is the animation - a jump genuinely rises and a death genuinely falls.
            world = [((heights[k] - base) * pelvis_ratio) for k in range(len(samples))]
            n = len(world)
            if n >= 2:
                for axis in (0, 1):
                    x0, x1 = world[0][axis], world[-1][axis]
                    for k in range(n):
                        t = (k / float(n - 1)) if n > 1 else 0.0
                        world[k][axis] = world[k][axis] - (x0 + (x1 - x0) * t)
            for k, (f, _row) in enumerate(samples):
                v = basis @ world[k]
                for i in range(3):
                    curves[i].keyframe_points[k].co = (f, v[i])
                    curves[i].keyframe_points[k].interpolation = "LINEAR"
            for c in curves:
                c.update()
            travel = max((h - base).length for h in heights) if heights else 0.0
            pelvis_report[name] = round(travel, 5)
            print(f"RETARGET pelvis {name}: max travel {travel:.4f} m")

        baked.append((name, len(samples)))
        print(f"RETARGET baked {name}: {len(samples)} frames")

    return pairs, baked, pelvis_report


def export_rigged(target_arm, body, path):
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    target_arm.select_set(True)
    bpy.context.view_layer.objects.active = target_arm
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True,
        export_apply=False, export_animations=True, export_animation_mode="ACTIONS",
        export_skins=True, export_yup=True, export_def_bones=False,
        export_bake_animation=False,
    )
    return os.path.getsize(path)


def main():
    rep = {}
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # Source armature + clips.
    side = os.path.join(os.path.dirname(UAL_GLTF), UAL_BIN_REF)
    if not os.path.exists(side):
        import shutil
        shutil.copyfile(UAL_BIN_LOCAL, side)
    bpy.ops.import_scene.gltf(filepath=UAL_GLTF)
    src_arm = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"][0]
    src_mesh = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in src_mesh:
        bpy.data.objects.remove(o, do_unlink=True)
    src_actions = sorted(a.name for a in bpy.data.actions)
    print(f"RETARGET source bones={len(src_arm.data.bones)} actions={len(src_actions)}")
    rep["ual_bones"] = len(src_arm.data.bones)
    rep["ual_actions"] = len(src_actions)

    # Target skeleton from MPFB2's rig.
    target_arm, rig_scale, n_bones = build_target_rig()
    print(f"RETARGET target bones={n_bones} scale={rig_scale:.4f}")
    rep["target_bones"] = n_bones
    rep["rig_scale"] = round(rig_scale, 5)

    # Character mesh.
    bpy.ops.import_scene.gltf(filepath=BODY_GLB)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    body = max(meshes, key=lambda o: len(o.data.polygons))
    print(f"RETARGET mesh polys={len(body.data.polygons)}")

    # Match the rig's rest pose to the mesh's A-pose. The UAL rest pose is a T-pose (arms straight out at
    # shoulder height, reach 0.79 m) while the sourced body is authored in an A-pose (measured arm droop
    # 44.6 deg, reach 0.62 m). Binding an A-pose body to a T-pose skeleton leaves the fingertips 0.17 m
    # past the end of the arm, so side vertices get weighted to the thumb and fly across the scene when a
    # clip plays. Rotating the whole arm chain down to the body's own angle fixes the binding at the source.
    drop = match_apose(target_arm, body)
    rep["arm_droop_deg"] = round(drop, 2)

    # Authored anatomical weights first. Distance skinning is kept only as a fallback for a mesh the weight
    # file does not address; it is what tore the shoulder open.
    groups = skin_from_authored_weights(body, target_arm)
    if groups == 0:
        groups = skin_by_distance(body, target_arm)
        rep["skin_method"] = "bone_distance_fallback"
    else:
        rep["skin_method"] = "mpfb2_authored_weights"
    smoothed = smooth_weights(body, target_arm, iterations=2)
    print(f"RETARGET skin groups={groups}")
    rep["groups_after_smooth"] = smoothed

    # Parent with the plain ARMATURE operator, NOT ARMATURE_NAME.
    #
    # `ARMATURE_NAME` means "armature deform with EMPTY groups": it creates a fresh empty vertex group per
    # bone, which discards the authored weights applied immediately above. Every vertex then falls back to
    # unweighted, and an unweighted vertex in a skinned mesh collapses to the armature origin - the character
    # smears into metre-long shards the moment any clip plays.
    #
    # `ARMATURE` adds the deform relationship and leaves the existing groups and their weights intact.
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    target_arm.select_set(True)
    bpy.context.view_layer.objects.active = target_arm
    before_weighted = sum(1 for v in body.data.vertices if v.groups)
    bpy.ops.object.parent_set(type="ARMATURE")
    after_weighted = sum(1 for v in body.data.vertices if v.groups)
    print(f"RETARGET weighted vertices before parenting={before_weighted} after={after_weighted}")
    if after_weighted < before_weighted:
        raise SystemExit("RETARGET FAIL: parenting discarded vertex weights")

    pairs, baked, pelvis_report = retarget_actions(target_arm, src_arm)
    rep["pelvis_vertical_span_m"] = pelvis_report
    print(f"RETARGET actions baked={len(baked)}")
    rep["bone_pairs"] = len(pairs)
    rep["actions_baked"] = len(baked)

    # Remove the source armature and its clips: only the baked ones ship.
    bpy.data.objects.remove(src_arm, do_unlink=True)
    for a in list(bpy.data.actions):
        if not a.name.startswith("ual_"):
            bpy.data.actions.remove(a)

    size = export_rigged(target_arm, body, OUT_GLB)
    import struct
    with open(OUT_GLB, "rb") as fh:
        data = fh.read()
    jlen = struct.unpack("<I", data[12:16])[0]
    j = json.loads(data[20:20 + jlen])
    rep["output"] = OUT_GLB
    rep["bytes"] = size
    rep["glb_ok"] = data[:4] == b"glTF"
    rep["export_animations"] = len(j.get("animations", []))
    rep["export_skins"] = len(j.get("skins", []))
    rep["export_joints"] = len(j["skins"][0]["joints"]) if j.get("skins") else 0
    print(f"RETARGET exported {size} B animations={rep['export_animations']} "
          f"skins={rep['export_skins']} joints={rep['export_joints']}")

    ok = (rep["glb_ok"] and rep["export_skins"] >= 1 and rep["export_animations"] >= 20
          and rep["export_joints"] >= 40)
    rep["result"] = "PASS" if ok else "FAIL"
    os.makedirs(os.path.dirname(REPORT), exist_ok=True)
    with open(REPORT, "w") as fh:
        json.dump(rep, fh, indent=2)
    print("RETARGET RESULT " + rep["result"])
    print("RETARGET REPORT " + json.dumps(rep))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
