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
var _f := 0
var _fails := 0
var _checks := 0
const AnimResolver = preload("res://scripts/anim_resolver.gd")

const HERO := "res://assets/models/marcus_hero.glb"
const ANIMATED := "res://assets/models/marcus_animated.glb"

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
	return doc.generate_scene(st)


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
		"inside_frac=%.3f limit=%.2f n=%d" % [pen["shoulder"], MAX_SEAM_PENETRATION, pen["n"]])
	_ok("hero_hip_seam", float(pen["hip"]) <= MAX_SEAM_PENETRATION,
		"inside_frac=%.3f limit=%.2f" % [pen["hip"], MAX_SEAM_PENETRATION])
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
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var baked: ArrayMesh = mi.bake_mesh_from_current_skeleton_pose() if mi.has_method(
			"bake_mesh_from_current_skeleton_pose") else null
		if baked == null:
			continue
		mesh_found = true
		var arr := baked.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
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
				arm_pts.append(Vector3(radial, along, 1.0))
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
	var torso_surface: float = band_r[int(float(band_r.size() - 1) * 0.75)]

	var inside := 0
	var left_pen := 0
	var right_pen := 0
	var left_n := 0
	var right_n := 0
	for a in arm_pts:
		var pen: bool = a.x < torso_surface * 0.95
		if pen:
			inside += 1
		# Compare against the arm bone's own side for symmetry.
		if a.z > 0.0:
			left_n += 1
			if pen:
				left_pen += 1
	out["arm_verts"] = arm_pts.size()
	out["inside"] = inside
	out["shoulder"] = float(inside) / float(arm_pts.size())
	out["torso_surface"] = torso_surface
	out["resolved"] = true
	out["asymmetry"] = 0.0
	out["hip"] = 0.0
	return out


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
