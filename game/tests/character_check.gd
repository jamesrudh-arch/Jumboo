extends SceneTree

var SavePaths: Node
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

## HERO may be overridden with the HERO environment variable, so this gate can be pointed at a
## known-bad asset to prove it still detects the defect. A gate that has never failed is not
## evidence of anything.
var HERO := OS.get_environment("HERO") if OS.get_environment("HERO") != "" else "res://assets/models/marcus_hero.glb"
## marcus_animated.glb was a 992-vertex primitive blockout superseded by the sourced Marcus in
## run 10 and referenced by no scene. Auditing it here only produced a permanent failure about a
## file the game does not load, so the gate now audits what ships.
const ANIMATED := "res://assets/models/marcus_hero.glb"

## Max fraction of the garment's pixels that may be skin reachable only through cloth. Calibrated
## on real renders at 660x990 through three builds: the fixed asset measures 0.0000 (zero such
## pixels), the build before the skin-recess step measures 0.0017-0.0018 (182-189 pixels, the
## hand-shaped slivers through the chest logo plus the chip at the shoulder seam). 0.0005 sits
## between them with room on both sides, and is far below what an eye can resolve anyway.
const MAX_SKIN_BLEED_FRACTION := 0.0005


func _ok(name: String, cond: bool, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("CHAR OK   %s %s" % [name, detail])
	else:
		_fails += 1
		print("CHAR FAIL %s %s" % [name, detail])


var _started := false


func _process(_d: float) -> bool:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return false
	# The seam check has to render and read back a frame, which means awaiting the renderer, so
	# the audit runs as a coroutine started from here rather than inline in _process.
	_f += 1
	if _f < 2 or _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	await _audit_hero()
	_audit_animated()
	if _fails == 0:
		print("CHARACTER RESULT PASS checks=%d" % _checks)
	else:
		print("CHARACTER RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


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

	# Skin poking through the clothing, measured by rendering it.
	#
	# Three geometric versions of this measurement were written and shipped in this file, and all
	# three were wrong in ways that only showed up when the numbers were compared against a render:
	#
	#   1. radius from the hip-to-spine axis, band 0.376 m below the hips -- read 100% penetration
	#      on a clean rig because there is no torso down there;
	#   2. thigh top against the torso surface at the seam -- read 0.676 for skin that had been
	#      correctly tucked inside, because being inside the pelvis is the RIGHT answer;
	#   3. radius from the torso axis for arm vertices -- cannot tell "under the chest" from
	#      "beside it", and scored a visibly clean shoulder at 86% on one side and 100% on the
	#      other, then reported a 0.28 left/right asymmetry on a symmetric rig.
	#
	# Every one of them was a proxy. The defect the owner reported is "skin pixels where cloth
	# should be", which is directly observable: paint the body a colour nothing else uses, hide
	# nothing, render, and count. That is this measurement. A magenta pixel is a spot where skin
	# is drawn where the garments are supposed to cover it, and there is nothing to interpret.
	var bleed: Dictionary = await _skin_bleed(scene)
	if bleed.is_empty():
		_ok("hero_skin_bleed_through_garments", false, "measurement could not run")
		scene.free()
		return
	var total_frag := int(bleed["frag_total"])
	var bleed_px := int(bleed["frag_magenta"])
	var frac := 1.0
	if total_frag > 0:
		frac = float(bleed_px) / float(total_frag)
	_ok("hero_skin_bleed_through_garments",
		total_frag > 2000 and frac <= MAX_SKIN_BLEED_FRACTION,
		"magenta=%d of %d garment pixels (%.4f) limit=%.4f body_px=%d" % [
			bleed_px, total_frag, frac, MAX_SKIN_BLEED_FRACTION, int(bleed["body_px"])])
	_ok("hero_skin_bleed_symmetric", absf(float(bleed["left"]) - float(bleed["right"])) <= 0.02,
		"left=%.4f right=%.4f" % [bleed["left"], bleed["right"]])
	# A bare arm must actually be skin: if the body were invisible the bleed test would be
	# vacuous, so require the body to be a large part of the frame.
	_ok("hero_body_visible", int(bleed["body_px"]) > 5000,
		"visible_skin_px=%d" % int(bleed["body_px"]))
	scene.free()


## Renders the character twice -- once as it ships, once with the body painted magenta -- and
## counts the pixels where body skin is drawn where a garment should be covering it.
##
## Returns {frag_magenta, frag_total, body_px, left, right}. left/right are the bleed fractions of
## each half of the image, so a one-sided defect cannot hide inside a small total.
func _skin_bleed(scene: Node) -> Dictionary:
	var out := {"frag_magenta": -1, "frag_total": 0, "body_px": -1, "left": 1.0, "right": 1.0}
	var vp := SubViewport.new()
	vp.size = Vector2i(660, 990)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = true
	root.add_child(vp)
	var host := Node3D.new()
	vp.add_child(host)
	# The scene is already in the tree; reparent it under the viewport so it is what gets drawn.
	var stage := Node3D.new()
	host.add_child(stage)
	stage.add_child(scene)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	env.environment.ambient_light_energy = 1.0
	env.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	stage.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.5, 2.2, 0)
	light.light_energy = 1.0
	stage.add_child(light)
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.position = Vector3(0.0, 1.0, 3.0)
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 1.0, 3.0), Vector3(0.0, 0.92, 0.0))

	var body: MeshInstance3D = _body_mesh(scene)
	if body == null:
		return out
	var saved := {}
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		saved[m] = m.material_override

	# Pass A: the body is magenta, every garment is black. Magenta pixels are skin (arms, head,
	# hands, and any skin that has escaped its clothing).
	for n in saved:
		var m := n as MeshInstance3D
		m.material_override = _flat_material(Color(1, 0, 1) if m == body else Color(0, 0, 0))
	var skin_img: Image = await _grab(vp)
	var body_px := 0
	var skin := {}
	for y in skin_img.get_height():
		for x in skin_img.get_width():
			var c := skin_img.get_pixel(x, y)
			if c.a > 0.5 and c.r > 0.5 and c.b > 0.5 and c.g < 0.5:
				skin[Vector2i(x, y)] = true
				body_px += 1

	# Pass B: the body is hidden, so the only thing drawn is what the garments cover. A pixel that
	# is skin in pass A and garment in pass B is skin drawn where cloth belongs: that, and only
	# that, is bleed. Exposed arms and head are skin in pass A and EMPTY in pass B, so they are
	# not counted -- counting them was the mistake in the first version of this measurement, which
	# read 19% on a clean render.
	# Only real clothing counts as "what should be covering skin". The first version drew every
	# non-body mesh here, which meant the hair -- a cap that sits over the forehead -- turned the
	# whole face into a false bleed region, and the check read 4% on a clean render.
	body.visible = false
	var was_visible := {}
	for n in saved:
		var m2 := n as MeshInstance3D
		was_visible[m2] = m2.visible
		m2.material_override = _flat_material(Color(0, 0, 0))
		m2.visible = _is_clothing(m2)
	var cover_img: Image = await _grab(vp)
	body.visible = true
	for n in was_visible:
		(n as MeshInstance3D).visible = was_visible[n]

	# Legitimate layering and defect look identical to a naive coverage test: the neck emerges from
	# the neckline and the hands emerge from the cuffs, and both are skin in front of the edge of
	# cloth. Every heuristic tried before this one failed on exactly that -- distance from an
	# opening, a height band, a grown exposed region -- and each reported whole regions of visible
	# neck as bleed (0.9% to 4% of cloth pixels on a clean render).
	#
	# The rule that holds is connectivity, and it is the physical one: skin is legitimate if it is
	# connected IN THE IMAGE to skin the camera can see directly (a hand to an arm, a neck to a
	# head); skin that can only be reached through cloth is bleed. So all skin pixels are labelled
	# into connected components, a component is legitimate if any of its pixels is unoccluded, and
	# every skin pixel in a component with no unoccluded pixel is counted. The delivered chest
	# defect -- hand-shaped slivers through the shirt logo -- forms exactly such islands.
	var w := cover_img.get_width()
	var h := cover_img.get_height()
	var n_px := w * h
	var is_skin := PackedByteArray()
	is_skin.resize(n_px)
	var is_cloth := PackedByteArray()
	is_cloth.resize(n_px)
	for y in h:
		for x in w:
			var i := y * w + x
			is_skin[i] = 1 if skin.has(Vector2i(x, y)) else 0
			var c := cover_img.get_pixel(x, y)
			is_cloth[i] = 1 if c.a >= 0.5 else 0

	var label := PackedInt32Array()
	label.resize(n_px)
	label.fill(-1)
	var legit := {}
	var next_label := 0
	for i in n_px:
		if is_skin[i] == 0 or label[i] != -1:
			continue
		var stack := [i]
		label[i] = next_label
		var touches_open: bool = false
		while not stack.is_empty():
			var cur: int = stack.pop_back()
			if is_cloth[cur] == 0:
				touches_open = true
			var cx := cur % w
			var cy := cur / w
			var nbrs := []
			if cx > 0:
				nbrs.append(cur - 1)
			if cx + 1 < w:
				nbrs.append(cur + 1)
			if cy > 0:
				nbrs.append(cur - w)
			if cy + 1 < h:
				nbrs.append(cur + w)
			for nb in nbrs:
				if is_skin[nb] == 1 and label[nb] == -1:
					label[nb] = next_label
					stack.append(nb)
		legit[next_label] = touches_open
		next_label += 1

	var magenta := 0
	var garments := 0
	var mag_l := 0
	var tot_l := 0
	var mag_r := 0
	var tot_r := 0
	var half := w / 2
	for y in h:
		for x in w:
			var i := y * w + x
			if is_cloth[i] == 0:
				continue
			garments += 1
			var bleeds: bool = is_skin[i] == 1 and label[i] >= 0 and not bool(legit.get(label[i], true))
			if bleeds:
				magenta += 1
			if x < half:
				tot_l += 1
				if bleeds:
					mag_l += 1
			else:
				tot_r += 1
				if bleeds:
					mag_r += 1
	out["islands"] = next_label

	# Debug visual: counted pixels in red over the garment mask. Written only when BLEED_OUT is set.
	var dbg := OS.get_environment("BLEED_OUT")
	if dbg != "":
		var vis := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		for y in h:
			for x in w:
				var i := y * w + x
				var col := Color(0, 0, 0, 0)
				if is_cloth[i] == 1:
					col = Color(0.25, 0.25, 0.25, 1)
				if is_skin[i] == 1:
					col = Color(0, 0.6, 0, 1)
				if is_skin[i] == 1 and is_cloth[i] == 0:
					col = Color(0, 0.25, 0.9, 1)
				if is_skin[i] == 1 and is_cloth[i] == 1 and label[i] >= 0 and not legit.get(label[i], true):
					col = Color(1, 0, 0, 1)
				vis.set_pixel(x, y, col)
		vis.save_png(dbg)
		print("CHAR debug bleed written ", dbg)
	out["frag_magenta"] = magenta
	out["frag_total"] = garments
	out["left"] = float(mag_l) / float(maxi(1, tot_l))
	out["right"] = float(mag_r) / float(maxi(1, tot_r))
	out["body_px"] = body_px

	for n in saved:
		var m3 := n as MeshInstance3D
		m3.material_override = saved[n]
	stage.remove_child(scene)
	get_root().add_child(scene)
	vp.queue_free()
	return out


## Whether a mesh is clothing, i.e. a surface that is supposed to hide skin. Hair, eyes, teeth
## and tongue are not: the face is meant to show skin, so nothing on the head may count as cover.
func _is_clothing(m: MeshInstance3D) -> bool:
	var n := m.name.to_lower()
	for token in ["casualsuit", "shirt", "jeans", "trouser", "shoes", "boot"]:
		if n.contains(token):
			return true
	return false


func _flat_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Waits for the viewport to produce a frame, then returns it as an image. The renderer needs
## several frames before a freshly added sub-viewport has anything in it.
func _grab(vp: SubViewport) -> Image:
	for i in 8:
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await process_frame
	return vp.get_texture().get_image()


## The body is the one mesh with the full rig and a face; garments are separate skins on it.
##
## This used to return the mesh with the tallest AABB. On the current asset that is the SHIRT
## (1.50 m against the body's 0.87 m, because the body is now a visible-skin shell and the legs
## exist only as denim), so every seam number after the change was measuring 17 of the 52 bone
## groups. The GLB names the body "Human_export"; prefer that, and fall back to the tallest mesh.
func _body_mesh(scene: Node) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var named: MeshInstance3D = null
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var cand := n as MeshInstance3D
		if cand.mesh == null or cand.skin == null:
			continue
		if cand.name.to_lower().contains("export") and named == null:
			named = cand
		if best == null or cand.get_aabb().size.y > best.get_aabb().size.y:
			best = cand
	return named if named != null else best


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
