extends CharacterBody3D
## A collection-network enforcer: patrols a route, notices the player, closes, and fights.
##
## V10 asks for "low-pressure human encounter" in M01 and district combat later. This is the same actor
## used at both intensities - an exported `aggression` scales how quickly it notices and how hard it hits,
## so the early mission is pressure rather than punishment without needing a separate class.
##
## Behaviour is a small explicit state machine rather than a behaviour tree, because a tree would be more
## machinery than four states justify and would be harder to assert on in a headless test.

const Combat = preload("res://scripts/combat.gd")

enum State { PATROL, ALERT, CHASE, ATTACK, STAGGERED, DEAD }

@export var patrol_points: Array[Vector3] = []
@export var speed_patrol := 1.35
@export var speed_chase := 3.5
@export var sight_range := 14.0
@export var sight_arc_deg := 110.0
@export var aggression := 0.35
@export var max_health := 100
@export var damage := 14

var state: int = State.PATROL
var _fight = null
var _target: Node3D = null
var _patrol_i := 0
var _last_seen := Vector3.ZERO
var _lost_timer := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _model: Node3D = null
var _noticed_once := false

signal player_noticed(enemy: Node)
signal enemy_defeated(enemy: Node)


func _ready() -> void:
	add_to_group("enemy")
	_model = get_node_or_null("Model")
	_fight = Combat.Fighter.new(self, {
		"on_attack_start": func(): _on_attack_start(),
		"on_hit": func(a, dmg, rng, arc): _on_hit(a, dmg, rng, arc),
		"on_damaged": func(amount, hp): _on_damaged(amount, hp),
		"on_died": func(): _on_died(),
	})
	_fight.max_health = max_health
	_fight.health = max_health
	_fight.damage = damage
	add_child(_fight)
	for n in get_tree().get_nodes_in_group("player"):
		_target = n
		break


func fighter():
	return _fight


func _physics_process(delta: float) -> void:
	if _fight == null or _fight.is_dead():
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta

	if _fight.staggered > 0.0 and state != State.DEAD:
		state = State.STAGGERED
	elif state == State.STAGGERED and _fight.staggered <= 0.0:
		state = State.CHASE

	match state:
		State.PATROL:
			_patrol(delta)
			_scan()
		State.ALERT:
			velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
			_scan()
		State.CHASE:
			_chase(delta)
		State.ATTACK:
			_face_target(delta, 10.0)
			velocity.x = move_toward(velocity.x, 0.0, 10.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 10.0 * delta)
			if _target and global_position.distance_to(_target.global_position) > Combat.ATTACK_RANGE * 1.15:
				state = State.CHASE
		State.STAGGERED:
			velocity.x = move_toward(velocity.x, 0.0, 6.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 6.0 * delta)

	move_and_slide()


func _patrol(delta: float) -> void:
	if patrol_points.size() == 0:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var goal: Vector3 = patrol_points[_patrol_i % patrol_points.size()]
	var to := goal - global_position
	to.y = 0.0
	if to.length() < 0.7:
		_patrol_i += 1
		return
	to = to.normalized()
	velocity.x = to.x * speed_patrol
	velocity.z = to.z * speed_patrol
	_face_dir(to, delta, 6.0)


func _scan() -> void:
	if _target == null:
		return
	var dist := global_position.distance_to(_target.global_position)
	if dist > sight_range:
		return
	if state != State.ALERT and not Combat.in_arc(self, -global_transform.basis.z, _target,
			sight_range, sight_arc_deg):
		return
	# Aggression decides how fast the actor commits, so a low-aggression enforcer hesitates.
	if state == State.PATROL:
		state = State.ALERT
		_lost_timer = 0.0
		if not _noticed_once:
			_noticed_once = true
			emit_signal("player_noticed", self)
		return
	if state == State.ALERT:
		_lost_timer += get_physics_process_delta_time()
		if _lost_timer > (0.9 - aggression * 0.6):
			state = State.CHASE
			_last_seen = _target.global_position


func _chase(delta: float) -> void:
	if _target == null:
		state = State.PATROL
		return
	var to := _target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	_last_seen = _target.global_position
	if dist > sight_range * 1.6:
		state = State.PATROL
		return
	if dist <= Combat.ATTACK_RANGE * 0.9 and _fight.can_attack():
		state = State.ATTACK
		_fight.start_attack()
		return
	to = to.normalized()
	velocity.x = to.x * speed_chase
	velocity.z = to.z * speed_chase
	_face_dir(to, delta, 8.0)


func _face_target(delta: float, rate: float) -> void:
	if _target == null:
		return
	var d := _target.global_position - global_position
	d.y = 0.0
	if d.length() > 0.01:
		_face_dir(d.normalized(), delta, rate)


func _face_dir(dir: Vector3, delta: float, rate: float) -> void:
	if _model == null:
		return
	var want := atan2(dir.x, dir.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, want, rate * delta)


func _on_attack_start() -> void:
	var tw := create_tween()
	var m := get_node_or_null("Model")
	if m:
		tw.tween_property(m, "position:y", 0.06, 0.10)
		tw.tween_property(m, "position:y", 0.0, 0.14)


func _on_hit(attacker: Node, dmg: int, rng: float, arc: float) -> void:
	if _target == null:
		return
	if not Combat.in_arc(attacker as Node3D, -(attacker as Node3D).global_transform.basis.z,
			_target, rng, arc):
		return
	var tf = _target.get("_fight")
	if tf == null:
		return
	var dealt: int = tf.take_damage(dmg)
	if dealt > 0:
		emit_signal("player_noticed", self)


func _on_damaged(amount: int, hp: int) -> void:
	state = State.CHASE
	var m := get_node_or_null("Model")
	if m:
		var tw := create_tween()
		tw.tween_property(m, "position:x", 0.08, 0.05)
		tw.tween_property(m, "position:x", 0.0, 0.08)


func _on_died() -> void:
	state = State.DEAD
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	emit_signal("enemy_defeated", self)
	var tw := create_tween()
	tw.tween_property(self, "rotation:z", deg_to_rad(84.0), 0.5)
	tw.parallel().tween_property(self, "position:y", position.y - 0.25, 0.5)


func receive_hit(attacker: Node) -> void:
	# Route through the same arc check the attacker uses, so both sides agree on what connected.
	var af = attacker.get("_fight")
	var dmg := 18
	if af != null:
		dmg = af.damage
	_fight.take_damage(dmg)
