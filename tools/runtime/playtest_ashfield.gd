extends SceneTree
## Headless runtime playtest of the shipped Ashfield scene.
##
## Runs the REAL scene (not a fixture) in the patched Vulkan headless Godot, lets physics settle, drives
## movement input, and captures frames. Assertions print their measured values, so the log is evidence
## rather than a pass/fail claim.
##
## CAPTURE NOTE (learned the hard way): in this headless configuration the ROOT viewport's 3D pass
## produces black frames. Captures must come from a SubViewport with own_world_3d = true. Rendering the
## same scene into such a viewport works and is what every image below uses. Do not "fix" a black frame by
## changing the scene - verify the capture path first.
##
## Env: PLAY_OUT (output directory, default /tmp/gdplay)

const SETTLE_FRAMES := 120
const WALK_FRAMES := 60

var _f := 0
var _inst: Node
var _vp: SubViewport
var _ys: Array[float] = []
var _out := "/tmp/gdplay"


func _initialize() -> void:
	_out = OS.get_environment("PLAY_OUT") if OS.get_environment("PLAY_OUT") != "" else "/tmp/gdplay"
	DirAccess.make_dir_recursive_absolute(_out)

	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.own_world_3d = true
	root.add_child(_vp)

	var ps: PackedScene = load("res://scenes/ashfield.tscn")
	_inst = ps.instantiate()
	_vp.add_child(_inst)


func _capture(name: String) -> void:
	var img: Image = _vp.get_texture().get_image()
	img.save_png(_out + "/" + name)
	print("PLAY captured %s %s" % [name, img.get_size()])


func _process(_d: float) -> bool:
	_f += 1
	var p: CharacterBody3D = _inst.get_node_or_null("Player")
	if p:
		_ys.append(p.global_position.y)

	if _f == 20:
		print("PLAY spawn_y=%.3f" % p.global_position.y)
		var cs: CollisionShape3D = _inst.get_node_or_null("Ground/Shape")
		print("PLAY ground_shape=%s" % (cs.shape if cs else "MISSING"))
		print("PLAY cam=%s" % root.get_camera_3d())

	if _f == SETTLE_FRAMES:
		print("PLAY settled_y=%.3f on_floor=%s vy=%.3f" % [
			p.global_position.y, p.is_on_floor(), p.velocity.y])
		_capture("play_settled.png")

	if _f == SETTLE_FRAMES + 20:
		Input.action_press("move_forward")

	if _f == SETTLE_FRAMES + 20 + WALK_FRAMES:
		Input.action_release("move_forward")
		print("PLAY walked_to=(%.2f, %.2f, %.2f) on_floor=%s" % [
			p.global_position.x, p.global_position.y, p.global_position.z, p.is_on_floor()])
		_capture("play_walked.png")

	if _f > SETTLE_FRAMES + 20 + WALK_FRAMES + 30:
		var lo := 1e9
		var hi := -1e9
		for v in _ys:
			lo = min(lo, v)
			hi = max(hi, v)
		print("PLAY y_range=%.3f..%.3f frames=%d" % [lo, hi, _f])
		var stable: bool = abs(hi - lo) < 0.05
		print("PLAY no_fall_through_floor=%s" % stable)
		print("PLAY RESULT %s" % ("PASS" if stable and p.is_on_floor() else "FAIL"))
		quit(0 if stable else 1)
	return false
