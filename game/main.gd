extends Node3D
## Boot scene. Its only job at this stage is to prove the pipeline: the engine runs this script,
## builds a scene in code, and reports what it did so the harness can confirm it from the log.

var _frames := 0


func _ready() -> void:
	print("BOOT engine=%s" % Engine.get_version_info()["string"])
	print("BOOT renderer=%s" % ProjectSettings.get_setting("rendering/renderer/rendering_method"))
	print("BOOT viewport=%s" % str(get_viewport().get_visible_rect().size))

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.06, 0.08, 0.11)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.4, 0.45, 0.55)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 4)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	add_child(cam)

	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 1)
	box.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.90, 0.72, 0.40)
	box.material_override = mat
	add_child(box)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, 35, 0)
	light.light_energy = 1.2
	add_child(light)

	print("BOOT scene_ready children=%d" % get_child_count())


func _process(_d: float) -> void:
	_frames += 1
	if _frames == 12:
		print("BOOT frames=%d" % _frames)
		print("BOOT ok")
		if OS.get_cmdline_user_args().has("--shot"):
			var img := get_viewport().get_texture().get_image()
			if img != null and not img.is_empty():
				print("SHOT_B64 " + Marshalls.raw_to_base64(img.save_png_to_buffer()))
		get_tree().quit()
