extends Node3D

const ObjMesh = preload("res://core/obj_mesh.gd")

var _frames := 0
var _cam: Camera3D

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.40, 0.46)
	sm.sky_horizon_color = Color(0.68, 0.66, 0.60)
	sm.ground_horizon_color = Color(0.45, 0.42, 0.36)
	sm.ground_bottom_color = Color(0.16, 0.15, 0.14)
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 34, 0)
	sun.light_energy = 1.15
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.30, 0.27, 0.24)
	gm.roughness = 0.95
	ground.material_override = gm
	add_child(ground)

	var mesh := ObjMesh.load_mesh("res://art/cooked/vehicles/sedan.obj")
	if mesh == null:
		print("RENDER-TEST mesh=null")
		return
	print("RENDER-TEST mesh ok surfaces=%d" % mesh.get_surface_count())
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	add_child(inst)

	# A second copy, rotated, to prove the loader is not a one-shot.
	var inst2 := MeshInstance3D.new()
	inst2.mesh = mesh
	inst2.position = Vector3(3.0, 0, 0.5)
	inst2.rotation_degrees = Vector3(0, 58, 0)
	add_child(inst2)

	_cam = Camera3D.new()
	_cam.position = Vector3(3.6, 2.3, 4.4)
	add_child(_cam)
	_cam.look_at_from_position(Vector3(3.6, 2.3, 4.4), Vector3(1.4, 0.5, 0), Vector3.UP)
	_cam.fov = 46.0

func _process(_d: float) -> void:
	_frames += 1
	if _frames == 8:
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			var png := img.save_png_to_buffer()
			print("RENDER-TEST %dx%d %d bytes" % [img.get_width(), img.get_height(), png.size()])
			print("SHOT_B64 " + Marshalls.raw_to_base64(png))
		else:
			print("RENDER-TEST image empty")
	if _frames == 10:
		get_tree().quit()
