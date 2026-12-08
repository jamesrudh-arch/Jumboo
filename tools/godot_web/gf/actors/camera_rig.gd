extends Node3D
## Third-person camera. Independent of the character — it follows but never snaps to his facing,
## which is what makes the game read as LEVERAGE rather than a corridor shooter.
##
## Right stick / mouse orbits. The camera collides with the world so it never ends up inside a wall.

@export var distance := 3.4
@export var height := 1.55
@export var sensitivity := 0.0032
@export var stick_sensitivity := 2.4
@export var min_pitch := -38.0
@export var max_pitch := 32.0
@export var follow_lerp := 9.0

var target: Node3D
var yaw := 0.0
var pitch := -8.0

var _cam: Camera3D
var _ray: RayCast3D


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.name = "FollowCamera"
	_cam.fov = 68.0
	_cam.near = 0.08
	_cam.far = 220.0
	_cam.current = true
	add_child(_cam)

	_ray = RayCast3D.new()
	_ray.name = "CameraProbe"
	_ray.enabled = true
	_ray.collide_with_areas = false
	add_child(_ray)

	print("CAMERA third-person ready")


func _process(delta: float) -> void:
	if target == null:
		return
	_read_look(delta)
	_place(delta)


func _read_look(delta: float) -> void:
	# Gamepad right stick
	var rx := Input.get_action_strength("look_right") - Input.get_action_strength("look_left")
	var ry := Input.get_action_strength("look_down") - Input.get_action_strength("look_up")
	if abs(rx) > 0.02 or abs(ry) > 0.02:
		yaw -= rx * stick_sensitivity * delta
		pitch = clamp(pitch - ry * stick_sensitivity * 0.7 * delta, min_pitch, max_pitch)

	# Mouse motion is handled in _unhandled_input so the two look paths never fight.


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * sensitivity
		pitch = clamp(pitch - event.relative.y * sensitivity, min_pitch, max_pitch)
	elif event is InputEventMouseButton and event.pressed:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _place(delta: float) -> void:
	var focus := target.global_position + Vector3(0, height, 0)

	var dir_basis := Basis.from_euler(Vector3(deg_to_rad(pitch), yaw, 0))
	var offset := dir_basis * Vector3(0, 0, distance)

	# Collision: keep the camera in front of whatever it would otherwise pass through
	var allowed := distance
	_ray.global_position = focus
	_ray.target_position = offset
	_ray.force_raycast_update()
	if _ray.is_colliding():
		var hit := _ray.get_collision_point()
		allowed = max(0.6, focus.distance_to(hit) - 0.18)

	var desired := focus + offset.normalized() * allowed
	_cam.global_position = _cam.global_position.lerp(desired, clamp(delta * follow_lerp, 0.0, 1.0))
	_cam.look_at(focus, Vector3.UP)
