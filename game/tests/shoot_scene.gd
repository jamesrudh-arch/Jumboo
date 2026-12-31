extends SceneTree

var SavePaths: Node
## Frame-accurate capture of the real game scene.
##
## Two problems make naive capture lie, and both were hit on 2026-11-27:
##   1. Reading the ROOT viewport texture returns whatever frame was last completed, which after the first
##      frame is stale - a player who had walked a metre and a camera that had been pitched came out
##      byte-identical. Anything inferred from such an image (e.g. "a surface is occluding the view") is
##      an artefact of capture, not the game.
##   2. The root window in a headless session has no presented surface, so its history is unreliable.
##
## This shooter therefore renders the scene through its own SubViewport with an explicit world, copies the
## scene subtree into it, and reads back with a full frame wait per shot. Every image is hashed so identical
## frames are detectable rather than silently accepted.
##
## Run:
##   godot --headless --rendering-driver vulkan --path game --script tests/shoot_scene.gd -- OUTDIR
## Optional env: SHOT_SCENE (res path), SHOT_PLAYER_YAW, SHOT_KEEP_UI=1

const DEFAULT_SCENE := "res://scenes/ashfield.tscn"

var _out_dir := ""
var _scene_path := ""

var _sub: SubViewport
var _cam: Camera3D
var _player: CharacterBody3D
var _hashes: Array[String] = []
var _fails := 0


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var args := OS.get_cmdline_user_args()
	_out_dir = args[0] if args.size() > 0 else "user://shots"
	_scene_path = OS.get_environment("SHOT_SCENE")
	if _scene_path.is_empty():
		_scene_path = DEFAULT_SCENE
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_run()


func _run() -> void:
	var packed: PackedScene = load(_scene_path)
	if packed == null:
		print("SHOT FAIL could not load %s" % _scene_path)
		quit(1)
		return
	var scene := packed.instantiate()

	# Own SubViewport with own world: reliable render target and stable read-back.
	_sub = SubViewport.new()
	_sub.size = Vector2i(int(OS.get_environment("SHOT_W") if not OS.get_environment("SHOT_W").is_empty() else "1280"),
		int(OS.get_environment("SHOT_H") if not OS.get_environment("SHOT_H").is_empty() else "720"))
	_sub.own_world_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sub.msaa_3d = Viewport.MSAA_4X
	root.add_child(_sub)
	_sub.add_child(scene)

	for c in scene.get_children():
		if c is CanvasLayer:
			c.visible = OS.get_environment("SHOT_KEEP_UI") == "1"

	_player = scene.get_node_or_null("Player") as CharacterBody3D
	var pivot := scene.get_node_or_null("Player/CameraPivot") as Node3D
	var yaw_s := OS.get_environment("SHOT_PLAYER_YAW")
	if pivot and not yaw_s.is_empty():
		pivot.rotation.y = deg_to_rad(float(yaw_s))

	# The scene's own camera lives under the player; mirror it with a viewport-owned capture camera so the
	# SubViewport always has a valid current camera even if the scene one misbehaves.
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 400.0
	_cam.current = true
	_sub.add_child(_cam)

	# Let the world settle (gravity, mission boot) before shooting.
	for i in 90:
		await process_frame

	await _sync_camera()
	await _shoot("01_spawn")

	# Walk forward to prove motion is real in the captured frames.
	if _player:
		Input.action_press("move_forward")
		for i in 40:
			await process_frame
		Input.action_release("move_forward")
		await _sync_camera()
		await _shoot("02_walked")

	# Look around the pivot.
	if pivot:
		pivot.rotation.y += deg_to_rad(90.0)
		await _sync_camera()
		await _shoot("03_turned_90")

	# Pitch the arm down toward the street.
	var arm := scene.get_node_or_null("Player/CameraPivot/CameraArm") as SpringArm3D
	if arm:
		arm.rotation.x = 0.35
		await _sync_camera()
		await _shoot("04_pitched_down")

	if _player:
		print("SHOT player_pos=%s on_floor=%s" % [_player.global_position, _player.is_on_floor()])
	if arm:
		print("SHOT arm_hit_length=%.2f of %.2f" % [arm.get_hit_length(), arm.spring_length])

	var distinct := _hashes.size()
	var uniq := {}
	for h in _hashes:
		uniq[h] = true
	print("SHOT frames=%d unique=%d" % [distinct, uniq.size()])
	if uniq.size() < 2:
		print("SHOT FAIL every frame was identical - capture is stale, images cannot be trusted")
		_fails += 1
	print("SHOT RESULT %s fails=%d" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(1 if _fails > 0 else 0)


## Put the capture camera exactly where the game's own camera is, each time.
func _sync_camera() -> void:
	var game_cam := root.find_child("Camera3D", true, false) as Camera3D
	if game_cam == null:
		game_cam = _sub.find_child("Camera3D", true, false) as Camera3D
	# The scene camera was added under the SubViewport tree, so find the one under Player specifically.
	var p := _sub.find_child("CameraArm", true, false) as Node3D
	if p:
		var c := p.get_child(0) as Camera3D
		if c:
			game_cam = c
	if game_cam and game_cam != _cam:
		_cam.global_transform = game_cam.global_transform
	else:
		_cam.global_position = Vector3(-4.8, 2.75, 10.2)
	await process_frame


func _shoot(tag: String) -> void:
	# RenderingServer.force_draw() is required here. In a headless session with no presented surface the
	# normal loop never completes a draw, so every read-back returned the same first frame regardless of how
	# far the player had walked or where the camera pointed. Forcing the draw is what makes the images real.
	RenderingServer.force_draw(false)
	await process_frame
	var img: Image = _sub.get_texture().get_image()
	if img == null:
		print("SHOT FAIL %s no image" % tag)
		_fails += 1
		return
	var path := "%s/%s.png" % [_out_dir, tag]
	var err := img.save_png(path)
	if err != OK:
		print("SHOT FAIL %s save error %d" % [tag, err])
		_fails += 1
		return
	# PackedByteArray has no hash()/md5 in 4.7; HashingContext is the scriptable route.
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(img.get_data())
	_hashes.append(hc.finish().hex_encode())
	print("SHOT %s %dx%d bytes=%d" % [tag, img.get_width(), img.get_height(), FileAccess.get_file_as_bytes(path).size()])
