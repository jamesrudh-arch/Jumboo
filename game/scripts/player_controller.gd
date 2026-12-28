extends CharacterBody3D
## (combat additions below)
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

const Combat = preload("res://scripts/combat.gd")
const AnimResolver = preload("res://scripts/anim_resolver.gd")

signal attack_swung()
signal damaged(amount: int, remaining: int)

var _fight = null
var _attack_anim_t := 0.0

@onready var camera_pivot: Node3D = get_node_or_null("../CameraPivot")
@onready var model: Node3D = get_node_or_null("Model")
@onready var camera: Camera3D = get_node_or_null("../CameraPivot/CameraArm/Camera3D")

## Arena fix: the spring arm must not collide with the player's own capsule. Without this the arm can
## resolve its length against the player and snap the camera into the character, and inside interiors it
## punched through the room's rear wall so the camera sat outside the room looking at wall backfaces.
func _setup_camera_arm() -> void:
	var arm: SpringArm3D = get_node_or_null("../CameraPivot/CameraArm")
	if arm:
		arm.add_excluded_object(get_rid())

# The camera sits at the end of a SpringArm3D so walls and ceilings cannot be clipped through. Pitch is
# applied to the arm (which rotates the camera about the pivot); the camera itself must stay unrotated or
# the spring would aim along the wrong axis.
@onready var camera_arm: SpringArm3D = get_node_or_null("../CameraPivot/CameraArm")

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _focused: Node3D = null
var _anim: AnimationPlayer = null
var _last_web_move_log_usec := 0
var _last_web_motion_sample_active := false
var _last_web_modal_log_usec := 0

signal interact_available(target: Node3D)
signal interact_cleared()
signal interact_pressed(target: Node3D)

var can_move := true


func _ready() -> void:
	_setup_camera_arm()
	add_to_group("player")
	if model:
		_anim = _find_anim(model)
	_fight = Combat.Fighter.new(self, {
		"on_attack_start": func(): _on_attack_start(),
		"on_hit": func(a, dmg, rng, arc): _resolve_attack(a, dmg, rng, arc),
		"on_damaged": func(amount, hp): _on_damaged(amount, hp),
		"on_died": func(): _on_died(),
	})
	_fight.max_health = 100
	_fight.health = 100
	_fight.damage = 22
	add_child(_fight)
	if OS.has_feature("web"):
		var view_basis := camera_pivot.global_transform.basis if camera_pivot else global_transform.basis
		var view_right := view_basis.x
		var view_forward := -view_basis.z
		print("[M01_PLAYER_MOVE] phase=neutral monotonic_us=%d position=%s velocity=%s input=(0.0, 0.0) strength=0.00000 can_move=%s modal=false view_right=(%.4f, %.4f) view_forward=(%.4f, %.4f)" % [
			Time.get_ticks_usec(), str(global_position), str(velocity), str(can_move), view_right.x, view_right.z, view_forward.x, view_forward.z])


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null


## Applied every frame from the touch layer; desktop uses mouse motion instead.
func apply_look(delta_px: Vector2) -> void:
	if camera_pivot:
		camera_pivot.rotate_y(-delta_px.x * mouse_sensitivity * 1.6)
	if camera_arm:
		camera_arm.rotation.x = clampf(camera_arm.rotation.x - delta_px.y * mouse_sensitivity * 1.6, -1.2, 0.7)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and camera_pivot:
		camera_pivot.rotate_y(-event.relative.x * mouse_sensitivity)
		if camera_arm:
			camera_arm.rotation.x = clampf(camera_arm.rotation.x - event.relative.y * mouse_sensitivity, -1.2, 0.7)
	if event.is_action_pressed("ui_cancel"):
		# Give the mouse back rather than trapping the player.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseButton and event.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed("interact") and _focused:
		if OS.has_feature("web"):
			print("[M01_PLAYER_INTERACT] monotonic_us=%d target=%s input=%s" % [
				Time.get_ticks_usec(), _focused.name, event.get_class()])
		emit_signal("interact_pressed", _focused)
	if event.is_action_pressed("attack") and _fight and _fight.can_attack():
		_fight.start_attack()


func _process(_delta: float) -> void:
	for controls in get_tree().get_nodes_in_group("touch_controls"):
		if not controls.has_method("take_look_delta"):
			continue
		var look_delta: Vector2 = controls.take_look_delta()
		if look_delta == Vector2.ZERO:
			continue
		apply_look(look_delta)
		if OS.has_feature("web"):
			print("[M01_PLAYER_LOOK] monotonic_us=%d delta=%s yaw=%.5f pitch=%.5f" % [
				Time.get_ticks_usec(), str(look_delta), camera_pivot.rotation.y if camera_pivot else 0.0,
					camera_arm.rotation.x if camera_arm else 0.0])
		if OS.has_feature("web") and _dialogue_is_active():
			print("[M01_DIALOGUE] event=look_during_dialogue monotonic_us=%d" % Time.get_ticks_usec())
		break


func _dialogue_is_active() -> bool:
	for dialogue in get_tree().get_nodes_in_group("dialogue_ui"):
		if dialogue.has_method("is_active") and bool(dialogue.is_active()):
			return true
	return false


func _physics_process(delta: float) -> void:
	if _attack_anim_t > 0.0:
		_attack_anim_t -= delta
	if not is_on_floor():
		velocity.y -= _gravity * delta

	var input := Vector2.ZERO
	var dialogue_modal := _dialogue_is_active()
	if can_move and not dialogue_modal:
		# Apply the touch stick's single circular deadzone to the combined 2D vector.
		# The default Input.get_vector deadzone is 0.5, which discarded a valid 0.395 drag.
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.18)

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

	if can_move and not dialogue_modal and Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = jump_velocity

	move_and_slide()
	if OS.has_feature("web"):
		var now := Time.get_ticks_usec()
		var planar_speed := Vector2(velocity.x, velocity.z).length()
		var input_active := input.length() > 0.0001
		var motion_active := input_active or planar_speed > 0.05
		if motion_active or _last_web_motion_sample_active:
			if now - _last_web_move_log_usec >= 100000:
				_last_web_move_log_usec = now
				print("[M01_PLAYER_MOVE] monotonic_us=%d position=%s velocity=%s input=%s strength=%.5f can_move=%s modal=%s view_right=(%.4f, %.4f) view_forward=(%.4f, %.4f)" % [
					now, str(global_position), str(velocity), str(input), input.length(), str(can_move), str(dialogue_modal),
					right.x, right.z, fwd.x, fwd.z])
		if _last_web_motion_sample_active and not motion_active:
			print("[M01_PLAYER_MOVE] phase=stopped monotonic_us=%d position=%s velocity=%s input=%s strength=%.5f" % [
				now, str(global_position), str(velocity), str(input), input.length()])
			if dialogue_modal and now - _last_web_modal_log_usec >= 250000:
				_last_web_modal_log_usec = now
				print("[M01_PLAYER_MODAL] monotonic_us=%d position=%s velocity=%s move_input=%s strength=%.5f dialog=true" % [
					now, str(global_position), str(velocity), str(input), input.length()])
			_last_web_motion_sample_active = motion_active

	# Face the direction of travel, so the character reads correctly without an animation set.
	if dir.length() > 0.1 and model:
		var want := atan2(dir.x, dir.z)
		model.rotation.y = lerp_angle(model.rotation.y, want, 12.0 * delta)

	# Resolve through the shared table, not by guessing clip names. The rig's clips are UAL-style
	# (`ual_Idle_Loop`, `ual_Jog_Fwd_Loop`); asking for "Idle" never matched and left Marcus frozen in
	# whatever pose the importer picked - the crouched guard stance the owner flagged.
	if _anim:
		var planar := Vector2(velocity.x, velocity.z).length()
		var want := "idle"
		if planar > 4.6:
			want = "sprint"
		elif planar > 0.4:
			want = "run"
		var clip := AnimResolver.resolve(_anim, want)
		if clip != "" and _anim.current_animation != clip:
			_anim.play(clip)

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
		if d > best_d:
			continue
		# Respect each target's own reach, so an NPC can be spoken to before you are inside it.
		if n.has_method("can_interact") and not n.can_interact():
			continue
		var r := interact_distance
		if n.get("interact_range") != null:
			r = float(n.get("interact_range"))
		if d <= r:
			best_d = d
			best = n
	if best != _focused:
		_focused = best
		if OS.has_feature("web"):
			print("[M01_PLAYER_FOCUS] monotonic_us=%d target=%s position=%s" % [
				Time.get_ticks_usec(), _focused.name if _focused else "none", str(global_position)])
		if _focused:
			emit_signal("interact_available", _focused)
		else:
			emit_signal("interact_cleared")


func current_focus() -> Node3D:
	return _focused


# ------------------------------------------------------------------ combat

func fighter():
	return _fight


func health() -> int:
	return _fight.health if _fight else 0


func _on_attack_start() -> void:
	_attack_anim_t = 0.30
	AnimResolver.play(_anim, "attack")
	emit_signal("attack_swung")


## Sweeps every enemy in the facing arc. Resolving on the attacker side keeps one authority for what
## counts as a hit, which is what the enemy's own damage path assumes.
func _resolve_attack(attacker: Node, dmg: int, rng: float, arc: float) -> void:
	var facing := -global_transform.basis.z
	for e in get_tree().get_nodes_in_group("enemy"):
		if not (e is Node3D):
			continue
		if not Combat.in_arc(self, facing, e as Node3D, rng, arc):
			continue
		if e.has_method("receive_hit"):
			e.receive_hit(self)


func _on_damaged(amount: int, hp: int) -> void:
	emit_signal("damaged", amount, hp)
	# A brief camera shake makes a hit legible without a full animation set.
	if camera:
		var tw := create_tween()
		tw.tween_property(camera, "h_offset", 0.10, 0.04)
		tw.tween_property(camera, "h_offset", 0.0, 0.10)


func _on_died() -> void:
	can_move = false
	set_physics_process(false)
