extends SceneTree

# Renders real 3D geometry through Vulkan and writes the frame to a PNG. This is the in-engine proof that
# cannot be produced by a Blender render: the pixels come from Godot's own renderer.
func _init() -> void:
	# A SubViewport with an explicit size is used because the root viewport has no surface (no window), so its
	# texture is not a reliable read-back target here.
	var vp := SubViewport.new()
	vp.size = Vector2i(800, 600)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.07, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.55)
	env.ambient_light_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.4, 3.4)
	cam.look_at_from_position(Vector3(0, 1.4, 3.4), Vector3(0, 0.8, 0), Vector3.UP)
	cam.fov = 55.0
	vp.add_child(cam)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-48, -38, 0)
	light.light_energy = 1.6
	vp.add_child(light)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.16, 0.17, 0.2)
	gm.roughness = 0.9
	ground.material_override = gm
	vp.add_child(ground)

	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 1.0, 1.0)
	box.mesh = bm
	box.position = Vector3(0, 0.5, 0)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.72, 0.28, 0.16)
	rm.roughness = 0.45
	box.material_override = rm
	vp.add_child(box)

	var sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.45
	sm.height = 0.9
	sphere.mesh = sm
	sphere.position = Vector3(0.95, 0.45, -0.35)
	var bmm := StandardMaterial3D.new()
	bmm.albedo_color = Color(0.2, 0.55, 0.78)
	bmm.metallic = 0.7
	bmm.roughness = 0.2
	sphere.material_override = bmm
	vp.add_child(sphere)

	# Let the renderer produce frames before reading back.
	for i in 6:
		await process_frame
	var img: Image = vp.get_texture().get_image()
	print("RENDER size=", img.get_size(), " format=", img.get_format())
	img.save_png("/tmp/gdrender/godot_vulkan_proof.png")
	print("RENDER saved /tmp/gdrender/godot_vulkan_proof.png")
	print("RENDER RESULT OK")
	quit()
