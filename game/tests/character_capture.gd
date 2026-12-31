extends SceneTree

var SavePaths: Node
## Close-range character capture: the shoulder seam and the rest pose, inspected rather than asserted.
## VIEW = shoulder | full | hip   CLIP = clip name
var _f := 0
var _vp: SubViewport
var _sk: Skeleton3D
var _ap: AnimationPlayer
func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var view := OS.get_environment("VIEW")
	if view.is_empty(): view = "full"
	var clip := OS.get_environment("CLIP")
	_vp = SubViewport.new()
	_vp.size = Vector2i(900, 900)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var host := Node3D.new(); _vp.add_child(host)
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	var src := OS.get_environment("MODEL")
	if src.is_empty(): src = "res://assets/models/marcus_hero.glb"
	doc.append_from_file(ProjectSettings.globalize_path(src), st)
	var sc := doc.generate_scene(st)
	host.add_child(sc)
	var skels := sc.find_children("*","Skeleton3D",true,false)
	var anims := sc.find_children("*","AnimationPlayer",true,false)
	if skels.is_empty(): print("CCAP no skeleton"); quit(1); return
	_sk = skels[0] as Skeleton3D
	if not anims.is_empty():
		_ap = anims[0] as AnimationPlayer
		if clip != "" and _ap.has_animation(clip):
			_ap.play(clip); _ap.seek(0.0, true); _ap.advance(0.0)
			print("CCAP playing %s" % clip)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.08,0.09,0.11)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55,0.60,0.70)
	env.environment.ambient_light_energy = 1.1
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	host.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(-0.6, 2.3, 0)
	key.light_energy = 1.5
	host.add_child(key)
	var cam := Camera3D.new()
	cam.fov = 42.0
	host.add_child(cam)
	var target := Vector3(0, 1.45, 0)
	match view:
		"shoulder":
			cam.look_at_from_position(Vector3(0.55, 1.62, 0.85), Vector3(0.16, 1.44, 0.02))
		"left_shoulder":
			cam.look_at_from_position(Vector3(-0.55, 1.62, 0.85), Vector3(-0.16, 1.44, 0.02))
		"hip":
			cam.look_at_from_position(Vector3(0.45, 1.05, 0.95), Vector3(0.10, 0.92, 0.0))
		"fly":
			# Close on the fly/crotch seam, where a black notch shows in the hip view.
			cam.fov = 30.0
			cam.look_at_from_position(Vector3(0.28, 0.98, 0.55), Vector3(0.06, 0.92, 0.02))
		"head":
			cam.look_at_from_position(Vector3(0.40, 1.72, 0.7), Vector3(0.0, 1.62, 0.02))
		"lhand":
			# Godot is Y-up: the measured rest-pose wrist (Blender 0.529, 0.015, 1.096) maps to
			# (0.529, 1.096, -0.015) here. Framing must use those axes or the shot is empty.
			cam.fov = 32.0
			cam.look_at_from_position(Vector3(0.53, 1.20, 0.42), Vector3(0.53, 1.09, 0.0))
		"rhand":
			cam.fov = 32.0
			cam.look_at_from_position(Vector3(-0.53, 1.20, 0.42), Vector3(-0.53, 1.09, 0.0))
		"lhand_side":
			cam.fov = 32.0
			cam.look_at_from_position(Vector3(1.00, 1.15, -0.02), Vector3(0.52, 1.09, -0.05))
		"lhand_top":
			cam.fov = 32.0
			cam.look_at_from_position(Vector3(0.60, 1.42, 0.10), Vector3(0.53, 1.09, -0.05))
		_:
			cam.look_at_from_position(Vector3(0.0, 1.05, 3.1), Vector3(0, 0.95, 0))
	print("CCAP view=%s ready" % view)
func _process(_d: float) -> bool:
	_f += 1
	if _f == 12:
		var out := OS.get_environment("SHOT_OUT")
		if out.is_empty(): out = "/tmp/char.png"
		_vp.get_texture().get_image().save_png(out)
		print("CCAP saved " + out)
		quit(); return true
	return false
