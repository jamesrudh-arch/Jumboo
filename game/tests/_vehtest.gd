extends SceneTree

var SavePaths: Node
## Vehicle physics prototype test. Uses GLTFDocument at runtime so it does not depend on editor import.
var _f := 0
var _car: VehicleBody3D
var _start := Vector3.ZERO
var _top := 0.0
var _h0 := 0.0
var _fails := 0

func _check(ok: bool, name: String, detail: String = "") -> void:
	if ok: print("CAR PASS %s %s" % [name, detail])
	else:
		_fails += 1
		print("CAR FAIL %s %s" % [name, detail])

func _wheel(parent: Node3D, at: Vector3, front: bool) -> void:
	var w := VehicleWheel3D.new()
	w.position = at
	w.use_as_steering = front
	w.use_as_traction = not front
	w.wheel_radius = 0.36
	w.wheel_rest_length = 0.22
	w.suspension_travel = 0.22
	w.suspension_stiffness = 42.0
	w.suspension_max_force = 12000.0
	w.damping_compression = 1.6
	w.damping_relaxation = 2.1
	w.wheel_friction_slip = 2.6
	parent.add_child(w)

func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var gs := CollisionShape3D.new()
	var box := BoxShape3D.new(); box.size = Vector3(400, 1, 400); gs.shape = box
	ground.add_child(gs); ground.position = Vector3(0, -0.5, 0)
	world.add_child(ground)

	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file("res://assets/vehicles/proto_car.glb", st)
	print("CAR load_err=", err)
	var model: Node = doc.generate_scene(st) if err == OK else null
	if model: print("CAR model_nodes=", model.find_children("*", "MeshInstance3D", true, false).size())

	_car = VehicleBody3D.new()
	_car.name = "CarBody"
	_car.mass = 1200.0
	_car.set_script(load("res://scripts/vehicle_proto.gd"))
	_wheel(_car, Vector3(-0.85, -0.25, -1.15), true)
	_wheel(_car, Vector3(0.85, -0.25, -1.15), true)
	_wheel(_car, Vector3(-0.85, -0.25, 1.15), false)
	_wheel(_car, Vector3(0.85, -0.25, 1.15), false)
	var cs := CollisionShape3D.new()
	var cb := BoxShape3D.new(); cb.size = Vector3(1.9, 0.7, 3.6); cs.shape = cb
	_car.add_child(cs)
	_car.position = Vector3(0, 1.3, 0)
	world.add_child(_car)
	if model:
		model.name = "CarMesh"
		_car.add_child(model)
	_start = _car.global_position

func _grounded() -> int:
	var n := 0
	for c in _car.get_children():
		if c is VehicleWheel3D and (c as VehicleWheel3D).is_in_contact(): n += 1
	return n

func _process(_d: float) -> bool:
	_f += 1
	if _f == 40:
		print("CAR settle_y=%.3f grounded=%d/4" % [_car.global_position.y, _grounded()])
		_check(_grounded() >= 3, "wheels_contact_ground", "grounded=%d" % _grounded())
		_check(_car.global_position.y > 0.4, "chassis_not_sunk", "y=%.2f" % _car.global_position.y)
	if _f == 50: Input.action_press("move_forward")
	if _f > 50 and _f < 260: _top = max(_top, _car.linear_velocity.length())
	if _f == 260:
		var d: float = _car.global_position.distance_to(_start)
		print("CAR travelled=%.2f top=%.2f m/s" % [d, _top])
		_check(d > 3.0, "accelerates", "travelled=%.2f" % d)
		_check(_top > 2.0, "reaches_speed", "top=%.2f m/s" % _top)
		_h0 = _car.global_rotation.y
		Input.action_release("move_forward"); Input.action_press("move_left")
	if _f == 330:
		var t: float = abs(_car.global_rotation.y - _h0)
		print("CAR steer_delta=%.3f rad" % t)
		_check(t > 0.08, "steering_turns_car", "delta=%.3f" % t)
		Input.action_release("move_left"); Input.action_press("move_back")
	if _f == 240:
		pass
	if _f == 420:
		Input.action_release("move_back")
		var spd := _car.linear_velocity.length()
		_check(spd < _top * 0.75, "brakes", "speed=%.2f vs top=%.2f" % [spd, _top])
		print("CAR RESULT %s fails=%d" % ["PASS" if _fails == 0 else "FAIL", _fails])
		quit(0 if _fails == 0 else 1)
	if _f > 440:
		print("CAR RESULT FAIL timed_out")
		quit(1)
	return false
