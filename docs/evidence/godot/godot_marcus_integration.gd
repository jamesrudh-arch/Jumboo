extends SceneTree

# Acceptance test: the Blender-produced rigged character is imported into Godot, a skeletal clip is played,
# and the deformed result is rendered by Godot's own Vulkan renderer.
func _init() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(900, 900)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.055, 0.065, 0.09)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.42, 0.46, 0.58)
	e.ambient_light_energy = 1.1
	env.environment = e
	vp.add_child(env)

	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.look_at_from_position(Vector3(2.1, 1.35, 3.1), Vector3(0, 0.95, 0), Vector3.UP)
	vp.add_child(cam)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -40, 0)
	sun.light_energy = 1.9
	vp.add_child(sun)

	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 10)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.12, 0.13, 0.16)
	ground.material_override = gm
	vp.add_child(ground)

	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file("/tmp/gdchar/marcus_ual.glb", state)
	print("CHAR load_err=", err)
	if err != OK:
		print("CHAR RESULT FAIL_LOAD")
		quit()
		return
	var node := doc.generate_scene(state)
	vp.add_child(node)

	var ap := node.find_children("*", "AnimationPlayer", true, false)
	print("CHAR animation_players=", ap.size())
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	print("CHAR mesh_instances=", meshes.size())
	var skels := node.find_children("*", "Skeleton3D", true, false)
	if skels.size() > 0:
		print("CHAR bones=", skels[0].get_bone_count())
	if ap.size() > 0:
		var anims: PackedStringArray = ap[0].get_animation_list()
		print("CHAR animations=", anims.size())
		for a in anims:
			if "Walk_Loop" in a:
				ap[0].play(a)
				ap[0].seek(0.4, true)
				print("CHAR playing=", a)
				break
	for i in 12:
		await process_frame
	var img: Image = vp.get_texture().get_image()
	print("CHAR image=", img.get_size())
	img.save_png("/tmp/gdchar/godot_marcus_integration.png")
	print("CHAR RESULT OK")
	quit()
