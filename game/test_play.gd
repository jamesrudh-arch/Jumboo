extends Node3D
## Playable-scene verification: puts Marcus on a real Ashfall street, walks him, sprints him,
## makes him jump, orbits the camera, and photographs the result. This is the first test in the
## project that exercises the actual controller rather than a camera flying through geometry.

const CityLayout = preload("res://core/city_layout.gd")
const CityBuilder = preload("res://world/city_builder.gd")
const StreetProps = preload("res://world/street_props.gd")
const Lighting = preload("res://world/lighting.gd")
const CitySet = preload("res://world/city_set.gd")
const Atmosphere = preload("res://world/atmosphere.gd")
const Player = preload("res://actors/player.gd")
const PlayerCamera = preload("res://actors/player_camera.gd")
const InputRouter = preload("res://core/input_router.gd")
const TouchControls = preload("res://ui/touch_controls.gd")

var _player: CharacterBody3D
var _router: Node
var _touch: Control
var _cam_rig: Node3D
var _frame := 0
var _phase := 0
var _log: Array[String] = []
var _start_pos := Vector3.ZERO
var _shot_names := ["spawn", "walk_street", "sprint_run", "jump_air", "camera_orbit", "night_street"]


func _ready() -> void:
	var atm := Atmosphere.build(self, "day")
	CityBuilder.set_window_light(0.25)
	set_meta("atm", atm)
	# Put the sun ahead and to the left of the street axis so the walls the player faces are lit.
	# Facing a low sun turns every facade into a silhouette and the street into a black slot.
	var sun: DirectionalLight3D = get_node("Sun")
	sun.rotation_degrees = Vector3(-26.0, 205.0, 0.0)

	for id in ["ashfall"]:
		CityBuilder.build_district(self, id)
		StreetProps.build_district(self, id)
		var lrep := Lighting.build_district(self, id)
		CitySet.build_facades(self, id)
		print("PLAY lighting lamps=%d dynamic=%d" % [lrep.get("lamps", 0), lrep.get("lights", 0)])

	# Input: one router, one touch layer. The router is what the pad writes into as well, so the
	# controller never learns which device produced the intent.
	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	_router = InputRouter.new()
	add_child(_router)
	_touch = TouchControls.new()
	_touch.router = _router
	ui.add_child(_touch)
	_touch.position = Vector2.ZERO
	_touch.size = get_viewport().get_visible_rect().size

	var sv := CityLayout.street_view("ashfall", true)
	var at: Vector3 = sv["pos"]
	_player = Player.new()
	_player.name = "Marcus"
	_player.global_position = at + Vector3(0, 0.1, 0)
	add_child(_player)
	_start_pos = _player.global_position

	_aim_lights(at)
	_cam_rig = PlayerCamera.new()
	_cam_rig.name = "CameraRig"
	add_child(_cam_rig)
	_cam_rig.target = _player
	var dir: Vector3 = (sv["look"] - sv["pos"]).normalized()
	_cam_rig.yaw = atan2(dir.x, dir.z)
	_cam_rig.yaw = 0.0
	print("PLAY spawn at %.1f %.1f %.1f ground=%.2f" % [at.x, at.y, at.z, CityLayout.ground_at(at.x, at.z)])
	print("PLAY sun_deg=%s sun_euler=%s ambient=%.2f" % [str(get_node("Sun").rotation_degrees),
		str(get_node("Sun").rotation), get_node("WorldEnvironment").environment.ambient_light_energy])


## Move the district's dynamic light pool to the player.
##
## The pool is capped at 24 because each dynamic light is a real per-frame cost on a phone. A
## fixed pool leaves most of a 1.2 km district dark, so the pool follows the player: the street
## they are standing in is lit and the rest of the city relies on emissive material.
func _aim_lights(near: Vector3) -> void:
	var lights: Array[Node] = []
	for n in get_children():
		if n.name.begins_with("lighting_"):
			var dyn := n.get_node_or_null("dynamic")
			if dyn != null:
				for c in dyn.get_children():
					lights.append(c)
	if lights.is_empty():
		return
	# Rank by distance and spend the budget on the closest.
	var sorted := lights.duplicate()
	sorted.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(near) < b.global_position.distance_to(near))
	for i in sorted.size():
		var l: OmniLight3D = sorted[i]
		l.visible = i < 14


## Drives the player the way a thumb would: through the router, not by poking the controller.
func _drive(move: Vector2, sprint := false, jump := false) -> void:
	if _router != null:
		_router.set_touch_move(move)
		_router.sprint = sprint
		_router.crouch = false
	_player.set_input(_router.move if _router != null else move,
		_router.sprint if _router != null else sprint, false, jump)
	_player.camera_yaw(_cam_rig.yaw)
	_cam_rig.set_stick(_router.look if _router != null else Vector2.ZERO)


func _physics_process(_d: float) -> void:
	_frame += 1
	# Each phase runs long enough for real acceleration to happen — a two-frame nudge would
	# "pass" while proving nothing about how the character moves.
	match _phase:
		0:
			_drive(Vector2.ZERO)
			if _frame > 10:
				_shot(0)
				print("PLAY state=%s speed=%.2f stamina=%.2f" % [_player.state, _player.speed, _player.stamina])
				_phase = 1; _frame = 0
		1:
			_drive(Vector2(0, 1))
			if _frame == 40:
				_log.append("walk dist=%.2f state=%s" % [_player.global_position.distance_to(_start_pos), _player.state])
				print("PLAY " + _log[-1])
				_shot(1)
			if _frame > 48:
				_phase = 2; _frame = 0
		2:
			_drive(Vector2(0, 1), true)
			if _frame == 40:
				_log.append("sprint speed=%.2f state=%s stamina=%.2f" % [_player.speed, _player.state, _player.stamina])
				print("PLAY " + _log[-1])
				_shot(2)
			if _frame > 48:
				_phase = 3; _frame = 0
		3:
			_drive(Vector2(0, 1), true, _frame == 1)
			if _frame == 12:
				_log.append("jump y=%.2f on_floor=%s velocity_y=%.2f" % [_player.global_position.y, _player.is_on_floor(), _player.velocity.y])
				print("PLAY " + _log[-1])
				_shot(3)
			if _frame > 40:
				_phase = 4; _frame = 0
		4:
			_drive(Vector2.ZERO)
			_cam_rig.yaw += 0.055
			if _frame == 16:
				_shot(4)
			if _frame > 26:
				_phase = 5; _frame = 0
		5:
			Atmosphere.apply(get_meta("atm"), "night")
			CityBuilder.set_window_light(1.0)
			# The lighting rig is rebuilt rather than mutated: swapping the sky material and the
			# exposure mid-frame left the composer showing the previous frame's exposure, so the
			# night shot came out white.
			if _frame == 1:
				var old_sun := get_node("Sun")
				var old_we := get_node("WorldEnvironment")
				old_sun.queue_free()
				old_we.queue_free()
				var fresh := Atmosphere.build(self, "night")
				set_meta("atm", fresh)
				CityBuilder.set_window_light(1.0)
			_drive(Vector2(0, 0.7))
			if _frame == 22:
				_shot(5)
			if _frame > 40:
				print("PLAY end pos=%.1f,%.1f,%.1f" % [_player.global_position.x, _player.global_position.y, _player.global_position.z])
				print("PLAYDONE")
				get_tree().quit()


func _shot(i: int) -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		print("PLAY shot %d EMPTY" % i)
		return
	print("PLAYSHOT %s" % _shot_names[i])
	print("SHOT_B64 " + Marshalls.raw_to_base64(img.save_png_to_buffer()))
