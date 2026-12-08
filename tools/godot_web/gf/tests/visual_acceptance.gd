extends Node
## Visual acceptance capture: drives the REAL game and asks the renderer for frames.
##
## Runs inside the Godot web runtime, where a real WebGL2 renderer exists (SwiftShader under the
## harness). Every PNG it produces is the engine viewport, captured by the page from the live canvas
## immediately after the frame was drawn — not a composite, not a mock-up, not a screenshot of a
## design document.
##
## It prints `SHOT_AT <tag>`; the harness sees that line on the frame it is logged and grabs the
## canvas in the same task, before the back buffer is cleared. The tag becomes the file name.
##
## What it captures:
##   * each of the six district entrances, from the player's own camera, after the crowd settles
##   * a close-up of a real pedestrian in three districts, HUD hidden, so faces, hair and clothing can
##     actually be judged rather than inferred
##   * a close-up of EACH distinct crowd model, found by model rather than by distance, because a
##     distance-sampled close-up repeatedly picked ReadyPlayerMe and never showed the other bodies -
##     which made "the crowd is varied" an assertion instead of something a reviewer could check
##   * the overview from the crowd's own vantage, for density
const DISTRICTS := ["Hearthline", "Glassward", "Violet Mile", "Foundry Reach", "Low Cross",
	"Breakwater"]
## Physics ticks per district before the frame is taken. Frames here are expensive (software
## rasterisation is ~1 fps), but Godot advances physics on wall-clock time, so one pumped frame
## advances a second of simulation: this is seconds of settling, not frames of it.
const SETTLE_FRAMES := 26

## The shipping crowd constant, so this capture can never disagree with what the game puts on the
## street about which models exist.
const EntityView = preload("res://sim/entity_view.gd")

var _main: Node = null
var _world: Node = null
var _director: Node = null
var _player: Node = null
var _hud: Array = []


func _ready() -> void:
	print("VISUAL start")
	_main = load("res://main.tscn").instantiate()
	add_child(_main)
	await get_tree().process_frame
	_world = _main.get_node_or_null("World")
	if _world == null:
		print("VISUAL FAIL no world")
		return
	_director = _world.get_node_or_null("Population")
	_player = _main.get_node_or_null("Marcus")
	if _director == null or _player == null:
		print("VISUAL FAIL no director or player")
		return
	for n in _main.find_children("*", "CanvasLayer", true, false):
		_hud.append(n)
	print("VISUAL ready districts=%d hud_layers=%d" % [_world.city.DISTRICTS.size(),
		_hud.size()])
	_audit_materials()
	for d in DISTRICTS:
		await _capture_district(d)
	await _capture_closeups()
	print("VISUAL DONE")
	get_tree().quit()


## Reports what the RUNTIME actually got, from inside the running engine.
##
## This exists because a rendered frame showed a white crowd while the headless tests passed: the
## tests loaded the file on desktop, where every texture decodes. Printing the material state from
## inside the browser build is how the difference between "the data is wrong" and "this runtime
## cannot use the data" gets settled with evidence.
func _audit_materials() -> void:
	for m in ["soldier", "readyplayer", "michelle", "xbot"]:
		var sc = load("res://sim/skinned_character.gd").load_file(
			"res://assets_skinned/%s.levmsk" % m)
		if sc == null:
			print("MATAUDIT %s load_failed" % m)
			continue
		sc.rig.build_materials()
		var with_tex := 0
		var first_size := ""
		for mat in sc.rig.mats:
			if mat != null and mat.albedo_texture != null:
				with_tex += 1
				var t: ImageTexture = mat.albedo_texture
				var img: Image = t.get_image()
				first_size = "%dx%d" % [img.get_width(), img.get_height()] if img != null else "null"
		print("MATAUDIT %s materials=%d with_texture=%d first=%s albedo=%s" % [m,
			sc.rig.mats.size(), with_tex, first_size,
			str(sc.rig.mats[0].albedo_color) if sc.rig.mats.size() > 0 else "-"])


func _capture_district(dname: String) -> void:
	var entrance: Vector3 = _world.city.district_entrance(dname)
	_player.global_position = entrance + Vector3(0.0, 0.0, 2.0)
	_director.set_focus(_player)
	for i in SETTLE_FRAMES:
		await get_tree().physics_frame
	await get_tree().process_frame
	var animated := _count_animated(45.0)
	_audit_placeholders(dname)
	print("VISUAL district %s bound45=%d animated45=%d" % [dname, _count_bound(45.0), animated])
	# LOOK AT THE CROWD, not at whatever the player was facing. A district shot taken from behind the
	# player's shoulder pointed at a blank wall in Violet Mile and showed no pedestrians at all, which
	# is worthless as acceptance evidence for "the crowd is present and textured".
	var look := _crowd_centroid(entrance, 45.0)
	var cam := Camera3D.new()
	cam.fov = 60.0
	_main.add_child(cam)
	cam.global_position = entrance + Vector3(0.0, 6.5, 0.0) - (look - entrance).normalized() * 14.0
	cam.look_at(look + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	cam.current = true
	await get_tree().process_frame
	print("SHOT_AT district_%s" % dname.replace(" ", "_"))
	# The harness reads the framebuffer one presented frame late, so the camera must survive several
	# frames AFTER the tag. Freeing it one frame later captured the restored player view instead.
	for i in 8:
		await get_tree().process_frame
	cam.queue_free()
	if _player.camera != null:
		_player.camera.current = true


## A pedestrian close-up. The HUD is hidden and a temporary camera is placed a couple of metres from
## a real, animating pedestrian's head, looking at it: this is the frame on which faces, hair and
## clothing are either acceptable or not.
func _capture_closeups() -> void:
	for layer in _hud:
		layer.visible = false
	var done: Array = []
	# One close-up PER DISTINCT HUMAN MODEL, then the three district passes as before. The per-model
	# pass is what makes "the crowd is not a clone city" checkable by eye rather than by assertion.
	var covered: Array = []
	for model in _crowd_models():
		var shot := false
		for dname in ["Low Cross", "Violet Mile", "Glassward", "Foundry Reach", "Hearthline", "Breakwater"]:
			var ent: Vector3 = _world.city.district_entrance(dname)
			_player.global_position = ent + Vector3(0.0, 0.0, 2.0)
			_director.set_focus(_player)
			for i in 10:
				await get_tree().physics_frame
			var tgt = _nearest_animating(ent, 40.0, done, model)
			if tgt == null:
				continue
			done.append(tgt.get_instance_id())
			await _shoot_pedestrian(tgt, "model_%s" % model)
			covered.append(model)
			shot = true
			break
		if not shot:
			print("VISUAL closeup model=%s NOT FOUND in any district" % model)
	for dname in ["Violet Mile", "Low Cross", "Hearthline"]:
		var entrance: Vector3 = _world.city.district_entrance(dname)
		_player.global_position = entrance + Vector3(0.0, 0.0, 2.0)
		_director.set_focus(_player)
		for i in 10:
			await get_tree().physics_frame
		var target = _nearest_animating(entrance, 30.0, done)
		if target == null:
			print("VISUAL closeup %s no animating pedestrian found" % dname)
			continue
		done.append(target.get_instance_id())
		await _shoot_pedestrian(target, dname.replace(" ", "_"))


## Frames one pedestrian's head and shoulders from about 1.5 m and tags the shot as `label`.
func _shoot_pedestrian(target, label: String) -> void:
	var head: Vector3 = target.global_position + Vector3(0.0, 1.55, 0.0)
	var cam := Camera3D.new()
	cam.fov = 45.0
	_main.add_child(cam)
	# Slightly to the side and above, so the face is visible rather than the back of the head.
	cam.global_position = head + Vector3(1.15, 0.28, 1.05)
	cam.look_at(head, Vector3.UP)
	cam.current = true
	for i in 4:
		await get_tree().physics_frame
	await get_tree().process_frame
	print("VISUAL closeup %s model=%s" % [label,
		str(target.character.rig.model_name) if target.character != null else "?"])
	print("SHOT_AT closeup_%s" % label)
	# Same one-frame-late readback as the district shot: the temporary camera has to stay current for a
	# few frames after the tag or the frame saved is the player's view.
	for i in 8:
		await get_tree().process_frame
	cam.queue_free()
	if _player.camera != null:
		_player.camera.current = true


## The models the crowd is actually allowed to use, read from the shipping constant.
func _crowd_models() -> Array:
	var seen: Array = []
	for m in EntityView.CHARACTER_MODELS:
		if not seen.has(m):
			seen.append(m)
	return seen


## Counts views whose primitive placeholder is still DRAWN.
##
## A rendered frame showed every pedestrian standing on a grey cylinder: the capsule placeholder was
## still visible underneath the skinned character. It is only supposed to be drawn when a character
## could not be attached at all, so any view with BOTH is a bug, and it is invisible to the logic
## tests because they never look at `visible`.
func _audit_placeholders(dname: String) -> void:
	var both := 0
	var char_only := 0
	var prim_only := 0
	var neither := 0
	for id in _director.views:
		var v = _director.views[id]
		# ONLY pedestrians. Animals and vehicles legitimately have no skinned human, and counting
		# them as "missing characters" made this audit report a 50% failure rate that did not exist.
		if v.kind != 0:
			continue
		var has_char: bool = v.character != null
		var has_prim: bool = v._body_mesh != null and v._body_mesh.visible
		if has_char and has_prim:
			both += 1
		elif has_char:
			char_only += 1
		elif has_prim:
			prim_only += 1
		else:
			neither += 1
	print("PLACEHOLDER %s char_only=%d both=%d prim_only=%d neither=%d" % [dname, char_only, both,
		prim_only, neither])
	# WHICH model failed, per view. A capsule in the crowd is a pedestrian the player sees as a
	# grey cylinder, so the model that could not be attached is the thing to fix.
	var by_model := {}
	for id in _director.views:
		var v = _director.views[id]
		var want: String = v.model_for(String(v.entity_id))
		var key := "%s:%s" % [want, "char" if v.character != null else "PRIM"]
		by_model[key] = int(by_model.get(key, 0)) + 1
	print("PLACEHOLDER %s models=%s" % [dname, str(by_model)])
	# WHY is a character missing? Print bound/visible for the first few views that lack one, plus
	# the model path table, so the reason is evidence rather than a guess.
	var shown := 0
	for id in _director.views:
		var v = _director.views[id]
		if v.kind != 0 or v.character != null or shown >= 4:
			continue
		shown += 1
		print("PLACEHOLDER %s missing id=%s bound=%s vis=%s kind=%d tier=%d model=%s bodyvis=%s"
			% [dname, str(v.entity_id), str(v.bound), str(v.visible), v.kind, v.tier,
			v.model_for(String(v.entity_id)),
			str(v._body_mesh.visible) if v._body_mesh != null else "none"])



## Average position of animate pedestrians within `radius` of `near`. The district camera needs an
## aim point; without one it framed a wall.
func _crowd_centroid(near: Vector3, radius: float) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for id in _director.views:
		var v = _director.views[id]
		if v == null or not v.bound or v.kind != 0:
			continue
		if near.distance_to(v.global_position) > radius:
			continue
		sum += v.global_position
		n += 1
	if n == 0:
		return near + Vector3(0.0, 0.0, -10.0)
	return sum / float(n)


## Nearest animating pedestrian, optionally restricted to one model.
##
## The restriction exists because crowd VARIATION is a requirement, and a close-up sampled purely by
## distance repeatedly picked ReadyPlayerMe and never showed the other bodies. A variation claim needs
## one readable frame per distinct model, not five frames of the most common one.
func _nearest_animating(origin: Vector3, radius: float, skip: Array, model := ""):
	var best = null
	var best_d := radius
	for id in _director.views:
		var v = _director.views[id]
		if v.character == null or v.character.level == 2:
			continue
		if skip.has(v.get_instance_id()):
			continue
		if model != "" and v._char_model != model:
			continue
		var d: float = origin.distance_to(v.global_position)
		if d < best_d:
			best_d = d
			best = v
	return best


func _count_bound(radius: float) -> int:
	var origin: Vector3 = _director._focus_pos()
	var n := 0
	for id in _director.views:
		if origin.distance_to(_director.views[id].global_position) <= radius:
			n += 1
	return n


func _count_animated(radius: float) -> int:
	var origin: Vector3 = _director._focus_pos()
	var n := 0
	for id in _director.views:
		var v = _director.views[id]
		if origin.distance_to(v.global_position) > radius:
			continue
		if v.character != null and v.character.level != 2:
			n += 1
	return n
