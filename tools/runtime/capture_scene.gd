extends SceneTree
## Captures ONE authored view of the real game scene per process.
##
## Three hard-won constraints shape this tool. All three produced black or duplicated frames first:
##
##  1. THE VIEWPORT RENDERS ONCE. In this headless Vulkan configuration a SubViewport draws its first
##     frame and then stops updating: moving the camera afterwards changes nothing, and every capture is
##     byte-identical. Measured directly - after moving the camera far away the image diff was exactly
##     0.00000. So the camera MUST be in place before the first render, and each process captures exactly
##     one view. Do not loop over views.
##  2. THE SCENE'S OWN CAMERA WINS. `ashfield.tscn` ships a Camera3D with current = true; it re-claims
##     "current" when it enters the tree, overriding a camera added before add_child(). It is stood down
##     explicitly.
##  3. THE ROOT VIEWPORT IS BLACK. Captures must come from a SubViewport with own_world_3d = true.
##
## Env: CAPTURE_OUT (directory), VIEW (player | room | street | wide)
## Run: GODOT_BIN ... --headless --rendering-driver vulkan --path game --script res://tests/_capture.gd

const VIEWS := {
	"player": {},
	"room":   {"pos": Vector3(-4.8, 2.1, 2.6), "look": Vector3(-4.8, 1.25, 6.6)},
	"street": {"pos": Vector3(3.5, 2.0, 18.0), "look": Vector3(-6.0, 2.0, 2.0)},
	"wide":   {"pos": Vector3(70.0, 34.0, 46.0), "look": Vector3(14.0, 5.0, -60.0)},
	"south":  {"pos": Vector3(-1.0, 2.4, 26.0), "look": Vector3(-8.0, 1.6, 2.0)},
	"roof":   {"pos": Vector3(6.0, 5.0, -4.0), "look": Vector3(-6.0, 2.0, 4.0)},
}

var _f := 0
var _vp: SubViewport
var _out := "/tmp/capture"
var _view := "player"


func _initialize() -> void:
	_out = OS.get_environment("CAPTURE_OUT")
	if _out == "":
		_out = "/tmp/capture"
	DirAccess.make_dir_recursive_absolute(_out)
	_view = OS.get_environment("VIEW")
	if _view == "":
		_view = "player"

	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.own_world_3d = true
	root.add_child(_vp)

	var ps: PackedScene = load("res://scenes/ashfield.tscn")
	var inst: Node = ps.instantiate()
	_vp.add_child(inst)

	for n in inst.find_children("*", "Camera3D", true, false):
		(n as Camera3D).current = false

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 2000.0
	_vp.add_child(cam)
	_vp.size = Vector2i(1280, 720)

	var spec: Dictionary = VIEWS.get(_view, {})
	if spec.is_empty():
		var pc: Node3D = inst.get_node_or_null("Player/CameraPivot/CameraArm/Camera3D")
		if pc != null:
			cam.global_transform = pc.global_transform
	else:
		cam.look_at_from_position(spec["pos"], spec["look"], Vector3.UP)
	cam.current = true


func _mean(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var c := img.get_pixel(x, y)
			s += (c.r + c.g + c.b) / 3.0
			n += 1
	return s / float(max(n, 1))


func _process(_d: float) -> bool:
	_f += 1
	if _f == 45:
		var img: Image = _vp.get_texture().get_image()
		var path := "%s/%s.png" % [_out, _view]
		img.save_png(path)
		print("CAPTURE view=%s size=%s mean_luma=%.4f -> %s" % [
			_view, img.get_size(), _mean(img), path.get_file()])
		print("CAPTURE RESULT OK")
		quit()
	return false
