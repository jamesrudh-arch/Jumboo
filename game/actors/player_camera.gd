extends Node3D
## Third-person camera.
##
## The camera is a rig the player steers, not a mount on the character. It orbits the player,
## pushes in when a wall comes between them, and settles back out again — the behaviour that
## makes an open-world camera stop being a nuisance in an alley, which is most of Ashfall.
##
## It also owns the yaw the player controller reads, so movement is always relative to what the
## player can see.

const CityLayout = preload("res://core/city_layout.gd")

@export var distance := 4.4
@export var min_distance := 1.1
@export var height := 1.62
@export var pitch_min := -0.62
@export var pitch_max := 0.72
@export var sensitivity := 0.0032
@export var stick_speed := 2.6
@export var follow_rate := 9.0

var yaw: float = 0.0
var pitch: float = -0.16
var target: Node3D

var _cam: Camera3D
var _current_distance := 4.4
var _look_offset := Vector3.ZERO
var _shake := 0.0
var _stick := Vector2.ZERO


func _ready() -> void:
	_cam = Camera3D.new()
	_cam.name = "Camera"
	_cam.fov = 68.0
	_cam.near = 0.08
	_cam.far = 2600.0
	add_child(_cam)
	_cam.current = true


func set_stick(v: Vector2) -> void:
	_stick = v


func look_by(delta_px: Vector2) -> void:
	yaw -= delta_px.x * sensitivity
	pitch = clampf(pitch - delta_px.y * sensitivity, pitch_min, pitch_max)


func add_shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


func _physics_process(delta: float) -> void:
	if _stick.length() > 0.05:
		yaw -= _stick.x * stick_speed * delta
		pitch = clampf(pitch - _stick.y * stick_speed * 0.6 * delta, pitch_min, pitch_max)

	if target == null:
		return

	var focus := target.global_position + Vector3(0, height, 0)
	# Lag the focus point so a sprint does not drag the camera with the character's every step.
	_look_offset = _look_offset.lerp(Vector3.ZERO, clampf(follow_rate * delta, 0.0, 1.0))
	focus += _look_offset

	var basis_dir := Vector3(
		sin(yaw) * cos(pitch),
		-sin(pitch) + 0.28,
		cos(yaw) * cos(pitch)
	).normalized()

	var want := distance
	# Obstruction: sweep from the focus outward and stop at the first wall. Without this the
	# camera spends every alley sequence inside a building.
	var space := get_world_3d().direct_space_state
	var from := focus
	var to := focus + basis_dir * distance
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	q.exclude = [target.get_rid()] if target is CollisionObject3D else []
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want = maxf(min_distance, from.distance_to(hit["position"]) - 0.22)

	# Snap in fast, ease out slowly: pulling in prevents the wall fill, easing out prevents the
	# camera pumping in and out at the edge of an occluder.
	if want < _current_distance:
		_current_distance = lerpf(_current_distance, want, clampf(22.0 * delta, 0.0, 1.0))
	else:
		_current_distance = lerpf(_current_distance, want, clampf(4.0 * delta, 0.0, 1.0))

	var pos := focus + basis_dir * _current_distance
	# Never let the camera drop through the ground or the district's floor height.
	var ground := CityLayout.ground_at(pos.x, pos.z) + 0.35
	pos.y = maxf(pos.y, ground)

	if _shake > 0.001:
		var s := _shake * 0.14
		pos += Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))
		_shake = lerpf(_shake, 0.0, clampf(6.0 * delta, 0.0, 1.0))

	global_position = pos
	_cam.look_at(focus, Vector3.UP)


func current_camera() -> Camera3D:
	return _cam
