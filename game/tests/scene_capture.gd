extends SceneTree

var SavePaths: Node
## Captures the REAL playable district scene, from the player's own camera.
##
## Why this replaces the old rig: the previous version built its own SubViewport, added a bright procedural sky
## and a 1.6-energy sun, and stacked all four blocks at the origin. It was not the game - it was a lighting rig
## that happened to make white models look bright, which is how a district covered in white boxes got signed
## off. A capture is only evidence if it comes through the same path the player does.
##
## This instantiates `res://scenes/ashfield.tscn`, waits for the district builder to place the blocks, and
## photographs the live Camera3D. CAM mode "player" uses the actual third-person camera; "aerial" moves a free
## camera above the street so the whole district reads in one frame.
##
## One frame per process: a SubViewport freezes after its first present, so the image is saved on frame N and
## the process exits.
var _f := 0
var _scene: Node
var _host: Node3D
var _cam: Camera3D


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_host = Node3D.new()
	root.add_child(_host)
	var path := OS.get_environment("SCENE")
	if path.is_empty():
		path = "res://scenes/ashfield.tscn"
	var ps: PackedScene = load(path)
	if ps == null:
		print("SCAP FAIL could not load %s" % path)
		quit(1)
		return
	_scene = ps.instantiate()
	_host.add_child(_scene)
	var mode := OS.get_environment("CAM")
	if mode == "aerial":
		# Detach the player camera and place a wide shot over the street so the district is legible.
		_cam = Camera3D.new()
		_cam.fov = 62.0
		_cam.far = 500.0
		_host.add_child(_cam)
		var ex := float(OS.get_environment("CAM_X")) if not OS.get_environment("CAM_X").is_empty() else 34.0
		var ey := float(OS.get_environment("CAM_Y")) if not OS.get_environment("CAM_Y").is_empty() else 14.0
		var ez := float(OS.get_environment("CAM_Z")) if not OS.get_environment("CAM_Z").is_empty() else 30.0
		_cam.look_at_from_position(Vector3(ex, ey, ez), Vector3(0, 6, -6))
		print("SCAP mode=aerial scene=%s cam=(%.1f,%.1f,%.1f)" % [path, ex, ey, ez])
	else:
		var found := _scene.find_children("*", "Camera3D", true, false)
		if found.is_empty():
			print("SCAP FAIL no Camera3D in %s" % path)
			quit(1)
			return
		_cam = found[0] as Camera3D
		print("SCAP mode=player scene=%s cam_pos=%s" % [path, str(_cam.global_position)])


func _report() -> void:
	var meshes := _host.find_children("*", "MeshInstance3D", true, false)
	var surfaces := 0
	var textured := 0
	for n in meshes:
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			surfaces += 1
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m != null and m.albedo_texture != null:
				textured += 1
	print("SCAP meshes=%d surfaces=%d textured=%d" % [meshes.size(), surfaces, textured])


func _process(_d: float) -> bool:
	_f += 1
	if _f == 6:
		_report()
	if _f < 45:
		return false
	var out := OS.get_environment("SHOT_OUT")
	if out.is_empty():
		out = "/tmp/scene_capture.png"
	var img := root.get_texture().get_image()
	if img == null:
		print("SCAP FAIL no viewport image")
		quit(1)
		return true
	# A relative SHOT_OUT is resolved against the process CWD, which is not the project directory, so the
	# PNG can land somewhere unexpected or fail outright. Make the path absolute and CHECK the error:
	# the previous version printed "saved" unconditionally and reported success for six captures that were
	# never written.
	if not out.is_absolute_path():
		out = ProjectSettings.globalize_path("res://").path_join(out)
	var dir := out.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var err := img.save_png(out)
	if err != OK:
		print("SCAP FAIL save_png %s err=%d" % [out, err])
		quit(1)
		return true
	print("SCAP saved %s %dx%d" % [out, img.get_width(), img.get_height()])
	quit(0)
	return true
