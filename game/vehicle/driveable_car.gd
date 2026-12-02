extends VehicleBody3D

## A car the player can get into and drive.
##
## The parked cars in the street are `StaticBody3D`s built by `city/vehicle.gd`: scenery with
## a collision box. This is the same body mesh hung on a `VehicleBody3D`, so a car that looks
## right is also a car that moves right.
##
## `VehicleBody3D` is a raycast vehicle: four downward rays find the ground and push, which
## means it climbs kerbs without a mesh collider and never sinks through a road. The trade is
## that its tyres are points, so the tuning below is what stops it feeling like a bar of soap
## on ice - high damping, a stiff anti-roll pair, and a low centre of mass.
##
## Units are metres and kilograms, and the numbers are from a real mid-size sedan: 1.5 t,
## 2.7 m wheelbase, 1.55 m track. Getting these wrong is why arcade cars feel like toys -
## a 3 m car that turns on a 2 m circle reads as a bumper car no matter how it is painted.

signal exited(at: Vector3)

const VehicleArt := preload("res://city/vehicle.gd")

## Body geometry, from the art builder so the driving car and the parked cars are the same car.
const WHEELBASE := 2.70
const TRACK := 1.55
const WHEEL_RADIUS := 0.33
const BODY_HALF_W := 0.92

## Engine. Peak torque arrives low and falls away, which is what makes a car feel like it has
## an engine rather than a constant force.
const MAX_ENGINE_FORCE := 1850.0
const MAX_BRAKE := 42.0
const TOP_SPEED := 33.0

var driver: Node3D = null
var camera: Camera3D = null
var engine_on := false
var speed_kmh := 0.0
var _occupied := false
var _exit_armed := true


func _ready() -> void:
	mass = 1500.0
	# Low centre of mass. A tall COM on a raycast car rolls onto two wheels at the first bend,
	# and no amount of tuning the suspension afterwards fixes it.
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.22, 0.0)
	# `VehicleBody3D` is a rigid body and would otherwise fall asleep while parked, which
	# silently disables the whole suspension.
	can_sleep = false
	collision_layer = 8
	collision_mask = 1 | 2
	_build_body()
	_build_wheels()
	_build_camera()


func _build_body() -> void:
	var art: Node3D = VehicleArt.build(self, Vector3.ZERO, 0.0, Color("9b3a32"),
		"sedan", null, true)
	if art != null:
		art.name = "Art"
	# The collision shape has to sit where the art sits: a box at the wheels' centre height
	# would let the sills pass through kerbs that the visual body clearly hits.
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(BODY_HALF_W * 2.0, 0.95, 4.55)
	shape.shape = box
	shape.position = Vector3(0.0, 0.62, 0.0)
	add_child(shape)


func _build_wheels() -> void:
	var rear_z := WHEELBASE * 0.5
	var front_z := -WHEELBASE * 0.5
	var specs := [
		{"name": "WheelFL", "pos": Vector3(-TRACK * 0.5, 0.0, front_z), "steer": true},
		{"name": "WheelFR", "pos": Vector3(TRACK * 0.5, 0.0, front_z), "steer": true},
		{"name": "WheelRL", "pos": Vector3(-TRACK * 0.5, 0.0, rear_z), "steer": false},
		{"name": "WheelRR", "pos": Vector3(TRACK * 0.5, 0.0, rear_z), "steer": false},
	]
	for spec in specs:
		var w := VehicleWheel3D.new()
		w.name = String(spec["name"])
		w.position = spec["pos"] + Vector3(0.0, WHEEL_RADIUS * 0.55, 0.0)
		w.use_as_steering = bool(spec["steer"])
		w.use_as_traction = true
		w.wheel_radius = WHEEL_RADIUS
		w.wheel_rest_length = 0.18
		# Stiff enough that the car does not float, soft enough that a kerb is a bump.
		w.suspension_stiffness = 48.0
		w.suspension_max_force = 18000.0
		w.damping_compression = 2.6
		w.damping_relaxation = 2.2
		w.wheel_friction_slip = 2.4
		add_child(w)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "ChaseCamera"
	camera.fov = 68.0
	camera.near = 0.4
	camera.far = 700.0
	camera.position = Vector3(0.0, 2.35, 6.2)
	camera.rotation = Vector3(deg_to_rad(-11.0), 0.0, 0.0)
	add_child(camera)


## Point the car at a direction and settle it. Used when the player drives away from the kerb.
func place(at: Vector3, yaw: float) -> void:
	global_position = at + Vector3(0.0, 0.45, 0.0)
	rotation = Vector3(0.0, yaw, 0.0)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


## Hand the camera over and hand control of the player back to the car.
func enter(who: Node3D) -> void:
	driver = who
	_occupied = true
	engine_on = true
	# A frame of grace: the key that got them in is still down on the frame they arrive, and
	# without this the car reads it as "get out" and dumps them back on the kerb immediately.
	_exit_armed = false
	await get_tree().process_frame
	await get_tree().process_frame
	_exit_armed = true
	if camera != null:
		camera.current = true


func exit() -> void:
	if driver == null:
		return
	var who := driver
	driver = null
	_occupied = false
	engine_on = false
	brake = MAX_BRAKE
	# Put them on the road side of the car, not inside the body mesh.
	var side := global_transform.basis.x.sign()
	var at := global_position + Vector3(2.1 * signf(side.x), 0.2, 0.0)
	exited.emit(at)
	if who.has_method("leave_vehicle"):
		who.call("leave_vehicle", at, rotation.y)


func driven_by_nobody() -> bool:
	return not _occupied


func _physics_process(dt: float) -> void:
	if not _occupied:
		engine_force = 0.0
		brake = MAX_BRAKE
		steering = 0.0
		speed_kmh = linear_velocity.length() * 3.6
		return
	if not _exit_armed:
		return

	speed_kmh = linear_velocity.length() * 3.6

	# Steering works off the input the same way the player's walk does: polled keys plus the
	# phone's stick, so both drive.
	var steer := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer -= 1.0
	# Steering lock tightens as speed rises. A fixed lock at 100 km/h spins the car into the
	# kerb, and at walking speed refuses to turn at all.
	var lock := lerpf(0.62, 0.16, clampf(speed_kmh / 120.0, 0.0, 1.0))
	steering = move_toward(steering, steer * lock, dt * 2.6)

	var throttle := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		throttle -= 1.0

	if Input.is_key_pressed(KEY_SPACE):
		brake = MAX_BRAKE
	elif throttle < 0.0 and linear_velocity.length() > 1.5:
		# Reverse while rolling forwards is the brake, as it is in every car game.
		brake = MAX_BRAKE * 0.7
		engine_force = 0.0
	else:
		brake = 0.0
		# Falls away with speed so the top end is a limit rather than a wall.
		var fade := 1.0 - clampf(speed_kmh / (TOP_SPEED * 3.6), 0.0, 1.0)
		engine_force = throttle * MAX_ENGINE_FORCE * maxf(fade, 0.12)

	if Input.is_key_pressed(KEY_E) and _exit_armed:
		exit()


func _process(_dt: float) -> void:
	if not _occupied:
		return
	# The chase camera trails the car with a lag, which is what sells speed. Snapping it to
	# the body makes the world look like it is rotating around a stationary car.
	if camera == null:
		return
	var wanted := global_transform * Vector3(0.0, 2.35, 6.2)
	camera.global_position = camera.global_position.lerp(wanted, 0.12)
	var look := global_transform * Vector3(0.0, 1.1, -6.0)
	camera.look_at(look, Vector3.UP)
