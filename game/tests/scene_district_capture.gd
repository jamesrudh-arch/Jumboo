extends SceneTree

var SavePaths: Node
## Captures a named district THROUGH THE REAL GAME SCENE and the player's own camera.
##
## The existing `district_capture.gd` loads block GLBs directly and lights them with a bright
## procedural sky and a 1.6-energy sun. The codebase already recorded why that is not evidence: it is
## a lighting rig, not the game, and it is how a district of white boxes got signed off. This harness
## instead instantiates `res://scenes/mission.tscn`, asks its real DistrictLoader to switch to the
## requested district, waits for the blocks to be placed, and photographs the live Camera3D.
##
## One frame per process: a SubViewport freezes after its first present, so the image is saved on
## frame N and the process exits.
##
##   DISTRICT=neon SHOT_OUT=/abs/path/neon.png godot --headless --path game \
##     --script res://tests/scene_district_capture.gd

var _f := 0
var _scene: Node
var _cam: Camera3D
var _want := ""


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_want = OS.get_environment("DISTRICT")
	if _want.is_empty():
		_want = "ashfield"
	var ps: PackedScene = load("res://scenes/mission.tscn")
	if ps == null:
		print("SDCAP FAIL cannot load mission.tscn"); quit(1); return
	_scene = ps.instantiate()
	root.add_child(_scene)


func _process(_d: float) -> bool:
	_f += 1
	# Let _ready() run and the loader place its blocks before touching the loader.
	if _f == 3:
		var loaders := _scene.find_children("*", "Node", true, false)
		for n in loaders:
			if n.has_method("load_district"):
				var rep: Dictionary = n.call("load_district", _want)
				print("SDCAP district=%s report=%s" % [_want, str(rep)])
				break
	if _f == 6:
		var cams := _scene.find_children("*", "Camera3D", true, false)
		if cams.is_empty():
			print("SDCAP FAIL no Camera3D"); quit(1); return true
		_cam = cams[0] as Camera3D
		print("SDCAP camera=%s pos=%s" % [str(_cam.get_path()), str(_cam.global_position)])
	if _f < 45:
		return false
	var out := OS.get_environment("SHOT_OUT")
	if out.is_empty():
		print("SDCAP FAIL SHOT_OUT unset"); quit(1); return true
	if not out.is_absolute_path():
		print("SDCAP FAIL SHOT_OUT must be absolute: %s" % out); quit(1); return true
	var img := root.get_texture().get_image()
	if img == null:
		print("SDCAP FAIL no viewport image"); quit(1); return true
	var err := img.save_png(out)
	if err != OK:
		print("SDCAP FAIL save err=%d %s" % [err, out]); quit(1); return true
	print("SDCAP saved %s %dx%d" % [out, img.get_width(), img.get_height()])
	print("SDCAP RESULT PASS district=%s" % _want)
	quit(0)
	return true
