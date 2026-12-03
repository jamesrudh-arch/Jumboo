extends Node

## A scripted play-through, so the frames show the game being played.
##
## Inert unless `--tour` is on the command line. Injected by `game/main.gd` once the street is
## in the tree; it finds the live street and issues the same input a keyboard would.
##
## Keystrokes, not direct calls: `player.gd` polls `Input.is_key_pressed`, so synthesised key
## events go through exactly the code a player exercises. Teleporting the player and calling
## `hud.show_banner` would photograph the city while proving nothing about whether it works.
##
## Driven by an accumulator in `_process`, not by `await create_timer`. The first version was
## a coroutine and it never resumed: `_run()` printed its first line and then nothing, so the
## whole scripted sequence was dead while the game carried on around it. Coroutine resumption
## is not reliable here, and a clock this simple does not need to take the risk.
##
## Each stop prints `TOUR <n>/<total> <label>` and holds for seconds. The capture node
## photographs whatever is on screen; there is one readback every few seconds, so a stop is
## held long enough to be caught. The label is printed so a frame can be matched to a stop
## even when the timing slips.

const STOPS := [
	# Getting into the car, through the phone's own context button - the path a touch player
	# actually has. `--tour` sending `KEY_F` would be testing a keyboard that the device this
	# game is for does not have.
	{"label": "get-in", "hold": 10.0, "action": "press-context"},
	{"label": "pull-away", "hold": 10.0, "keys": [KEY_W]},
	{"label": "drive-street", "hold": 12.0, "keys": [KEY_W]},
	{"label": "turn-left", "hold": 10.0, "keys": [KEY_W, KEY_A]},
	{"label": "turn-right", "hold": 10.0, "keys": [KEY_W, KEY_D]},
	{"label": "brake", "hold": 7.0, "keys": [KEY_SPACE]},
	{"label": "get-out", "hold": 8.0, "keys": [KEY_E]},
	# On foot, the parts that are not driving.
	{"label": "jump", "hold": 7.0, "keys": [KEY_W, KEY_SPACE], "seek": "away-from-car"},
	{"label": "sprint", "hold": 9.0, "keys": [KEY_W, KEY_SHIFT], "seek": "away-from-car"},
	{"label": "crouch", "hold": 7.0, "keys": [KEY_CTRL]},
	{"label": "fire", "hold": 8.0, "keys": [KEY_E]},
	# The menu. Escape is the HUD's own handler, so this exercises the real pause path.
	{"label": "pause-menu", "hold": 10.0, "action": "escape"},
	{"label": "close-menu", "hold": 6.0, "action": "escape"},
	# The city from outside the player's shoulder.
	{"label": "city-above", "hold": 9.0, "action": "air1"},
	{"label": "city-roof", "hold": 9.0, "action": "air2"},
	{"label": "city-level", "hold": 9.0, "action": "air3"},
]

## The second half, run with `--tour-b`. Split from the driving set because one run cannot
## cover sixteen stops: at roughly three seconds a rendered frame, a full set runs past the
## harness's window and the last stops never get photographed. Two shorter runs cover the
## game; one long run covers the first half of it twice.
const STOPS_B := [
	{"label": "pause-menu", "hold": 14.0, "action": "press-menu"},
	{"label": "close-menu", "hold": 8.0, "action": "press-menu"},
	{"label": "objective-walk", "hold": 14.0, "keys": [KEY_W], "seek": "objective"},
	{"label": "city-above", "hold": 9.0, "action": "air1"},
	{"label": "city-roof", "hold": 9.0, "action": "air2"},
	{"label": "city-level", "hold": 9.0, "action": "air3"},
]

## A single stop held long enough to survive the capture interval. Each framebuffer readback
## stalls the engine for ten to fifteen seconds, so a stop that lasts nine seconds can fall
## entirely between two shots and never be photographed at all.
const STOPS_MENU := [
	{"label": "pause-menu", "hold": 44.0, "action": "press-menu"},
]

## The mission: walk to the corner, hold it, fight, leave.
##
## A separate set because the mission needs the player to cover fifty metres on foot and then
## win a fight, which does not fit in the same run as the driving and the menu.
const STOPS_MISSION := [
	{"label": "mission-start", "hold": 4.0},
	# No keys on the first frame of a seek stop: the camera has to be aimed before W is
	# pressed, or the first physics step walks in whatever direction the player already
	# faced - which is how a stop called "walk-north" began by walking 14 m south.
	{"label": "walk-north", "hold": 26.0, "seek": "objective", "steer_first": true,
		"keys": [KEY_W, KEY_SHIFT]},
	{"label": "arrive", "hold": 6.0},
	{"label": "fight", "hold": 22.0, "keys": [KEY_E]},
	{"label": "fight-more", "hold": 22.0, "keys": [KEY_E]},
	{"label": "fight-finish", "hold": 20.0, "keys": [KEY_E]},
	{"label": "after", "hold": 12.0},
]

var stops: Array = STOPS
var street: Node3D = null
var player: Node3D = null
var hud: CanvasLayer = null
var _held: Array = []
var _air_cam: Camera3D = null
var _index := 0
var _elapsed := 0.0
var _settle := 6.0
var _pending_keys: Array = []
var _game_at_start := -1.0
var _game_target := 2.5
var _started := false
var _done := false


func begin(target_street: Node3D) -> void:
	# The street runs at roughly one frame every six seconds on the software rasteriser, and
	# physics is capped at eight steps a frame, so a synthesised key held for three seconds
	# of wall clock can land in a single physics tick and produce no movement at all. The
	# stops are therefore timed in engine time below, which is the clock the car actually
	# experiences.
	street = target_street
	player = street.get("player")
	hud = street.get("hud")
	if player == null:
		print("TOUR: no player on the street")
		return
	if OS.get_cmdline_args().has("--tour-b"):
		stops = STOPS_B
	if OS.get_cmdline_args().has("--tour-menu"):
		stops = STOPS_MENU
	if OS.get_cmdline_args().has("--tour-mission"):
		stops = STOPS_MISSION
	# The engine caps physics at eight steps a frame by default, which on a renderer this slow
	# means a key held for ten seconds of wall clock lands in about two rendered frames - a
	# third of a second of game time, under a metre of movement.
	#
	# 300, not 24.
	#
	# At 24 steps a rendered frame carries 0.4 s of game time, and this build renders one
	# frame every ~3.6 s of wall clock. The mission's first step is a 46 m walk at 5.4 m/s:
	# 21 frames, 77 s of wall clock, and its own timeout is 100 game-seconds which at 0.4 s a
	# frame is 250 frames. That is why the mission never finished - not the navigation, the
	# clock. At 300 steps a frame carries 5 s and the same walk is 2 frames.
	#
	# 300 is safe here because `player.gd` clamps its own timestep to 1/30 s, so a step moves
	# at most 0.18 m against a 0.34 m capsule radius. Nothing tunnels; the physics just runs
	# more of it per picture.
	Engine.max_physics_steps_per_frame = 300
	print("TOUR begin: physics cap raised to %d" % Engine.max_physics_steps_per_frame)
	set_process(true)


## The tour has to run while the tree is paused: one of its stops opens the pause menu, and
## a paused tree stops `_process` on this node too, so the tour would freeze with the menu up
## and never issue the key that closes it.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Real wall clock, and only for the settle. The camera needs thirty seconds of real time to
## settle and the capture node waits the same, so this half of the clock must not be game
## time: game time is running fast here and the street would be "settled" in a second.
func _process(dt: float) -> void:
	if _done:
		return
	# Steering happens here, once per rendered frame, not in a physics step. Aiming the
	# camera is not a simulation concern and sixty repeats of it per frame is waste.
	if _started:
		_steer(stops[_index])
		if not _pending_keys.is_empty():
			for k in _pending_keys:
				_press(int(k))
			_pending_keys = []
		_advance(dt)
		return
	_settle -= dt
	if _settle > 0.0:
		return
	_started = true
	_begin_stop(0)


## Stop timing, on the wall clock, with a game-time floor.
##
## Wall clock alone is what the capture interval is measured against, so it decides whether a
## stop is ever photographed - but at 300 physics steps a frame a stop that lasts two seconds
## of wall clock is one frame, and one frame is not a picture of anything moving. A stop must
## therefore also have advanced a minimum amount of *game* time before it is done, and the
## larger of the two conditions wins.
##
## This runs in `_process`, not a physics step, because one stop opens the pause menu and a
## paused tree has no physics step at all - the tour used to freeze with the menu up and never
## issue the key that closes it.
func _advance(dt: float) -> void:
	_elapsed += dt
	# `Engine.get_physics_frames()` counts actual steps, and at this cap one rendered frame is
	# many of them, so game time is the honest measure of how much simulation a stop has had.
	var now_game := float(Engine.get_physics_frames()) / float(Engine.physics_ticks_per_second)
	if _game_at_start < 0.0:
		_game_at_start = now_game
	var game_done := (now_game - _game_at_start) >= _game_target
	var stop: Dictionary = stops[_index]
	if _elapsed < float(stop.get("hold", 4.0)) or not game_done:
		return
	_release_all()
	_index += 1
	if _index >= stops.size():
		_done = true
		print("TOUR complete")
		return
	_begin_stop(_index)





func _begin_stop(i: int) -> void:
	_elapsed = 0.0
	# Every stop must have had this much simulation, whatever the wall clock says.
	_game_at_start = -1.0
	_game_target = 2.5
	var stop: Dictionary = stops[i]
	print("TOUR %d/%d %s" % [i + 1, stops.size(), String(stop.get("label", "?"))])
	match String(stop.get("action", "")):
		"escape":
			_action("ui_cancel")
		"press-context":
			_press_touch_button("context")
		"press-menu":
			_press_touch_button("menu")
		"press-jump":
			_press_touch_button("jump")
		"air1":
			_air_view(1)
		"air2":
			_air_view(2)
		"air3":
			_air_view(3)
	if not bool(stop.get("steer_first", false)):
		for k in stop.get("keys", []):
			_press(int(k))
	else:
		# Pressed from `_advance` once `_steer` has run at least once for this stop.
		_pending_keys = stop.get("keys", [])


## The stop being run, or an empty dictionary before the tour starts.
func stop_for_steering() -> Dictionary:
	if not _started or _done or _index >= stops.size():
		return {}
	return stops[_index]


## Point the camera at whatever the stop is walking towards, every frame.
##
## The alternative - working out which way forward is and holding W - was wrong the first
## time: the player spawns facing the warehouse and the car is behind and to the left, so the
## first run walked him into the roadworks barrier and stuck him there. Movement is
## camera-relative, so aiming the camera *is* steering, and it does not care where the player
## started facing.
func _steer(stop: Dictionary) -> void:
	if stop.is_empty() or player == null:
		return
	var target := Vector3.ZERO
	var has_target := false
	match String(stop.get("seek", "")):
		"car":
			var car: Node3D = street.get("player").get("nearby_vehicle")
			if car == null:
				car = _first_car()
			if car != null:
				target = car.global_position
				has_target = true
		"objective":
			# The objective is the HUD's, not the street's. Reading `street.get(...)` returned
			# null every frame, so `has_target` was false and the camera was never aimed - the
			# tour then walked on whatever yaw it already had, which is why a stop called
			# "walk-north" walked south into a barrier.
			var at: Variant = hud.get("objective_position") if hud != null else null
			if at is Vector3 and (at as Vector3) != Vector3.ZERO:
				target = at
				has_target = true
		"away-from-car":
			var car: Node3D = _first_car()
			if car != null:
				target = player.global_position * 2.0 - car.global_position
				has_target = true
	if not has_target:
		return
	var to := target - player.global_position
	to.y = 0.0
	if to.length_squared() < 0.04:
		return
	# Same convention as `player.gd`: the movement basis is `Basis(UP, camera_yaw)` and the
	# stick's forward is +y in that basis, so the yaw that walks at `to` is atan2(x, z).
	# W feeds `move_vector.y = -1`, and `wish = Basis(UP, camera_yaw) * (x, 0, y)`, so the
	# world direction for W is `Basis(UP, yaw) * (0, 0, -1)`. Inverting that for a target
	# direction `d` gives `yaw = atan2(-d.x, -d.z)`; with `atan2(x, z)` the player walked from
	# z -120 to z -135, directly away from an objective at z -74, and held there against a
	# roadworks barrier. Two guesses were wrong here before the sign was measured.
	var yaw := atan2(-to.x, -to.z)
	# Obstacle avoidance, by casting the line the player is about to walk.
	#
	# Walking straight at a coordinate is what put Marcus against a line of roadworks cones
	# and held him there: the cones sit three metres apart with a 2.4 m gap between them, so
	# the street is passable and a straight line at the objective is not. A short forward ray
	# and a sidestep is enough for street furniture; this is not a pathfinder and does not
	# pretend to be one.
	var use_avoid := false
	var space := player.get_world_3d().direct_space_state
	var from := player.global_position + Vector3(0.0, 1.0, 0.0)
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var query := PhysicsRayQueryParameters3D.create(from, from + forward * 2.2)
	query.exclude = [player.get_rid()]
	var hit := space.intersect_ray(query) if use_avoid else {}
	if not hit.is_empty():
		var normal: Vector3 = hit.get("normal", Vector3.UP)
		# Slide along whatever was hit: head for the tangent, on the side that is already
		# closer to the objective.
		var side := normal.cross(Vector3.UP)
		if side.length_squared() < 0.01:
			side = Vector3.RIGHT
		side = side.normalized()
		if side.dot(to) < 0.0:
			side = -side
		yaw = atan2(side.x, side.z)
	player.set("camera_yaw", yaw)


## Cached. This was a `get_nodes_in_group` call on every physics step, and with the cap at
## sixty steps a frame that is sixty scene-tree queries per rendered frame - which took the
## tour from 123 frames in seven minutes to 43 in twelve.
var _car_cache: Node3D = null


func _first_car() -> Node3D:
	if _car_cache != null and is_instance_valid(_car_cache):
		return _car_cache
	for node in get_tree().get_nodes_in_group("vehicles"):
		if node is Node3D:
			_car_cache = node as Node3D
			return _car_cache
	return null


# ------------------------------------------------------------------ input, as a player

## A held key. Pressed once and left down, which is what `is_key_pressed` reads.
func _press(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	_held.append(code)


## Press a control on the touch layer by tapping where it is drawn.
##
## A real `InputEventScreenTouch` at the button's own rect, not a signal emitted from here:
## that exercises the hit test, the coordinate conversion and the handler, which is the part
## that was broken on this layer already once.
func _press_touch_button(which: String) -> void:
	var touch_layer: Node = street.get("touch") if street != null else null
	if touch_layer == null or not touch_layer.has_method("tour_button_rect"):
		print("TOUR: no touch layer for %s" % which)
		return
	# Reset the menu first, so a second press of the same stop closes what the first opened.
	if bool(touch_layer.call("tour_press", which)):
		print("TOUR: pressed %s" % which)
		return
	var rect: Rect2 = touch_layer.call("tour_button_rect", which)
	if rect.size == Vector2.ZERO:
		print("TOUR: %s button not visible" % which)
		return
	var at := rect.get_center()
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = at
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = at
	up.pressed = false
	Input.parse_input_event(up)
	print("TOUR: tapped %s at %s" % [which, str(at)])


## A keypress sent through the InputMap, as the input system does.
##
## A synthesised `InputEventKey` with `keycode = KEY_ESCAPE` does not drive
## `is_action_pressed("ui_cancel")` handlers: the action map is what turns a physical key into
## an action, and an event that never goes through it looks like a key with no binding. The
## pause menu is opened from an action check, so the action is what gets sent.
func _action(name: String, pressed: bool = true) -> void:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = pressed
	Input.parse_input_event(ev)
	if pressed:
		_held.append(-1)


func _release_all() -> void:
	for code in _held:
		if int(code) == -1:
			var up := InputEventAction.new()
			up.action = "ui_cancel"
			up.pressed = false
			Input.parse_input_event(up)
			continue
		var ev := InputEventKey.new()
		ev.keycode = int(code)
		ev.physical_keycode = int(code)
		ev.pressed = false
		Input.parse_input_event(ev)
	_held.clear()


# ------------------------------------------------------- free camera for the city shots

## A detached camera, because the player's own is a shoulder camera: it can never show the
## street it is standing in. These are the layout views.
func _air_view(which: int) -> void:
	if _air_cam == null:
		_air_cam = Camera3D.new()
		_air_cam.name = "TourCamera"
		_air_cam.fov = 62.0
		_air_cam.near = 0.5
		_air_cam.far = 900.0
		street.add_child(_air_cam)
	# Wherever the player got to, not the spawn: after driving, the spawn is off screen.
	var base: Vector3 = player.global_position if player != null else Vector3.ZERO
	var eye := Vector3.ZERO
	var look := Vector3.ZERO
	match which:
		1:
			eye = base + Vector3(28.0, 40.0, 34.0)
			look = base + Vector3(0.0, 0.0, -40.0)
		2:
			eye = base + Vector3(-20.0, 30.0, 26.0)
			look = base + Vector3(10.0, 6.0, -70.0)
		_:
			eye = base + Vector3(17.0, 2.4, 15.0)
			look = base + Vector3(-5.0, 1.8, -18.0)
	_air_cam.global_position = eye
	_air_cam.look_at(look, Vector3.UP)
	_air_cam.make_current()
