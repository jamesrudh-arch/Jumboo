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
@export var brake_force := 28.0
@export var handbrake_force := 60.0
@export var max_steer := 0.55
@export var steer_speed := 2.6
## Steering reduces with speed so the car is not twitchy at 20 m/s but still turns in a yard.
@export var steer_falloff := 0.055

var driver: Node3D = null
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
		# Only arrest the car once it is actually resting on its wheels. Zeroing linear_velocity while the
		# chassis is still dropping onto its springs freezes it in mid-air - which immediately showed up as
		# "grounded=0/4, settle_y=1.235" in the test. Vertical motion is preserved so it can settle.
		if _any_wheel_grounded() and linear_velocity.length() < 0.6:
			brake = brake_force * 4.0
			linear_velocity = Vector3(0.0, linear_velocity.y, 0.0)
			angular_velocity = Vector3.ZERO
		return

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
