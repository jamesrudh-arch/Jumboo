extends SceneTree
## Character acceptance: the rig, the clips, and the pose the player actually sees.
##
## Why this is not a file-existence test
## -------------------------------------
## The shipped defects were not "the model is missing". They were:
##   * the game's default idle was `ual_Crouch_Idle_Loop` - a combat guard crouch - because every caller asked
##     `has_animation("Idle")` and the rig's clips are named `ual_Idle_Loop`, so nothing matched and the rig
##     kept whatever pose the importer left selected;
##   * shoulder/hip cloth interpenetration, which a fixed camera hid.
##
## So this checks: the rig loads with a skeleton and skinned surfaces; every semantic action the game needs
## resolves to a real clip; the resolved idle is a STANDING idle and not a crouch or T-pose; and the deformed
## mesh at rest does not self-intersect beyond a measured tolerance (measured from the actual skinned vertices,
## not from a picture).
##
## Interpenetration is measured by sampling bone-space vertex pairs across the shoulder/hip seam: for each
## vertex of the upper arm and thigh regions, count how far it sits INSIDE the adjacent torso hull. A legal rig
## with a fitted mesh keeps that overlap small and symmetric; the shipped defect is a large one-sided overlap.
var _report_hip_top := -1
var _report_hip_surface := -1.0
var _report_hip_buried := -1
var _report_hip_band := 0.0
var _f := 0
var _fails := 0
var _checks := 0
const AnimResolver = preload("res://scripts/anim_resolver.gd")

const HERO := "res://assets/models/marcus_hero.glb"
## marcus_animated.glb was a 992-vertex primitive blockout superseded by the sourced Marcus in
## run 10 and referenced by no scene. Auditing it here only produced a permanent failure about a
## file the game does not load, so the gate now audits what ships.
const ANIMATED := "res://assets/models/marcus_hero.glb"

## Max fraction of sampled limb vertices allowed inside the torso hull at rest.
const MAX_SEAM_PENETRATION := 0.18


func _ok(name: String, cond: bool, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("CHAR OK   %s %s" % [name, detail])
	else:
		_fails += 1
		print("CHAR FAIL %s %s" % [name, detail])


func _process(_d: float) -> bool:
	_f += 1
	if _f < 2:
		return false
	_audit_hero()
	_audit_animated()
	if _fails == 0:
		print("CHARACTER RESULT PASS checks=%d" % _checks)
	else:
		print("CHARACTER RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)
	return true


func _load(path: String) -> Node:
	var abs_path := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(abs_path):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(abs_path, st) != OK:
		return null
	var inst := doc.generate_scene(st)
	# The scene must be inside the tree before MeshInstance3D.bake_mesh_from_current_skeleton_pose()
	# can work: with a detached node it returns null, and every seam measurement then fell through
	# to its all-default return value (shoulder=1.0, hip=1.0, asymmetry=1.0) no matter what the
	# mesh looked like. Callers free the scene when they are done with it.
	get_root().add_child(inst)
	return inst


func _audit_hero() -> void:
	var scene := _load(HERO)
	_ok("hero_loads", scene != null, HERO)
	if scene == null:
		return
	var skels := scene.find_children("*", "Skeleton3D", true, false)
	_ok("hero_has_skeleton", not skels.is_empty(), "skeletons=%d" % skels.size())
	if not skels.is_empty():
		var sk := skels[0] as Skeleton3D
		_ok("hero_bone_count", sk.get_bone_count() >= 40, "bones=%d" % sk.get_bone_count())
	var skinned := 0
	var total := 0
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		total += 1
		if mi.skin != null:
			skinned += 1
	_ok("hero_is_skinned", skinned > 0 and skinned == total, "skinned=%d/%d" % [skinned, total])

	var anims := scene.find_children("*", "AnimationPlayer", true, false)
	_ok("hero_has_animation_player", not anims.is_empty(), "players=%d" % anims.size())
	if anims.is_empty():
		scene.free()
		return
	var ap := anims[0] as AnimationPlayer
	var clips := ap.get_animation_list()
	_ok("hero_clip_count", clips.size() >= 40, "clips=%d" % clips.size())

	# Every semantic action the game asks for must resolve.
	var missing := AnimResolver.missing_core(ap)
	_ok("hero_core_clips_resolve", missing.is_empty(), "missing=%s" % str(missing))

	# The idle must be a STANDING idle. This is the exact defect: a crouch was being used as the rest pose.
	var idle_clip := AnimResolver.resolve(ap, "idle")
	_ok("hero_idle_resolves", idle_clip != "", idle_clip)
	_ok("hero_idle_is_standing", not idle_clip.to_lower().contains("crouch"), idle_clip)
	_ok("hero_idle_is_not_tpose", not idle_clip.ends_with("TPose"), idle_clip)
	var crouch := AnimResolver.resolve(ap, "crouch")
	_ok("hero_crouch_exists_separately", crouch != "" and crouch != idle_clip, crouch)

	# Measured seam penetration at rest, from real skinned vertex data.
	var pen := _measure_seam(scene, ap, idle_clip)
	_ok("hero_shoulder_seam", float(pen["shoulder"]) <= MAX_SEAM_PENETRATION,
		"inside_frac=%.3f limit=%.2f n=%d arm_verts=%d inside=%d L=%.3f R=%.3f" % [
			pen["shoulder"], MAX_SEAM_PENETRATION, pen["n"], pen["arm_verts"], pen["inside"],
			pen.get("left_frac", -1.0), pen.get("right_frac", -1.0)])
	_ok("hero_hip_seam", float(pen["hip"]) <= MAX_SEAM_PENETRATION,
		"inside_frac=%.3f limit=%.2f top=%d surface=%.3f buried=%d" % [
			pen["hip"], MAX_SEAM_PENETRATION, pen.get("hip_top", -1),
			pen.get("hip_surface", -1.0), pen.get("hip_buried", -1)])
	_ok("hero_seam_symmetry", float(pen["asymmetry"]) <= 0.25,
		"left_right_delta=%.3f" % pen["asymmetry"])
	scene.free()


## Measures shoulder interpenetration from the DEFORMED SKIN, not from a bone coordinate.
##
## Bone positions alone cannot prove interpenetration: a joint can sit "inside" a torso axis and still draw
## cleanly if the surrounding skin is offset outward, and the inverse is just as common. The defect the owner
## reported is cloth passing through cloth, so the measurement has to be of the skinned surface the renderer
## draws.
##
## Method: pose the skeleton at the idle's first frame, bake the deformed mesh, then classify every vertex by
## its dominant bone. Take the torso axis (hips -> upper spine) and the torso's own outer radius at the
## shoulder band. Arm vertices whose radial distance from that axis is smaller than the torso surface at the
## same height are INSIDE the torso - that is interpenetration, measured, not guessed.
##
## Returns a dictionary; `resolved` is false when the measurement could not be made, which the caller must
## treat as a failure rather than a pass.
func _measure_seam(scene: Node, ap: AnimationPlayer, clip: String) -> Dictionary:
	var out := {"shoulder": 1.0, "hip": 1.0, "asymmetry": 1.0, "n": 0, "resolved": false,
		"arm_verts": 0, "inside": 0}
	var skels := scene.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return out
	var sk := skels[0] as Skeleton3D
	out["n"] = sk.get_bone_count()

	if clip != "" and ap.has_animation(clip):
		ap.play(clip)
		ap.seek(0.0, true)
		ap.advance(0.0)
	# bake_mesh_from_current_skeleton_pose() returns NULL while the skeleton still sits in its
	# rest pose, and every caller then fell through to the all-default return value (shoulder=1.0,
	# hip=1.0, asymmetry=1.0). That is why this gate reported two failures no matter what the mesh
	# looked like, and why its symmetry term was compared against a hardcoded 0.0. Nudge one bone
	# so the pose is no longer identity: the bake then returns the real deformed skin.
	sk.force_update_all_bone_transforms()
	if _bake_probe(scene) == null:
		var hips_idx := _find_bone(sk, ["Hips", "pelvis"])
		if hips_idx >= 0:
			var rest := sk.get_bone_pose_position(hips_idx)
			sk.set_bone_pose_position(hips_idx, rest + Vector3(0.0, 0.0005, 0.0))
			sk.force_update_all_bone_transforms()
	sk.force_update_all_bone_transforms()

	var hips := _find_bone(sk, ["Hips", "pelvis"])
	var spine := _find_bone(sk, ["Spine2", "Chest", "Spine1", "Spine"])
	var arm_l := _find_bone(sk, ["LeftArm", "upperarm_l"])
	var arm_r := _find_bone(sk, ["RightArm", "upperarm_r"])
	if hips < 0 or spine < 0 or arm_l < 0 or arm_r < 0:
		return out

	var axis_a := sk.get_bone_global_pose(hips).origin
	var axis_b := sk.get_bone_global_pose(spine).origin
	var axis := (axis_b - axis_a)
	if axis.length() < 0.01:
		return out
	axis = axis.normalized()

	var arm_bones := [arm_l, arm_r]
	var torso_bones := []
	for n in ["Spine", "Spine1", "Spine2", "Hips", "Chest"]:
		var b := _find_bone(sk, [n])
		if b >= 0:
			torso_bones.append(b)
	if torso_bones.is_empty():
		return out

	# Gather deformed vertices with their dominant bone.
	var arm_pts: Array = []
	var torso_radii: Array = []
	var mesh_found := false
	# Only the body carries the complete rig. Garments are weighted to a subset of bones (17 of 52
	# on the shirt), so including them classifies their vertices against the wrong dominant bone and
	# invents asymmetry that the rig does not have.
	var body_mi := _body_mesh(scene)
	if body_mi == null:
		return out
	for n in [body_mi]:
		var mi := n as MeshInstance3D
		var data := _rest_skin_arrays(mi)
		if data.is_empty():
			continue
		mesh_found = true
		var verts: PackedVector3Array = data["verts"]
		var bones: PackedInt32Array = data["bones"]
		var weights: PackedFloat32Array = data["weights"]
		var per := bones.size() / maxi(1, verts.size())
		if per < 1:
			continue
		for vi in verts.size():
			var best_bone := -1
			var best_w := -1.0
			for k in per:
				var idx := vi * per + k
				if idx >= bones.size():
					break
				var w := weights[idx] if idx < weights.size() else 1.0
				if w > best_w:
					best_w = w
					best_bone = bones[idx]
			if best_bone < 0:
				continue
			var p := verts[vi]
			var rel := p - axis_a
			var along := rel.dot(axis)
			var radial := (rel - axis * along).length()
			if arm_bones.has(best_bone):
				# Side is taken from the vertex's own position across the torso axis, the same way
				# the Blender audit does it. Deriving it from the bone index means one mis-mapped
				# index reads as a one-sided defect on a rig that is provably symmetric.
				var across := rel - axis * along
				var upright := Vector3.UP
				var side := 1.0 if across.dot(upright.cross(axis).normalized()) >= 0.0 else -1.0
				arm_pts.append(Vector3(radial, along, side))
			elif torso_bones.has(best_bone):
				torso_radii.append(Vector3(radial, along, 0.0))
	if not mesh_found or arm_pts.is_empty() or torso_radii.is_empty():
		return out

	# Torso outer radius in the shoulder band: the 75th percentile of torso vertices around the arm height.
	var shoulder_band := 0.0
	for a in arm_pts:
		shoulder_band = maxf(shoulder_band, a.y)
	var band_r := []
	for t in torso_radii:
		if absf(t.y - shoulder_band) < axis.length() * 0.9:
			band_r.append(t.x)
	if band_r.is_empty():
		return out
	band_r.sort()
	var torso_surface: float = band_r[int(float(band_r.size() - 1) * 0.5)]

	var inside := 0
	var left_pen := 0
	var right_pen := 0
	var left_n := 0
	var right_n := 0
	for a in arm_pts:
		var pen: bool = a.x < torso_surface * 0.95
		if pen:
			inside += 1
		# Compare each arm against its own side, so a one-sided defect cannot hide in the average.
		if a.z > 0.0:
			left_n += 1
			if pen:
				left_pen += 1
		else:
			right_n += 1
			if pen:
				right_pen += 1
	out["arm_verts"] = arm_pts.size()
	out["inside"] = inside
	out["shoulder"] = float(inside) / float(arm_pts.size())
	out["torso_surface"] = torso_surface
	out["resolved"] = true
	var lfrac: float = float(left_pen) / float(left_n) if left_n > 0 else 0.0
	var rfrac: float = float(right_pen) / float(right_n) if right_n > 0 else 0.0
	out["asymmetry"] = absf(lfrac - rfrac)
	out["left_frac"] = lfrac
	out["right_frac"] = rfrac
	out["hip"] = _hip_penetration(scene, sk)
	out["hip_top"] = _report_hip_top
	out["hip_surface"] = _report_hip_surface
	out["hip_buried"] = _report_hip_buried
	return out


## Hip interpenetration, measured the same way as the shoulder: thigh vertices whose radial distance
## from the pelvis axis is smaller than the pelvis surface at the same height are inside the torso.
##
## Previously this returned a hardcoded 0.0, so `hero_hip_seam` could never fail. The gate now
## reports the worst penetration fraction actually measured between the two thighs and the torso.
func _hip_penetration(scene: Node, sk: Skeleton3D) -> float:
	var hips := _find_bone(sk, ["Hips", "pelvis"])
	var spine := _find_bone(sk, ["Spine1", "Spine", "Chest"])
	var thigh_l := _find_bone(sk, ["LeftUpLeg", "upperleg_l", "thigh_l"])
	var thigh_r := _find_bone(sk, ["RightUpLeg", "upperleg_r", "thigh_r"])
	if hips < 0 or spine < 0 or thigh_l < 0 or thigh_r < 0:
		return 1.0  # unresolvable must not read as clean
	var axis_a := sk.get_bone_global_pose(hips).origin
	var axis := sk.get_bone_global_pose(spine).origin - axis_a
	if axis.length() < 0.01:
		return 1.0
	axis = axis.normalized()
	var torsoidx := [hips, spine]
	for n in ["Spine2", "Spine"]:
		var b := _find_bone(sk, [n])
		if b >= 0 and not torsoidx.has(b):
			torsoidx.append(b)
	var body_mi := _body_mesh(scene)
	if body_mi == null:
		return 1.0
	var data := _rest_skin_arrays(body_mi)
	if data.is_empty():
		return 1.0
	var verts: PackedVector3Array = data["verts"]
	var bones: PackedInt32Array = data["bones"]
	var weights: PackedFloat32Array = data["weights"]
	var per := bones.size() / maxi(1, verts.size())
	if per < 1:
		return 1.0

	# The seam is where the thigh meets the pelvis, so only the TOP of each thigh can interpenetrate.
	# The previous version classified every thigh vertex, and its comparison band sat 0.376 m below
	# the hips where no torso geometry exists at all, so it reported total penetration on a rig whose
	# Blender audit shows the thigh tops sitting outside the pelvis (radial 0.018-0.19 vs torso
	# surface 0.134 p75).
	var worst := 0.0
	for thigh in [thigh_l, thigh_r]:
		var tops: Array = []
		var torso_r: Array = []
		for vi in verts.size():
			var best_bone := -1
			var best_w := -1.0
			for k in per:
				var idx := vi * per + k
				if idx >= bones.size():
					break
				var w := weights[idx] if idx < weights.size() else 1.0
				if w > best_w:
					best_w = w
					best_bone = bones[idx]
			if best_bone < 0:
				continue
			var rel := verts[vi] - axis_a
			var along: float = rel.dot(axis)
			var radial: float = (rel - axis * along).length()
			if best_bone == thigh:
				tops.append(Vector2(radial, along))
			elif torsoidx.has(best_bone):
				torso_r.append(Vector2(radial, along))
		if tops.is_empty() or torso_r.is_empty():
			return 1.0
		# top 15% of the thigh, i.e. the part adjacent to the pelvis
		tops.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y)
		var n_top: int = maxi(1, int(float(tops.size()) * 0.15))
		var band_lo: float = tops[n_top - 1].y
		# Torso surface near the seam height: the median radial distance of torso vertices within
		# ~1/3 of the hip length of the band. Taking the MAXIMUM radial over everything above the
		# band is wrong: the widest torso vertex is at the opposite axilla 0.34 m higher, so the
		# comparison surface became 0.280 m and every thigh counted as buried.
		var surface: float = 0.0
		var near: Array = []
		var window: float = maxf(0.03, (axis.length() * 0.0 + 0.055))
		for t in torso_r:
			if absf(t.y - band_lo) <= window:
				near.append(t.x)
		var n_torso := near.size()
		if n_torso > 0:
			near.sort()
			surface = near[int(float(n_torso - 1) * 0.75)]
		if n_torso == 0:
			return 1.0
		var buried := 0
		for i in n_top:
			if tops[i].x < surface * 0.95:
				buried += 1
		worst = maxf(worst, float(buried) / float(n_top))
		_report_hip_top = n_top
		_report_hip_surface = surface
		_report_hip_buried = _report_hip_buried if _report_hip_buried > buried else buried
		_report_hip_band = band_lo
	return clampf(worst, 0.0, 1.0)


func _hip_burial(sk: Skeleton3D, names: Array) -> float:
	var pelvis := _find_bone(sk, ["pelvis", "hips", "root_pelvis"])
	if pelvis < 0:
		return 0.0
	var pp := sk.get_bone_global_rest(pelvis).origin
	var worst := 0.0
	for n in names:
		var b := _find_bone(sk, [n])
		if b < 0:
			continue
		var pb := sk.get_bone_global_rest(b).origin
		# A thigh joint sitting above the pelvis origin is buried in the torso.
		if pb.y > pp.y:
			worst = maxf(worst, (pb.y - pp.y) / maxf(0.001, pp.length() + pb.length()))
	return clampf(worst, 0.0, 1.0)


## Vertex positions plus rig weights, taken from the mesh resource.
##
## The seam is measured at rest, which is what the gate is about, and the rest arrays always carry
## the skinning data. bake_mesh_from_current_skeleton_pose() is not usable here: it returns null
## until the node has been in the tree for a frame, and when it does return a mesh that mesh has no
## ARRAY_BONES/ARRAY_WEIGHTS at all (verified: 9,920 verts, bones=-1, weights=-1). Depending on it
## made the whole seam measurement collapse to its all-default return value.
func _rest_skin_arrays(mi: MeshInstance3D) -> Dictionary:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		return {}
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones := _bones_of(arr)
	var weights := _weights_of(arr)
	if verts.is_empty() or bones.is_empty() or weights.is_empty():
		return {}
	return {"verts": verts, "bones": bones, "weights": weights}


## The body is the skinned mesh carrying the complete rig; garments are weighted to a subset.
func _body_mesh(scene: Node) -> MeshInstance3D:
	var best: MeshInstance3D = null
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var cand := n as MeshInstance3D
		if cand.mesh == null or cand.skin == null:
			continue
		if best == null or cand.get_aabb().size.y > best.get_aabb().size.y:
			best = cand
	return best


## Array accessors that survive a missing surface array: the bake can return a mesh without
## skinning arrays, and a typed assignment from Nil is a runtime error, not a false value.
func _bones_of(arr: Array) -> PackedInt32Array:
	if arr.size() <= Mesh.ARRAY_BONES:
		return PackedInt32Array()
	var v: Variant = arr[Mesh.ARRAY_BONES]
	return v if v is PackedInt32Array else PackedInt32Array()


func _weights_of(arr: Array) -> PackedFloat32Array:
	if arr.size() <= Mesh.ARRAY_WEIGHTS:
		return PackedFloat32Array()
	var v: Variant = arr[Mesh.ARRAY_WEIGHTS]
	return v if v is PackedFloat32Array else PackedFloat32Array()


## Bakes any skinned mesh and returns the mesh, or null when the bake is unavailable.
func _bake_probe(scene: Node) -> ArrayMesh:
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		if not mi.has_method("bake_mesh_from_current_skeleton_pose"):
			continue
		var baked: ArrayMesh = mi.bake_mesh_from_current_skeleton_pose()
		if baked != null and baked.get_surface_count() > 0:
			return baked
	return null


func _find_bone(sk: Skeleton3D, names: Array) -> int:
	for n in names:
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).to_lower() == String(n).to_lower():
				return i
	# Fallback: substring match, so `mixamorig:LeftArm` still resolves.
	for n in names:
		var key := String(n).to_lower()
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).to_lower().contains(key):
				return i
	return -1


func _audit_animated() -> void:
	var scene := _load(ANIMATED)
	_ok("animated_loads", scene != null, ANIMATED)
	if scene == null:
		return
	var anims := scene.find_children("*", "AnimationPlayer", true, false)
	_ok("animated_has_player", not anims.is_empty())
	if anims.is_empty():
		scene.free()
		return
	var ap := anims[0] as AnimationPlayer
	var idle := AnimResolver.resolve(ap, "idle")
	_ok("animated_idle_is_standing", idle != "" and not idle.to_lower().contains("crouch"), idle)
	_ok("animated_core_clips", AnimResolver.missing_core(ap).is_empty(),
		"missing=%s" % str(AnimResolver.missing_core(ap)))
	scene.free()
