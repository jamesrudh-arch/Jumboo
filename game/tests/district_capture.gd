extends SceneTree

var SavePaths: Node
## Captures one imported district view per process (SubViewport freezes after one frame).
## VIEW = district name. Renders the real mission scene so the capture reflects what the player sees.
var _f := 0
var _vp: SubViewport
var _dist := ""
func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_dist = OS.get_environment("DISTRICT")
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	# Load the district blocks directly, laid out as the city builder lays them out.
	var host := Node3D.new()
	_vp.add_child(host)
	var names := ["buildings", "street", "interiors", "props"]
	var loaded := 0
	for n in names:
		var p := "res://assets/models/%s_%s.glb" % [_dist, n]
		var ab := ProjectSettings.globalize_path(p)
		if not FileAccess.file_exists(ab):
			continue
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(ab, st) != OK:
			continue
		var sc := doc.generate_scene(st)
		if sc == null:
			continue
		sc.name = n
		# Interiors sit inside the blocks; offset them so they do not z-fight with the street.
		if n == "interiors":
			sc.position = Vector3(0, 0, -40)
		host.add_child(sc)
		loaded += 1
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.sky = sky
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.ambient_light_energy = 0.9
	env.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.environment.glow_enabled = true
	host.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.85, 0.6, 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	host.add_child(sun)
	var cam := Camera3D.new()
	cam.position = Vector3(26, 13, 34)
	cam.fov = 58.0
	cam.far = 400.0
	host.add_child(cam)
	cam.look_at(Vector3(0, 5, 0))
	print("DCAP district=%s blocks_loaded=%d" % [_dist, loaded])
func _process(_d: float) -> bool:
	_f += 1
	if _f == 5:
		_vp.get_texture().get_image().save_png(OS.get_environment("SHOT_OUT"))
		quit()
		return true
	return false
