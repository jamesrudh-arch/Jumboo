extends CharacterBody3D
## Third-person player controller for Marcus.
##
## Built to serve V10's stated gameplay verbs directly, because the mission dossiers name them repeatedly:
## "investigate, traversal, first phone call, basic interaction", "tailing, stealth, traffic awareness,
## evidence capture", "environmental puzzle, social choice, vertical traversal". So this controller ships
## walk/run, a real jump with gravity, a head-turning look, and an interaction probe - the substrate that
## investigation, traversal and evidence capture sit on.

@export var walk_speed := 2.6
@export var run_speed := 5.2
@export var acceleration := 12.0
@export var jump_velocity := 4.4
@export var mouse_sensitivity := 0.0032
@export var interact_distance := 2.4

@onready var camera_pivot: Node3D = get_node_or_null("../CameraPivot")
@onready var model: Node3D = get_node_or_null("Model")
@onready var camera: Camera3D = get_node_or_null("../CameraPivot/Camera3D")

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _focused: Node3D = null
var _anim: AnimationPlayer = null

signal interact_available(target: Node3D)
signal interact_cleared()
signal interact_pressed(target: Node3D)

var can_move := true


func _ready() -> void:
	if model:
		_anim = _find_anim(model)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and camera_pivot:
		camera_pivot.rotate_y(-event.relative.x * mouse_sensitivity)
		if camera:
			camera.rotate_x(-event.relative.y * mouse_sensitivity)
			camera.rotation.x = clampf(camera.rotation.x, -1.2, 0.7)
	if event.is_action_pressed("ui_cancel"):
		# Give the mouse back rather than trapping the player.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("interact") and _focused:
		emit_signal("interact_pressed", _focused)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input := Vector2.ZERO
	if can_move:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")

	# Movement is camera-relative, which is what makes a third-person controller feel correct.
	var basis_y := camera_pivot.global_transform.basis if camera_pivot else global_transform.basis
	var fwd := -basis_y.z
	var right := basis_y.x
	fwd.y = 0.0
	right.y = 0.0
	fwd = fwd.normalized()
	right = right.normalized()

	var dir := (right * input.x + fwd * -input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var speed := run_speed if Input.is_action_pressed("run") else walk_speed
	var target := dir * speed
	velocity.x = move_toward(velocity.x, target.x, acceleration * speed * delta)
	velocity.z = move_toward(velocity.z, target.z, acceleration * speed * delta)

	if can_move and Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	move_and_slide()

	# Face the direction of travel, so the character reads correctly without an animation set.
	if dir.length() > 0.1 and model:
		var want := atan2(dir.x, dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, want, 12.0 * delta)

	if _anim and _anim.has_animation("Idle") and _anim.has_animation("Run"):
		var moving := Vector2(velocity.x, velocity.z).length() > 0.4
		if moving and _anim.current_animation != "Run":
			_anim.play("Run")
		elif not moving and _anim.current_animation != "Idle":
			_anim.play("Idle")

	_update_focus()


## Looks for the nearest interactable within reach and tells the HUD about it. This is the mechanism behind
## "investigate" and "evidence capture": the world exposes Interactable nodes and the player finds them.
func _update_focus() -> void:
	var best: Node3D = null
	var best_d := interact_distance
	for n in get_tree().get_nodes_in_group("interactable"):
		if not (n is Node3D):
			continue
		var d := global_position.distance_to((n as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = n
	if best != _focused:
		_focused = best
		if _focused:
			emit_signal("interact_available", _focused)
		else:
			emit_signal("interact_cleared")


func current_focus() -> Node3D:
	return _focused
