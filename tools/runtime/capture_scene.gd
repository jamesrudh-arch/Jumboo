extends SceneTree
## Captures the real game scene from several authored viewpoints, for run evidence.
##
## Two things this gets right that naive captures do not, both learned by producing black or duplicate
## frames first:
##
##  1. CAPTURE THROUGH A SUBVIEWPORT. In this headless Vulkan configuration the ROOT viewport's 3D pass
##     comes back black. A SubViewport with own_world_3d = true renders the same scene correctly.
##  2. DISARM THE SCENE'S OWN CAMERA. The scene ships a Camera3D with current = true. It re-claims
##     "current" when it enters the tree, silently overriding a camera added earlier, so every "view"
##     comes out as the identical player shot. The scene camera is explicitly stood down first.
##
## Env: CAPTURE_OUT (directory), VIEWS (comma separated: player,room,street,wide)
## Run: godot --headless --rendering-driver vulkan --path game --script res://../tools/...  (see runner)

var _f := 0
var _vp: SubViewport
var _inst: Node
var _cam: Camera3D
var _views: PackedStringArray = []
var _out := "/tmp/capture"

const SHOTS := {
	"player": {"pos": Vector3.ZERO, "use_player_cam": true},
	"room":   {"pos": Vector3(-4.8, 2.1, 2.6), "look": Vector3(-4.8, 1.25, 6.6)},
	"street": {"pos": Vector3(3.5, 2.0, 18.0), "look": Vector3(-6.0, 2.0, 2.0)},
	"wide":   {"pos": Vector3(16.0, 11.0, 30.0), "look": Vector3(-4.0, 3.0, 0.0)},
}


func _initialize() -> void:
	_out = OS.get_environment("CAPTURE_OUT")
	if _out == "":
		_out = "/tmp/capture"
	DirAccess.make_dir_recursive_absolute(_out)
	var v := OS.get_environment("VIEWS")
	if v == "":
		v = "player,room,street,wide"
	_views = v.split(",", false)

	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.own_world_3d = true
	root.add_child(_vp)

	var ps: PackedScene = load("res://scenes/ashfield.tscn")
	_inst = ps.instantiate()
	_vp.add_child(_inst)

	# Stand down every camera that shipped in the scene, so ours is authoritative.
	for n in _inst.find_children("*", "Camera3D", true, false):
		(n as Camera3D).current = false

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 2000.0
	_vp.add_child(_cam)
	_cam.current = true


func _apply(view: String) -> void:
	var spec: Dictionary = SHOTS.get(view, SHOTS["player"])
	if bool(spec.get("use_player_cam", false)):
		var pc: Node3D = _inst.get_node_or_null("Player/CameraPivot/CameraArm/Camera3D")
		if pc != null:
			_cam.global_transform = pc.global_transform
			return
	_cam.look_at_from_position(spec["pos"], spec["look"], Vector3.UP)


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
	# Give physics and the district builder time, then take one view every 18 frames.
	if _f < 40:
		return false
	var idx := (_f - 40) / 18
	if (_f - 40) % 18 != 0 or idx >= _views.size():
		if idx >= _views.size():
			print("CAPTURE RESULT OK views=%d" % _views.size())
			quit()
		return false
	var view := _views[idx]
	_apply(view)
	var img: Image = _vp.get_texture().get_image()
	var path := "%s/%02d_%s.png" % [_out, idx + 1, view]
	img.save_png(path)
	print("CAPTURE %s -> %s mean_luma=%.4f" % [view, path.get_file(), _mean(img)])
	return false
