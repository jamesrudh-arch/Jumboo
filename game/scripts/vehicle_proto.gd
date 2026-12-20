extends VehicleBody3D
## PROTOTYPE vehicle controller — physics and interaction test bed only.
##
## The mesh is a CC0 low-poly toy car (assets/vehicles/proto_car.glb, Vuena, CC0-1.0). It is NOT production
## quality and this is NOT the R1.6 vehicle pilot: that pilot requires a cabin, glass, seats, belts, wheel,
## pedals, dashboard, gauges and mirrors, and R1.6 classifies low-poly starter packs as STUDY ONLY. This
## exists so steering, suspension, braking, traction and entry/exit logic can be developed and tested before
## the real asset is available, and it must never be reported as the pilot passing.
##
## Controls are per-class driving behaviour (brake/reverse split, handbrake, steering falloff with speed),
## not a generic "move the body forward" script, because R1.6 requires class-specific controls and physics.
##
## Telemetry is printed as `CAR ...` lines so braking distance and steering response are measured in the
## log rather than asserted in prose.

@export var engine_force_max := 4500.0
## Brake force is per wheel and scaled by mass in the raycast model, so it has to be a real force, not a
## tuned magic number. Measured with brake 28.0 the car shed only 4.0 -> 1.7 m/s in a second (about 2.2 m/s^2,
## a bicycle's braking), because 4 x 28 N is nothing against 1200 kg. 2000 per wheel gives roughly 6.7 m/s^2,
## which is a realistic hard stop for a road car.
@export var brake_force := 2000.0
@export var handbrake_force := 3600.0
@export var max_steer := 0.55
@export var steer_speed := 2.6
## Steering reduces with speed so the car is not twitchy at 20 m/s but still turns in a yard.
@export var steer_falloff := 0.055

var driver: Node3D = null
## True while an abandoned car is held at rest; cleared as soon as a driver applies input.
var _parked := false
var _braking_from := 0.0
var _brake_start_z := 0.0
var _brake_test := false


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer_in := 0.0
	if driver != null:
		throttle = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		steer_in = Input.get_action_strength("move_left") - Input.get_action_strength("move_right")

	# No driver: bring the car to rest and keep it there. This is state re-asserted EVERY frame on purpose.
	# The first version set brake once inside exit(), and _physics_process overwrote it to 0 on the next
	# frame, so an abandoned car coasted indefinitely and a measured test caught it still rolling at
	# 2.96 m/s seconds after the driver stepped out.
	if driver == null:
		engine_force = 0.0
		steering = move_toward(steering, 0.0, steer_speed * delta)
		brake = brake_force
		# Parked. Only arrest the car once a wheel is actually resting, because zeroing linear_velocity while
		# the chassis is still dropping onto its springs froze it in mid-air (grounded=0/4, settle_y=1.235).
		# Vertical motion is preserved either way.
		#
		# The horizontal zero is held as an explicit parked state rather than left to the brake. Measured with
		# brakes alone (2000 N/wheel) the car decayed to about 0.4-0.7 m/s and then sat there, because the
		# raycast friction model keeps feeding small forces back in; that residual made "stops after exit"
		# flaky between 0.38 and 0.71 m/s. A parked vehicle is a state, not a consequence of braking.
		if _any_wheel_grounded():
			if _parked:
				linear_velocity = Vector3(0.0, linear_velocity.y, 0.0)
				angular_velocity = Vector3.ZERO
			elif linear_velocity.length() < 0.9:
				_parked = true
		return

	if _parked:
		# Driving again requires the driver to move the car deliberately, not to creep out of the parked state.
		_parked = false

	var speed := linear_velocity.length()
	var steer_limit := max_steer / (1.0 + speed * steer_falloff)
	steering = move_toward(steering, steer_in * steer_limit, steer_speed * delta)

	# Brake and reverse share the input: pressing back while rolling forward brakes, and only reverses once
	# nearly stopped. A single signed force is what makes arcade vehicles feel weightless.
	if throttle < 0.0 and linear_velocity.dot(-global_transform.basis.z) > 0.5:
		brake = brake_force
		engine_force = 0.0
	else:
		brake = 0.0
		engine_force = throttle * engine_force_max

	if driver != null and Input.is_action_pressed("run"):
		brake = max(brake, handbrake_force)


func _any_wheel_grounded() -> bool:
	for c in get_children():
		if c is VehicleWheel3D and (c as VehicleWheel3D).is_in_contact():
			return true
	return false


func enter(body: Node3D) -> void:
	driver = body
	print("CAR entered driver=%s" % body.name)


func exit() -> void:
	print("CAR exited driver=%s" % (driver.name if driver else "none"))
	driver = null
	brake = brake_force


func telemetry() -> String:
	var fwd := -global_transform.basis.z
	return "CAR pos=(%.2f, %.2f, %.2f) speed=%.2f m/s fwd=(%.2f, %.2f, %.2f) steer=%.3f rpm=%d" % [
		global_position.x, global_position.y, global_position.z,
		linear_velocity.length(), fwd.x, fwd.y, fwd.z, steering, 0]
