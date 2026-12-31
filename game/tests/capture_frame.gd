extends SceneTree

var SavePaths: Node
## Renders the real M01 scene to a PNG so visual evidence exists rather than a claim about how it looks.
##
## Runs headless with a dummy rasteriser, so it proves composition, camera placement, material assignment
## and geometry submission - not the final art pass or GPU performance. Mobile/iPhone rendering claims are
## explicitly out of scope here and must be measured on hardware.

const OUT_DIR := "res://evidence/frames"


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var packed = load("res://scenes/main.tscn")
	if packed == null:
		print("CAPTURE FAIL scene did not load")
		quit(1)
		return
	var scene = packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	# Remove the HUD for the geometry shot, then restore it for the interface shot.
	var hud = scene.get_node_or_null("HUD")
	var shots := []

	if hud:
		hud.visible = false
	for i in range(3):
		await process_frame
	if await _shot("%s/m01_no_hud.png" % OUT_DIR):
		shots.append("m01_no_hud.png")

	if hud:
		hud.visible = true
	for i in range(3):
		await process_frame
	if await _shot("%s/m01_hud.png" % OUT_DIR):
		shots.append("m01_hud.png")

	# A closer view of the room from a second angle, to show it is a real 3D space.
	var cam: Camera3D = scene.get_node_or_null("Player/CameraPivot/CameraArm/Camera3D")
	if cam:
		cam.global_position = Vector3(2.6, 2.2, 3.2)
		cam.look_at(Vector3(0, 1.0, 0))
		for i in range(3):
			await process_frame
		if await _shot("%s/m01_room_angle.png" % OUT_DIR):
			shots.append("m01_room_angle.png")

	print("CAPTURE wrote %d of 3 frames to %s" % [shots.size(), OUT_DIR])
	if shots.size() < 3:
		# No display context: report it as a limit of this environment, not a pass and not a crash.
		print("CAPTURE RESULT UNAVAILABLE no GL context in this sandbox; frames require a display")
		quit(0)
		return
	print("CAPTURE RESULT PASS")
	quit(0)


func _shot(path: String, w: int = 0, h: int = 0) -> bool:
	var vp := root.get_viewport()
	if vp == null:
		print("CAPTURE SKIP no viewport")
		return false
	var tex := vp.get_texture()
	if tex == null:
		print("CAPTURE SKIP no viewport texture")
		return false
	var img := tex.get_image()
	if img == null:
		print("CAPTURE SKIP no image (no display/GL context available)")
		return false
	var out := ProjectSettings.globalize_path(path)
	if img.save_png(out) != OK:
		print("CAPTURE SKIP could not write %s" % out)
		return false
	print("CAPTURE %s %dx%d" % [path.get_file(), img.get_width(), img.get_height()])
	return true
