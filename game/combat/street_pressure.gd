extends Node3D

## The wave director: what the street sends, where from, and what it does when the
## player answers.
##
## Ported from `game_web/src/arena.js` and `progression.js`, but wired to the
## fiction rather than to an arena: these are collectors, they arrive on foot and
## by van, and they are spawned outside the player's forward view so a body never
## pops into existence on screen.

signal wave_started(index: int, name: String, threat: float)
signal wave_cleared(index: int)
signal body_spawned(body: Node3D)
signal offer_ready(options: Array)

const Roster = preload("res://combat/roster.gd")
const EnemyBody = preload("res://combat/enemy_body.gd")
const BodyFactory = preload("res://combat/body_factory.gd")

var active := false
var wave_index := 1
## Named `wave_scale`, not `scale`: Node3D already has a `scale` and redefining it
## is a compile error, not a warning.
var wave_scale := 1.0
var live: Array = []
var pending_offer: Array = []
var _spawn_queue: Array = []
var _spawn_timer := 0.0
var player: Node3D = null
var _bounds := Rect2(-90, -90, 180, 180)
var _nav_boxes: Array = []
var _max_health_snapshot := 0


func configure(player_node: Node3D, bounds: Rect2, obstacles: Array = []) -> void:
	player = player_node
	_bounds = bounds
	_nav_boxes = obstacles


func begin(wave_number: int = 1) -> void:
	if active:
		return
	active = true
	wave_index = wave_number
	_start_wave()


func stop() -> void:
	active = false
	_spawn_queue.clear()
	for b in live.duplicate():
		if is_instance_valid(b):
			b.queue_free()
	live.clear()


func _start_wave() -> void:
	var wave := Roster.wave_at(wave_index)
	wave_scale = float(wave.get("scale", 1.0))
	_spawn_queue = Roster.wave_enemies(wave)
	_spawn_timer = 0.0
	wave_started.emit(wave_index, String(wave["name"]), Roster.wave_threat(wave))


func _process(dt: float) -> void:
	if not active:
		return
	_live_prune()
	if not _spawn_queue.is_empty():
		_spawn_timer -= dt
		# Bodies arrive one at a time with a beat between them, so a wave reads as
		# people walking in rather than as a wall of enemies appearing.
		if _spawn_timer <= 0.0:
			_spawn_timer = 0.55
			_spawn_next()
	elif live.is_empty():
		_finish_wave()


func _spawn_next() -> void:
	if _spawn_queue.is_empty():
		return
	var entry: Dictionary = _spawn_queue.pop_front()
	var archetype := String(entry["archetype"])
	var stat := Roster.stat_line(archetype, wave_scale)
	var def: Dictionary = entry["def"]
	var point := _spawn_point(archetype)

	var body := EnemyBody.new()
	body.name = "%s_%d" % [archetype.capitalize(), Time.get_ticks_msec() % 100000]
	body.position = point
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = maxf(0.9, float(def.get("height", 1.8)))
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	body.add_child(shape)

	var visual: Node3D = BodyFactory.spawn_enemy(def, def.get("tone", Color.WHITE))
	body.setup(stat, visual)
	body.died.connect(_on_body_died)
	body.called_backup.connect(_on_called_backup)
	add_child(body)
	if player:
		body.alert_towards(player)
	live.append(body)
	_max_health_snapshot += int(stat["health"])
	body_spawned.emit(body)


## Spawn placement: around the player, never inside their forward cone, and
## inside the playable bounds so nobody arrives inside a wall.
func _spawn_point(archetype: String) -> Vector3:
	var centre: Vector3 = player.global_position if player else Vector3.ZERO
	var facing := 0.0
	if player and player is Node3D:
		facing = player.rotation.y
	var offset := 0.618 * TAU
	for attempt in 12:
		var angle := facing + PI + float(attempt) * 0.9 + offset
		var dist := randf_range(11.0, 19.0)
		var p := centre + Vector3(sin(angle) * dist, 0.0, cos(angle) * dist)
		# Keep the arrival out of the player's view: a body that appears on screen
		# reads as a bug, and one that arrives behind you reads as an ambush.
		if absf(wrapf(angle - facing, -PI, PI)) < 0.9 and attempt < 6:
			continue
		if not _bounds.has_point(Vector2(p.x, p.z)):
			p.x = clampf(p.x, _bounds.position.x + 2.0, _bounds.end.x - 2.0)
			p.z = clampf(p.z, _bounds.position.y + 2.0, _bounds.end.y - 2.0)
		if archetype == "flyer":
			p.y = float(Roster.ARCHETYPES["flyer"].get("fly_height", 3.2))
		return p
	return centre + Vector3(0.0, 0.0, 14.0)


func _live_prune() -> void:
	var keep := []
	for b in live:
		if is_instance_valid(b) and not bool(b.dead):
			keep.append(b)
	live = keep


func _on_body_died(_body: Node3D) -> void:
	pass


## A watcher's call: it does not summon a wave, it makes the street aware.
func _on_called_backup(_body: Node3D, point: Vector3) -> void:
	for other in live:
		if is_instance_valid(other):
			other.hear_noise(point, 26.0)


func _finish_wave() -> void:
	active = false
	wave_cleared.emit(wave_index)
	var next := wave_index + 1
	pending_offer = _build_offer(next)
	offer_ready.emit(pending_offer)


## What the player is offered between waves. Not a shop: fixed choices so a run
## has identity — do you take the quiet rung, the loud rung, or patch up?
func _build_offer(next_wave: int) -> Array:
	var options := []
	var reward := Roster.wave_at(next_wave)
	options.append({
		"kind": "wave", "label": "Let the street come",
		"note": "Wave %d: %s" % [next_wave, reward["name"]],
	})
	options.append({"kind": "health", "label": "Field patch", "note": "restore 25"})
	return options


## Field patch: the other half of the between-wave choice. Restores a slice of health
## without being a full heal, so taking it is a real trade against taking another wave.
func patch_up() -> void:
	if player and player.has_method("heal"):
		player.heal(25.0)
	elif player and "health" in player:
		player.health = minf(player.max_health if "max_health" in player else 100.0, player.health + 25.0)


func continue_run() -> void:
	if active:
		return
	wave_index += 1
	active = true
	_start_wave()


## Every body that can be shot at, for the combat resolver.
func bodies() -> Array:
	return live
