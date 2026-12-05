extends CharacterBody3D

## One enemy in the street. A body, a stat line, and a state machine.
##
## The mesh comes from `res://assets/arsenal/enemies` by archetype and is
## normalised by its *measured* height, because those packs were authored at
## wildly different scales. Animation is driven by clip map rather than a fixed
## clip name: the packs spell the same idea four ways.

const Roster = preload("res://combat/roster.gd")
const BodyFactory = preload("res://combat/body_factory.gd")

signal died(body)
signal called_backup(body, point)

const STATE_IDLE := "idle"
const STATE_ALERT := "alert"
const STATE_CHASE := "chase"
const STATE_ATTACK := "attack"
const STATE_DEAD := "dead"

var stats: Dictionary = {}
var archetype := "runner"
var health := 40.0
var max_health := 40.0
var dead := false
var state := STATE_IDLE
var target: Node3D = null
var height := 1.8

var model: Node3D = null
var anim: AnimationPlayer = null
var clips: Dictionary = {}
var _current_clip := ""

var attack_cooldown := 0.0
var think := 0.0
var _strafe := 0.0
var _home := Vector3.ZERO
var _alerted_at := 0.0
var speed := 1.0
var gravity := 22.0


func setup(stat: Dictionary, model_root: Node3D) -> void:
	stats = stat
	archetype = String(stat["archetype"])
	max_health = float(stat["health"])
	health = max_health
	height = float(stat["height"])
	speed = float(stat["speed"])
	model = model_root
	if model:
		add_child(model)
		anim = BodyFactory.find_animation_player(model)
		if anim:
			clips = Roster.resolve_clip_map(anim.get_animation_list())
			play("idle")
	_home = global_position


func play(state_name: String) -> void:
	var clip := String(clips.get(state_name, ""))
	if clip == "" or clip == _current_clip or anim == null:
		return
	_current_clip = clip
	var a := anim.get_animation(clip)
	if a:
		# Loop the cycles, play the one-shots once.
		a.loop_mode = Animation.LOOP_LINEAR if state_name in ["idle", "move"] else Animation.LOOP_NONE
	anim.play(clip)


func take_damage(amount: float) -> String:
	if dead:
		return "already"
	health -= amount
	if health <= 0.0:
		die()
		return "killed"
	play("hit")
	# Return to whatever it was doing, so a flinch is a beat and not a reset.
	state = STATE_ALERT
	_alerted_at = 0.0
	return "hit"


func die() -> void:
	if dead:
		return
	dead = true
	state = STATE_DEAD
	health = 0.0
	play("death")
	# Collision off immediately so the body does not block the player, but the
	# model stays for the ragdoll-less fall.
	set_collision_layer_value(1, false)
	set_collision_mask_value(1, false)
	died.emit(self)
	# Fade out after the death clip rather than vanishing on the frame it dies.
	var tween := create_tween()
	tween.tween_interval(4.0)
	tween.tween_callback(func() -> void:
		var tw := create_tween()
		tw.tween_method(func(v: float) -> void:
			if model:
				BodyFactory.set_alpha(model, v), 1.0, 0.0, 0.8)
		tw.tween_callback(queue_free))


## Called by the world when a noise happens nearby: a shot, a shout, a body
## falling. Radius is metres, so a knife pull nobody and a shotgun clears a block.
func hear_noise(at: Vector3, radius: float) -> void:
	if dead:
		return
	if global_position.distance_to(at) <= radius:
		if state == STATE_IDLE:
			state = STATE_ALERT
			_alerted_at = 0.0
		target = null


func alert_towards(node: Node3D) -> void:
	if dead:
		return
	target = node
	if state == STATE_IDLE:
		state = STATE_ALERT
		_alerted_at = 0.0


func _physics_process(dt: float) -> void:
	if dead:
		# Let gravity finish the fall, then hold.
		velocity.x = 0.0
		velocity.z = 0.0
		return
	attack_cooldown = maxf(0.0, attack_cooldown - dt)
	think -= dt

	var movement := Vector3.ZERO
	match state:
		STATE_IDLE:
			# A watcher scans; everyone else waits where they were put.
			_alerted_at += dt
			if bool(stats.get("calls", false)) and think <= 0.0:
				think = 4.0 + randf() * 3.0
				_strafe = randf_range(-2.0, 2.0)
			movement = Vector3.ZERO
			play("idle")
		STATE_ALERT:
			# Turn toward the player, then commit. The pause is what makes an
			# enemy readable instead of instantly hostile.
			if not _usable(target):
				state = STATE_IDLE
			else:
				_face(target.global_position, dt * 3.0)
				_alerted_at += dt
				play("idle")
				if _alerted_at > 0.45:
					state = STATE_CHASE
		STATE_CHASE:
			movement = _chase(dt)
		STATE_ATTACK:
			movement = Vector3.ZERO
			_attack(dt)

	velocity.x = movement.x
	velocity.z = movement.z
	velocity.y -= gravity * dt
	move_and_slide()


## Valid AND still in the tree.
##
## `is_instance_valid` answers the wrong question here: a node that has been `queue_free`d is
## still a valid object for the rest of the frame while it is already out of the tree, and
## reading `.global_position` or `.global_transform` on it raises
## "Condition !is_inside_tree() is true". That error aborts the caller's frame, and when the
## caller is a physics step the simulation stops advancing - which is the crash that halted the
## mission exactly when a collector was killed mid-chase.
static func _usable(n: Object) -> bool:
	return n != null and is_instance_valid(n) and (n as Node).is_inside_tree()


func _chase(dt: float) -> Vector3:
	if not _usable(target):
		state = STATE_IDLE
		return Vector3.ZERO
	var to := target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var attack: Dictionary = stats.get("attack", {})
	var reach := float(attack.get("reach", 1.5)) if not attack.is_empty() else 999.0

	_face(target.global_position, dt * 6.0)

	# A flyer ignores ground cover: it holds altitude and closes from above.
	var fly := float(stats.get("fly_height", 0.0))
	if fly > 0.0:
		var want_y := fly
		global_position.y = lerpf(global_position.y, want_y, minf(1.0, dt * 2.0))
		velocity.y = 0.0

	if dist <= reach:
		state = STATE_ATTACK
		return Vector3.ZERO

	var dir := to.normalized()
	# Strafing keeps a group from collapsing into a single line of bodies.
	dir = (dir + dir.cross(Vector3.UP) * _strafe * 0.15).normalized()
	if think <= 0.0:
		think = randf_range(1.2, 2.8)
		_strafe = randf_range(-1.0, 1.0)
	play("move")
	return dir * speed


func _attack(dt: float) -> void:
	if not _usable(target):
		state = STATE_CHASE
		return
	var attack: Dictionary = stats.get("attack", {})
	if attack.is_empty():
		# A watcher does not hit: it calls, once, and that call is the threat.
		if bool(stats.get("calls", false)) and attack_cooldown <= 0.0:
			attack_cooldown = 6.0
			called_backup.emit(self, global_position)
		state = STATE_CHASE
		return
	play("attack")
	if attack_cooldown <= 0.0:
		attack_cooldown = float(attack.get("rate", 1.0))
		var dist := global_position.distance_to(target.global_position)
		if dist <= float(attack.get("reach", 1.5)) + 0.6:
			if target.has_method("take_damage"):
				target.take_damage(float(attack.get("power", 10)), self)
	if attack_cooldown < float(attack.get("rate", 1.0)) * 0.4:
		state = STATE_CHASE


func _face(at: Vector3, t: float) -> void:
	var to := at - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return
	var want := atan2(to.x, to.z)
	rotation.y = lerp_angle(rotation.y, want, minf(1.0, t))
	if model:
		model.rotation.y = 0.0
