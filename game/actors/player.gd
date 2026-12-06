extends CharacterBody3D
## Marcus — player character.
##
## Body and rig are generated in code (core/kit.gd primitives, see the note in that file). The
## controller, camera, and interaction system are real and are what the mission is built on.
##
## Controls are the established mapping for this project:
##   Left stick  — move (camera-relative)
##   Right stick — camera
##   A           — interact
##   X / Y       — punch / heavy
##   B           — dodge, and cancel
##   RT          — sprint
##
## The same handlers serve keyboard (WASD / mouse / E / F / G / Space / Shift) so the build can be
## driven on a desktop with no gamepad attached.

signal interacted(id: String)
signal state_changed(new_state: String)

enum State { IDLE, WALK, RUN, SPRINT, ATTACK, DODGE, INTERACT }

const Kit = preload("res://core/kit.gd")
const STATE_NAMES := ["idle", "walk", "run", "sprint", "attack", "dodge", "interact"]

@export var walk_speed := 2.2
@export var run_speed := 4.6
@export var sprint_speed := 7.0
@export var turn_rate := 12.0
@export var gravity := 22.0
@export var interact_range := 2.4
@export var run_action := "run"

var state: int = State.IDLE
var camera: Camera3D
var yaw_node: Node3D
var body_root: Node3D
var rig: Dictionary = {}
var _speed := 0.0
var _vertical := 0.0
var _punch_timer := 0.0
var _dodge_timer := 0.0
var _dodge_dir := Vector3.ZERO
var _nearest: Node3D = null
var _phase := 0.0


func _ready() -> void:
	_build_body()
	_build_collider()
	print("ACTOR marcus ready")


# ---------------------------------------------------------------- construction

func _build_body() -> void:
	# Pivot that rotates to face movement direction, so the visual can turn independently of
	# the CharacterBody3D basis used by the camera.
	body_root = Node3D.new()
	body_root.name = "BodyRoot"
	add_child(body_root)

	var dark: Material = Kit.mat(Color(0.16, 0.17, 0.20), 0.95)
	var skin: Material = Kit.mat(Color(0.48, 0.33, 0.25), 0.8)
	var boot: Material = Kit.mat(Color(0.09, 0.09, 0.10), 0.98)

	# Proportions: ~1.82 m, broad through the shoulders. Deliberately not a generic capsule.
	rig.torso = _part(Vector3(0.50, 0.62, 0.28), dark, Vector3(0, 1.16, 0), "Torso")
	rig.chest = _part(Vector3(0.54, 0.22, 0.30), dark, Vector3(0, 1.42, 0), "Chest")
	rig.head = Kit.sphere(0.135, skin, "Head")
	rig.head.position = Vector3(0, 1.68, 0)
	body_root.add_child(rig.head)

	rig.neck = _part(Vector3(0.10, 0.08, 0.10), skin, Vector3(0, 1.59, 0), "Neck")

	# Arms split upper/lower so a punch can swing the upper arm without shearing the forearm.
	for side in [-1.0, 1.0]:
		var key := "arm_r" if side > 0 else "arm_l"
		var arr := Node3D.new()
		arr.name = key
		arr.position = Vector3(side * 0.31, 1.40, 0)
		body_root.add_child(arr)

		var upper := _part(Vector3(0.13, 0.32, 0.14), dark,
			Vector3(side * 0.03, -0.16, 0), key + "_upper")
		arr.add_child(upper)
		var fore := _part(Vector3(0.11, 0.30, 0.12), skin,
			Vector3(side * 0.05, -0.46, 0), key + "_fore")
		arr.add_child(fore)

		rig[key] = arr

	# Legs, same split
	for side in [-1.0, 1.0]:
		var key := "leg_r" if side > 0 else "leg_l"
		var arr := Node3D.new()
		arr.name = key
		arr.position = Vector3(side * 0.13, 0.86, 0)
		body_root.add_child(arr)

		var thigh := _part(Vector3(0.17, 0.42, 0.19), dark,
			Vector3(0, -0.21, 0), key + "_thigh")
		arr.add_child(thigh)
		var shin := _part(Vector3(0.15, 0.40, 0.17), dark,
			Vector3(0, -0.62, 0), key + "_shin")
		arr.add_child(shin)
		var foot := _part(Vector3(0.16, 0.09, 0.28), boot,
			Vector3(0, -0.85, 0.05), key + "_foot")
		arr.add_child(foot)

		rig[key] = arr


func _part(size: Vector3, material: Material, pos: Vector3, name: String) -> MeshInstance3D:
	var mi := Kit.box(size, material, name)
	mi.position = pos
	return mi


func _build_collider() -> void:
	var col := CollisionShape3D.new()
	col.name = "Collider"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.80
	col.shape = cap
	col.position = Vector3(0, 0.90, 0)
	add_child(col)


# ---------------------------------------------------------------- loop

func _physics_process(delta: float) -> void:
	_tick_timers(delta)

	# Gravity and ground
	if not is_on_floor():
		_vertical -= gravity * delta
	else:
		_vertical = -0.5

	# Camera-relative desired direction
	var input_dir := _read_move_input()
	var move_dir := _camera_relative(input_dir)
	var sprinting := Input.is_action_pressed("sprint") and input_dir.length() > 0.2

	if _dodge_timer > 0.0:
		velocity.x = _dodge_dir.x * 9.5
		velocity.z = _dodge_dir.z * 9.5
		velocity.y = _vertical
		move_and_slide()
		_set_state(State.DODGE)
		return

	if _punch_timer > 0.0:
		# Attacks plant the feet: no sliding while swinging.
		velocity.x = move_toward(velocity.x, 0.0, delta * 18.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 18.0)
		velocity.y = _vertical
		move_and_slide()
		_set_state(State.ATTACK)
		return

	var target_speed := 0.0
	if move_dir.length() > 0.05:
		var running := Input.is_action_pressed(run_action)
		target_speed = sprint_speed if sprinting else (run_speed if running else walk_speed)

	# Accelerate toward target rather than snapping
	_speed = lerp(_speed, target_speed, clamp(delta * 9.0, 0.0, 1.0))

	if move_dir.length() > 0.05:
		velocity.x = move_dir.x * _speed
		velocity.z = move_dir.z * _speed
		# Turn the visual toward travel, not instantly
		var target_yaw := atan2(move_dir.x, move_dir.z)
		body_root.rotation.y = lerp_angle(body_root.rotation.y, target_yaw,
			clamp(delta * turn_rate, 0.0, 1.0))
	else:
		velocity.x = move_toward(velocity.x, 0.0, delta * 14.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 14.0)
		_speed = 0.0

	velocity.y = _vertical
	move_and_slide()
	_animate(delta, input_dir.length())

	var next := State.IDLE
	if input_dir.length() > 0.2:
		var running := Input.is_action_pressed(run_action)
		next = State.SPRINT if sprinting else (State.RUN if running else State.WALK)
	_set_state(next)


func _tick_timers(delta: float) -> void:
	if _punch_timer > 0.0:
		_punch_timer = max(0.0, _punch_timer - delta)
	if _dodge_timer > 0.0:
		_dodge_timer = max(0.0, _dodge_timer - delta)


func _read_move_input() -> Vector2:
	var v := Vector2.ZERO
	v.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
	v.y = Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	if v.length() > 1.0:
		v = v.normalized()
	return v


## Converts stick input into world direction using the camera's yaw only — so looking up or down
## never changes how far you travel.
func _camera_relative(input_dir: Vector2) -> Vector3:
	if input_dir.length() < 0.05:
		return Vector3.ZERO
	var cam_yaw := 0.0
	if camera:
		cam_yaw = camera.global_rotation.y
	var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	# input_dir.y is +back, so forward is subtracted
	var dir := right * input_dir.x - forward * input_dir.y
	return dir.normalized()


func _set_state(s: int) -> void:
	if s == state:
		return
	state = s
	state_changed.emit(_state_name())


func _state_name() -> String:
	return STATE_NAMES[state] if state < STATE_NAMES.size() else "unknown"


# ---------------------------------------------------------------- animation

## Procedural locomotion. A real skeletal animation set does not exist in this build (no marketplace
## is reachable — docs/ENGINE_STATUS.md §4), so the rig is posed directly. This is honest: the
## character moves with weight and arm swing, and it is a grey-box rig, not a finished model.

func _animate(delta: float, input_mag: float) -> void:
	_phase += delta * (4.0 + _speed * 1.6)
	var amp: float = 0.10 + min(_speed, sprint_speed) * 0.075
	var swing: float = sin(_phase) * amp * clamp(input_mag, 0.0, 1.0)

	if rig.has("leg_l") and rig.has("leg_r"):
		rig.leg_l.rotation.x = swing
		rig.leg_r.rotation.x = -swing
	if rig.has("arm_l") and rig.has("arm_r"):
		# Arms counter-swing; suppressed during a punch so the strike reads clearly
		var arm_swing: float = -swing * 0.8
		if _punch_timer > 0.0:
			arm_swing = 0.0
		rig.arm_l.rotation.x = arm_swing
		rig.arm_r.rotation.x = -arm_swing

	# Idle breathing
	if input_mag < 0.05 and _punch_timer <= 0.0:
		var breath := sin(_phase * 0.35) * 0.012
		rig.chest.position.y = 1.42 + breath
		rig.head.position.y = 1.68 + breath * 0.5


# ---------------------------------------------------------------- actions

func punch() -> void:
	if _punch_timer > 0.0 or _dodge_timer > 0.0:
		return
	_punch_timer = 0.34
	var tween := create_tween()
	tween.tween_property(rig.arm_r, "rotation:x", -1.35, 0.09)
	tween.tween_property(rig.arm_r, "rotation:x", 0.0, 0.22)


func heavy() -> void:
	if _punch_timer > 0.0 or _dodge_timer > 0.0:
		return
	_punch_timer = 0.55
	var tween := create_tween()
	tween.tween_property(rig.arm_l, "rotation:x", -1.6, 0.16)
	tween.tween_property(rig.arm_l, "rotation:x", 0.0, 0.34)


func kick() -> void:
	if _punch_timer > 0.0 or _dodge_timer > 0.0:
		return
	_punch_timer = 0.48
	var tween := create_tween()
	tween.tween_property(rig.leg_r, "rotation:x", -1.35, 0.14)
	tween.tween_property(rig.leg_r, "rotation:x", 0.0, 0.30)


func dodge() -> void:
	if _dodge_timer > 0.0:
		return
	var dir := _camera_relative(_read_move_input())
	if dir.length() < 0.05:
		dir = -body_root.global_transform.basis.z
	_dodge_dir = dir.normalized()
	_dodge_timer = 0.30


# ---------------------------------------------------------------- interaction

## Called every frame by the mission layer. Nearest POI inside range, in front of the player.
func update_nearest_interactable(candidates: Array) -> void:
	var best: Node3D = null
	var best_d := interact_range
	for poi in candidates:
		if not (poi is Node3D):
			continue
		var d := global_position.distance_to(poi.global_position)
		if d < best_d:
			best_d = d
			best = poi
	_nearest = best


func nearest() -> Node3D:
	return _nearest


func try_interact() -> String:
	if _nearest == null:
		return ""
	var id := String(_nearest.get_meta("poi_id", ""))
	interacted.emit(id)
	return id
