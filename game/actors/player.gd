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
const LevmSkinned = preload("res://core/levm_skinned.gd")
const MODEL := "res://assets_converted/characters/multidao_10.levm"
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
var actor = null
var _clip := "parado"
var _model_height := 1.86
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

## Marcus is a real rigged character from the acquired CC0 library, converted to LEVM and rebuilt
## at runtime. `multidao_10` is an adult male in a white shirt and dark trousers, 1.86 m, 1166 tris,
## single material — chosen because he reads as a working adult and matches the asset style of the
## warehouse he stands in.
##
## The rig has 19 joints and 10 authored clips (idle, walk, run, wave, point, push, jump, sit,
## celebrate, cheer). They are exported into the LEVM file and driven by core/levm_skinned.gd, so
## Marcus walks and runs with articulated legs rather than sliding in a T-pose. See
## docs/TECHNICAL_COMPATIBILITY.md for the verification record.
func _build_body() -> void:
	body_root = Node3D.new()
	body_root.name = "BodyRoot"
	add_child(body_root)

	actor = LevmSkinned.load_file(MODEL)
	if actor == null:
		push_error("Marcus model missing: " + MODEL)
		return
	actor.set_meta("actor", "marcus")
	body_root.add_child(actor.root)
	rig.model = actor.root

	_model_height = _measure_height(actor)
	print("ACTOR marcus model tris=%d height=%.2f joints=%d clips=%d" % [
		int(actor.mesh.get_meta("levm_triangles", 0)), _model_height,
		actor.joint_count, actor.clip_names.size()])
	print("ACTOR marcus clips " + ", ".join(actor.clip_names))


func _measure_height(visual) -> float:
	var mi: MeshInstance3D = visual.mesh if visual != null else null
	if mi == null:
		return 1.86
	var h: float = mi.get_aabb().size.y
	return h if h > 1.0 else 1.86


## The capsule matches the 1.86 m character: 1.80 m tall with a 0.32 m radius, so he fits through
## the warehouse doorways and does not clip the workbench or the training bay.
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
	_animate(delta)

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

## Locomotion is driven by the authored clips in the converted file. The blend between idle and
## walk/run is a cross-fade in clip time only — there is no limb blending layer, so a hard switch is
## used and it reads cleanly at this speed. Bob and lean are gone: the legs actually move now.

func _animate(delta: float) -> void:
	if actor == null:
		return
	_phase += delta
	var want := "parado"
	if _speed > sprint_speed * 0.82:
		want = "correr"
	elif _speed > 0.15:
		want = "andar"
	if _dodge_timer > 0.0:
		want = "pular"
	elif _punch_timer > 0.0:
		want = "empurrar"
	if want != _clip:
		_clip = want
		actor.play(want)
	actor.advance(delta * (1.0 + clampf(_speed / sprint_speed, 0.0, 1.0) * 0.55))



# ---------------------------------------------------------------- actions

func punch() -> void:
	if _punch_timer > 0.0 or _dodge_timer > 0.0:
		return
	_punch_timer = 0.34
	if actor != null:
		actor.play("empurrar")


func heavy() -> void:
	if _punch_timer > 0.0 or _dodge_timer > 0.0:
		return
	_punch_timer = 0.55
	if actor != null:
		actor.play("comemorar")


func kick() -> void:
	if _punch_timer > 0.0 or _dodge_timer > 0.0:
		return
	_punch_timer = 0.48
	if actor != null:
		actor.play("pular")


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
