extends SceneTree

# Acceptance test: Blender-produced architectural environment imported and rendered by Godot.
func _init() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1000, 700)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)

	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.42, 0.58)
	sm.sky_horizon_color = Color(0.62, 0.62, 0.66)
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 1.0
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = e
	vp.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -52, 0)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	vp.add_child(sun)

	for f in ["ashfield_street", "ashfield_buildings"]:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		var err := doc.append_from_file("/tmp/gdenv/" + f + ".glb", st)
		print("ENV load ", f, " err=", err)
		if err == OK:
			var n: Node = doc.generate_scene(st)
			vp.add_child(n)
			var mi := n.find_children("*", "MeshInstance3D", true, false)
			print("ENV ", f, " mesh_instances=", mi.size())

	var cam := Camera3D.new()
	cam.fov = 58.0
	cam.far = 900.0
	cam.look_at_from_position(Vector3(34, 16, 40), Vector3(0, 4, 0), Vector3.UP)
	vp.add_child(cam)

	for i in 14:
		await process_frame
	var img: Image = vp.get_texture().get_image()
	print("ENV image=", img.get_size())
	img.save_png("/tmp/gdenv/godot_district.png")
	print("ENV RESULT OK")
	quit()
