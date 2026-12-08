extends Node3D
## GPU-skinning regression suite.
##
## Asserts the two failure modes that made the previous attempt at this conclude "the engine renders
## the bind pose", plus the measured claims the whole character system now rests on:
##
##   1. `Skeleton3D.add_bone()` rejects names containing ':' or '/'. Every Mixamo joint is
##      `mixamorig:Hips`, so an unsanitised loader yields a skeleton with ZERO bones, and a mesh
##      can never deform. Asserted by loading a real asset and requiring the full joint count.
##   2. `ARRAY_BONES` must be `PackedInt32Array`, or `add_surface_from_arrays` silently yields no
##      surface. Asserted by requiring every declared surface to exist with a bone format.
##   3. Bone poses must actually propagate, and different clips must produce different poses.
##   4. Animation LOD must be cheaper at reduced levels — measured, not assumed.
##
## What this cannot assert: how any of it LOOKS. The renderer here is the dummy backend,
## so there is no rasterised frame here. Visual acceptance is reported UNVERIFIED.

const SC = preload("res://sim/skinned_character.gd")

const ASSETS := [
	"res://assets_skinned/xbot.levmsk",
	"res://assets_skinned/soldier.levmsk",
	"res://assets_skinned/michelle.levmsk",
	"res://assets_skinned/xbot_ual.levmsk",
]

var _pass := 0
var _fail := 0


func _ready() -> void:
	print("SKINGPU start engine=" + str(Engine.get_version_info().get("string", "?")))
	_check_skeleton_name_rule()
	_check_assets()
	_check_lod()
	_check_clips()
	_check_motion_magnitude()
	_check_memory_sharing()
	_check_share_skeleton_constraint()
	print("SKINGPU SUMMARY pass=%d fail=%d" % [_pass, _fail])
	print("SKINGPU RESULT " + ("ALL_PASS" if _fail == 0 else "FAILURES"))
	get_tree().quit(0 if _fail == 0 else 1)


## Every clip must move the character by a HUMAN distance. A clip that loads but barely displaces
## anything is the signature of the byte-shifted-pose bug found in the writer, so magnitude is
## asserted rather than "some vertex changed".
func _check_motion_magnitude() -> void:
	var c = SC.load_file("res://assets_skinned/xbot_ual.levmsk")
	if c == null:
		_ok(false, "motion_rig_loads", "null")
		return
	add_child(c.root)
	var head := _find_bone(c, "_head")
	var lf := _find_bone(c, "_leftfoot")
	var rf := _find_bone(c, "_rightfoot")
	_ok(head >= 0 and lf >= 0 and rf >= 0, "motion_bones_present",
		"head=%d lf=%d rf=%d" % [head, lf, rf])
	# Height must be human in METRES, which is what proves the armature scale is applied once.
	c.play("Idle_Loop")
	c.advance(0.0)
	var head_y: float = (c.skeleton.get_bone_global_pose(head).origin * c.model_scale).y
	_ok(head_y > 1.4 and head_y < 1.95, "character_height_is_human",
		"head_y=%.2f m (expected 1.4-1.95 for a standing adult)" % head_y)
	# A walk cycle must lift each foot by tens of centimetres, alternately.
	c.play("Walk_Loop")
	var lmin := 99.0
	var lmax := -99.0
	var rmin := 99.0
	var rmax := -99.0
	for i in 30:
		c.advance(0.0333)
		var ly: float = (c.skeleton.get_bone_global_pose(lf).origin * c.model_scale).y
		var ry: float = (c.skeleton.get_bone_global_pose(rf).origin * c.model_scale).y
		lmin = minf(lmin, ly)
		lmax = maxf(lmax, ly)
		rmin = minf(rmin, ry)
		rmax = maxf(rmax, ry)
	_ok(lmax - lmin > 0.15, "walk_lifts_a_foot", "left lift=%.3f m (floor 0.15)" % (lmax - lmin))
	_ok(rmax - rmin > 0.15, "walk_lifts_the_other_foot",
		"right lift=%.3f m (floor 0.15)" % (rmax - rmin))
	# Idle must NOT stride: a resting character whose feet travel like a walk is a wrong clip.
	c.play("Idle_Loop")
	lmin = 99.0
	lmax = -99.0
	for i in 30:
		c.advance(0.0333)
		var ly2: float = (c.skeleton.get_bone_global_pose(lf).origin * c.model_scale).y
		lmin = minf(lmin, ly2)
		lmax = maxf(lmax, ly2)
	_ok(lmax - lmin < 0.10, "idle_does_not_stride",
		"idle foot lift=%.3f m (ceiling 0.10)" % (lmax - lmin))
	c.free_scene()


## Rig data must be SHARED, not copied per character. Measured before the fix: 13.58 MB each.
func _check_memory_sharing() -> void:
	var before_rigs: int = SC.SkinnedRig.cache_size()
	var a = SC.load_file("res://assets_skinned/xbot_ual.levmsk")
	var b = SC.load_file("res://assets_skinned/xbot_ual.levmsk")
	_ok(a.rig == b.rig, "rig_is_shared_by_reference", "same_rig=%s" % [a.rig == b.rig])
	_ok(SC.SkinnedRig.cache_size() == before_rigs, "rig_cache_not_grown_by_second_character",
		"rigs=%d" % SC.SkinnedRig.cache_size())
	var meshes_shared: bool = a.metal.size() > 0 and b.metal.size() > 0
	if meshes_shared:
		meshes_shared = a.metal[0].mesh == b.metal[0].mesh
	_ok(meshes_shared, "mesh_resource_shared", "identical=%s" % meshes_shared)
	_ok(a.skeleton != b.skeleton, "skeletons_not_shared_by_default",
		"independent poses require independent skeletons")
	a.free_scene()
	b.free_scene()


## Sharing a skeleton makes two characters render the SAME pose. That is a measured engine property,
## not an assumption, and it is why per-character skeletons are the default. This asserts it so
## nobody later "optimises" the crowd onto one skeleton expecting independent motion.
func _check_share_skeleton_constraint() -> void:
	var a = SC.load_file("res://assets_skinned/xbot_ual.levmsk")
	var b = SC.load_file("res://assets_skinned/xbot_ual.levmsk")
	if a == null or b == null:
		_ok(false, "share_rig_loads", "null")
		return
	add_child(a.root)
	add_child(b.root)
	var shared: bool = b.share_skeleton_with(a)
	_ok(shared, "share_skeleton_succeeds_for_same_rig", "returned %s" % shared)
	a.play("Walk_Loop")
	b.play("Sprint_Loop")
	for i in 20:
		a.advance(0.0333)
		b.advance(0.0333)
	var ha: float = (a.skeleton.get_bone_global_pose(5).origin * a.model_scale).y
	var hb: float = (b.skeleton.get_bone_global_pose(5).origin * b.model_scale).y
	_ok(absf(ha - hb) < 0.001, "shared_skeleton_shares_the_pose",
		"two clips, one skeleton: a=%.4f b=%.4f (difference must be ~0)" % [ha, hb])
	a.free_scene()
	b.free_scene()


func _find_bone(c, suffix: String) -> int:
	for j in c.skeleton.get_bone_count():
		if c.skeleton.get_bone_name(j).to_lower().ends_with(suffix):
			return j
	return -1


func _ok(cond: bool, label: String, detail := "") -> void:
	if cond:
		_pass += 1
		print("SKINGPU PASS " + label + ((" " + detail) if detail != "" else ""))
	else:
		_fail += 1
		print("SKINGPU FAIL " + label + ((" " + detail) if detail != "" else ""))


## The engine rule that caused the original failure, asserted directly so a future refactor of the
## name sanitiser cannot silently reintroduce an empty skeleton.
func _check_skeleton_name_rule() -> void:
	var sk := Skeleton3D.new()
	add_child(sk)
	var rejected: int = sk.add_bone("mixamorig:Hips")
	_ok(rejected == -1, "engine_rejects_colon_in_bone_name", "returned=%d" % rejected)
	var accepted: int = sk.add_bone("mixamorig_Hips")
	_ok(accepted == 0, "sanitised_name_accepted", "returned=%d" % accepted)
	_ok(SC._safe_name("mixamorig:LeftHand") == "mixamorig_LeftHand",
		"sanitiser_rewrites_colon", SC._safe_name("mixamorig:LeftHand"))
	sk.free()

	# ARRAY_BONES type rule
	var verts := PackedVector3Array([Vector3.ZERO, Vector3.UP, Vector3.RIGHT])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	var good := PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	var bad := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	arr[Mesh.ARRAY_BONES] = good
	arr[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var m1 := ArrayMesh.new()
	m1.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	arr[Mesh.ARRAY_BONES] = bad
	var m2 := ArrayMesh.new()
	m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_ok(m1.get_surface_count() == 1, "int32_bones_build_a_surface",
		"surfaces=%d" % m1.get_surface_count())
	_ok(m2.get_surface_count() == 0, "float_bones_silently_fail", "surfaces=%d"
		% m2.get_surface_count())


func _check_assets() -> void:
	for path in ASSETS:
		if not FileAccess.file_exists(path):
			_ok(false, "asset_exists", path)
			continue
		var c = SC.load_file(path)
		_ok(c != null, "loads", path.get_file())
		if c == null:
			continue
		add_child(c.root)
		var bones: int = c.skeleton.get_bone_count()
		_ok(bones == c.joint_count, "all_bones_added", "%s bones=%d joints=%d"
			% [path.get_file(), bones, c.joint_count])
		_ok(c.metal.size() == c.surface_count, "all_surfaces_built", "%s surfaces=%d/%d"
			% [path.get_file(), c.metal.size(), c.surface_count])
		var boned := true
		for mi in c.metal:
			for s in mi.mesh.get_surface_count():
				if (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_BONES) == 0:
					boned = false
		_ok(boned, "surfaces_carry_bone_format", path.get_file())
		var skinned := true
		for mi in c.metal:
			if mi.skin == null or mi.skeleton.is_empty():
				skinned = false
		_ok(skinned, "meshes_bound_to_skeleton", path.get_file())
		# Bone poses must propagate to descendants. The probe has to be an actual parent/child pair:
		# an earlier version of this test rotated the spine and then read the right toe, which is not
		# a descendant of it, so it "failed" while the skinning was working correctly.
		# `get_bone_rest()` returns LOCAL rest (near-zero for a Mixamo chain, because each bone's
		# position is carried by the parent), so a length test finds nothing. Compare global rest
		# instead, which is where the real offset lives.
		var parent := -1
		var child := -1
		for j in bones:
			var p: int = c.skeleton.get_bone_parent(j)
			if p < 0:
				continue
			var off: float = c.skeleton.get_bone_global_rest(j).origin.distance_to(
				c.skeleton.get_bone_global_rest(p).origin)
			if off > 0.03:
				parent = p
				child = j
				break
		if parent >= 0:
			var before: Vector3 = c.skeleton.get_bone_global_pose(child).origin
			c.skeleton.set_bone_pose_rotation(parent,
				c.skeleton.get_bone_pose_rotation(parent) * Quaternion(Vector3.RIGHT, 0.6))
			var after: Vector3 = c.skeleton.get_bone_global_pose(child).origin
			_ok(before.distance_to(after) > 0.001, "bone_pose_propagates",
				"%s parent=%d child=%d delta=%.3f m"
				% [path.get_file(), parent, child, before.distance_to(after)])
		else:
			_ok(false, "bone_pose_propagates", "no parent/child pair found")
		c.root.queue_free()


## Animation LOD must be measurably cheaper, not just nominally cheaper.
func _check_lod() -> void:
	var c = SC.load_file("res://assets_skinned/xbot_ual.levmsk")
	if c == null:
		_ok(false, "lod_asset_available")
		return
	add_child(c.root)
	c.play("Walk_Loop")
	var costs := {}
	for lvl in [SC.AnimLevel.FULL, SC.AnimLevel.REDUCED, SC.AnimLevel.STATIC]:
		c.set_anim_level(lvl)
		for w in 20:
			c.advance(0.016)
		var t0 := Time.get_ticks_usec()
		for i in 300:
			c.advance(0.016)
		costs[lvl] = (Time.get_ticks_usec() - t0) / 300.0
		print("SKINGPU LOD level=%d cost_us=%.2f bones_written=%d"
			% [lvl, costs[lvl], c.poses_written])
	_ok(costs[SC.AnimLevel.FULL] > costs[SC.AnimLevel.REDUCED], "full_costs_more_than_reduced",
		"full=%.1f reduced=%.1f us" % [costs[SC.AnimLevel.FULL], costs[SC.AnimLevel.REDUCED]])
	_ok(costs[SC.AnimLevel.REDUCED] > costs[SC.AnimLevel.STATIC], "reduced_costs_more_than_static",
		"reduced=%.1f static=%.1f us" % [costs[SC.AnimLevel.REDUCED], costs[SC.AnimLevel.STATIC]])
	var ratio: float = costs[SC.AnimLevel.FULL] / maxf(0.01, costs[SC.AnimLevel.STATIC])
	_ok(ratio > 2.0, "static_is_cheap_enough_to_be_free", "full/static=%.1fx" % ratio)
	c.root.queue_free()


## Different clips must produce different poses, which is what proves the retarget is not a no-op.
func _check_clips() -> void:
	var c = SC.load_file("res://assets_skinned/xbot_ual.levmsk")
	if c == null:
		_ok(false, "clip_asset_available")
		return
	add_child(c.root)
	_ok(c.get_clips().size() >= 40, "mocap_library_retargeted", "clips=%d" % c.get_clips().size())
	var probes := [2, 5, 58, 62]
	c.play("A_TPose")
	c.advance(0.0)
	c.advance(0.5)
	var ref := {}
	for j in probes:
		ref[j] = c.skeleton.get_bone_global_pose(j).origin
	var distinct := 0
	for name in ["Walk_Loop", "Sprint_Loop", "Idle_Loop", "Crouch_Idle_Loop", "Dance_Loop",
			"Sitting_Idle_Loop", "Driving_Loop"]:
		if not c.has_clip(name):
			continue
		c.play(name)
		c.advance(0.0)
		c.advance(0.4)
		var d := 0.0
		for j in probes:
			d = maxf(d, ref[j].distance_to(c.skeleton.get_bone_global_pose(j).origin))
		if d > 0.01:
			distinct += 1
		print("SKINGPU CLIP %-20s delta_vs_tpose=%.3f m loop=%s"
			% [name, d, c.get_clips()[name]["loop"]])
	_ok(distinct >= 5, "clips_produce_distinct_poses", "distinct=%d" % distinct)
	_ok(bool(c.clips["Walk_Loop"]["loop"]), "locomotion_clips_flagged_looping")
	c.root.queue_free()
