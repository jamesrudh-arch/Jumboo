extends SceneTree

var SavePaths: Node
## Measures the prototype vehicle controller: suspension, acceleration, steering, braking and entry/exit.
##
## This tests PHYSICS AND INTERACTION, not art. The mesh is a CC0 low-poly toy car and this run must never be
## read as the R1.6 vehicle pilot passing - that requires a production cabin with glass, seats, belts,
## dashboard, gauges and mirrors, and R1.6 classifies low-poly starter packs as STUDY ONLY.
##
## Uses GLTFDocument at runtime so it does not depend on an editor import having run.
##
## Note on the controller contract: the car deliberately does not drive without a driver. The first version
## of this test pressed the throttle with no driver aboard, measured 1.01 m/s, and reported three failures -
## correct behaviour mistaken for a defect. `enter()` is therefore part of the scenario, and `exit()` is
## tested too because a car that keeps rolling after the driver leaves is a bug.

var _t := 0.0
var _settled := false
var _driver_in := false
var _steering := false
var _braking := false
var _exited := false
var _t_drive := 0.0
var _t_steer := 0.0
var _t_brake := 0.0
var _t_exit := 0.0
var _car: VehicleBody3D
var _start := Vector3.ZERO
var _top := 0.0
var _h0 := 0.0
var _fails := 0
var _speed_on_exit := 0.0


func _check(ok: bool, name: String, detail: String = "") -> void:
	if ok:
		print("CAR PASS %s %s" % [name, detail])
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
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	gs.shape = box
	ground.add_child(gs)
	ground.position = Vector3(0, -0.5, 0)
	world.add_child(ground)

	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file("res://assets/vehicles/proto_car.glb", st)
	print("CAR load_err=%d" % err)
	var model: Node = doc.generate_scene(st) if err == OK else null
	if model != null:
		print("CAR model_mesh_instances=%d" % model.find_children("*", "MeshInstance3D", true, false).size())

	_car = VehicleBody3D.new()
	_car.name = "CarBody"
	_car.mass = 1200.0
	_car.set_script(load("res://scripts/vehicle_proto.gd"))
	_wheel(_car, Vector3(-0.85, -0.25, -1.15), true)
	_wheel(_car, Vector3(0.85, -0.25, -1.15), true)
	_wheel(_car, Vector3(-0.85, -0.25, 1.15), false)
	_wheel(_car, Vector3(0.85, -0.25, 1.15), false)
	var cs := CollisionShape3D.new()
	var cb := BoxShape3D.new()
	cb.size = Vector3(1.9, 0.7, 3.6)
	cs.shape = cb
	_car.add_child(cs)
	_car.position = Vector3(0, 1.3, 0)
	world.add_child(_car)
	if model != null:
		model.name = "CarMesh"
		_car.add_child(model)
	_start = _car.global_position


func _grounded() -> int:
	var n := 0
	for c in _car.get_children():
		if c is VehicleWheel3D and (c as VehicleWheel3D).is_in_contact():
			n += 1
	return n


func _process(delta: float) -> bool:
	# The schedule is in SIMULATED SECONDS, not frames. Headless SceneTree frames are not 1/60 s - they run
	# as fast as the machine allows - so a frame-based schedule measured a different amount of driving on
	# every run. That is exactly why "accelerates" and "stops_after_exit" were flaky (travelled 2.98-3.33 m,
	# exit speed 0.38-0.71 m/s). Anything asserting on vehicle physics must gate on elapsed time.
	_t += delta
	if _car == null:
		return false

	if not _settled and _t >= 0.6:
		_settled = true
		print("CAR settle_y=%.3f grounded=%d/4" % [_car.global_position.y, _grounded()])
		_check(_grounded() >= 3, "wheels_contact_ground", "grounded=%d/4" % _grounded())
		_check(_car.global_position.y > 0.4, "chassis_not_sunk", "y=%.2f" % _car.global_position.y)
		# No driver aboard: the car must NOT drive. Horizontal travel only - the chassis is still dropping
		# onto its springs here, and distance_to() counted that fall as self-propulsion.
		_start = _car.global_position
		Input.action_press("move_forward")

	if _settled and not _driver_in and _t >= 1.6:
		_driver_in = true
		var a := Vector2(_car.global_position.x, _car.global_position.z)
		var b := Vector2(_start.x, _start.z)
		var drift: float = a.distance_to(b)
		_check(drift < 0.35, "no_motion_without_driver", "horizontal_moved=%.2f m" % drift)
		_car.call("enter", _car)
		_start = _car.global_position
		_t_drive = _t

	if _driver_in and not _steering and _t >= _t_drive + 4.0:
		_steering = true
		var d: float = _car.global_position.distance_to(_start)
		print("CAR travelled=%.2f top=%.2f m/s" % [d, _top])
		_check(d > 3.0, "accelerates", "travelled=%.2f m" % d)
		_check(_top > 2.0, "reaches_speed", "top=%.2f m/s" % _top)
		_h0 = _car.global_rotation.y
		Input.action_release("move_forward")
		Input.action_press("move_left")
		_t_steer = _t

	if _steering and not _braking and _t >= _t_steer + 1.2:
		_braking = true
		var t: float = abs(_car.global_rotation.y - _h0)
		print("CAR steer_delta=%.3f rad" % t)
		_check(t > 0.05, "steering_turns_car", "delta=%.3f rad" % t)
		Input.action_release("move_left")
		Input.action_press("move_back")
		_t_brake = _t

	if _braking and not _exited and _t >= _t_brake + 1.5:
		_exited = true
		Input.action_release("move_back")
		var spd: float = _car.linear_velocity.length()
		print("CAR after_brake speed=%.2f (top %.2f)" % [spd, _top])
		_check(spd < _top, "brakes_slows_car", "speed=%.2f vs top=%.2f" % [spd, _top])
		_car.call("exit")
		_t_exit = _t

	if _exited and _t >= _t_exit + 1.5:
		var spd2: float = _car.linear_velocity.length()
		print("CAR after_exit speed=%.2f" % spd2)
		_check(spd2 < 0.7, "stops_after_exit", "speed=%.2f" % spd2)
		print("CAR RESULT %s fails=%d" % ["PASS" if _fails == 0 else "FAIL", _fails])
		quit(0 if _fails == 0 else 1)
		return true

	if _t > 30.0:
		print("CAR RESULT FAIL timed_out t=%.1f" % _t)
		quit(1)
		return true

	# Track top speed across the whole drive window.
	if _driver_in and not _exited:
		_top = max(_top, _car.linear_velocity.length())
	return false
