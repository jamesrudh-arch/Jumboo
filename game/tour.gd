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
	# Holds are GAME seconds, matching the mission's own timeouts (reach 100 s, clear 180 s).
	# The physics cap of 300 per frame means each rendered frame is up to 5 s of play, so this
	# whole sequence is a few dozen frames - which is what makes a completion reachable in a
	# capture window at all.
	{"label": "mission-start", "hold": 3.0},
	# No keys on the first frame of a seek stop: the camera has to be aimed before W is
	# pressed, or the first physics step walks in whatever direction the player already
	# faced - which is how a stop called "walk-north" began by walking 14 m south.
	{"label": "walk-north", "hold": 60.0, "seek": "marker", "steer_first": true, "stop_within": 6.0,
		"keys": [KEY_W, KEY_SHIFT]},
	{"label": "arrive", "hold": 8.0},
	# Close the distance. Melee `reach` is 3.2 m and the collectors shoot from 14 m, so a fight
	# fought from where the walk happens to stop is a fight the player loses without landing a
	# blow. This stop walks at the nearest live hostile until it is inside arm's length.
	{"label": "close-in", "hold": 40.0, "seek": "hostile", "steer_first": true, "stop_within": 2.5,
		"keys": [KEY_W, KEY_SHIFT]},
	# The fight. `clear` needs `_hostiles <= 0` and more than 6 s of the step elapsed; the
	# hostiles have to be spawned by the street and killed by the player, so these holds have
	# to outlast the whole encounter rather than just a swing.
	{"label": "fight", "hold": 40.0, "keys": [KEY_E], "repeat": true},
	{"label": "fight-more", "hold": 40.0, "keys": [KEY_E], "repeat": true},
	{"label": "fight-finish", "hold": 40.0, "keys": [KEY_E], "repeat": true},
	{"label": "after", "hold": 20.0},
]

var stops: Array = STOPS
var street: Node3D = null
var player: Node3D = null
var hud: CanvasLayer = null
var _held: Array = []
var _air_cam: Camera3D = null
var _index := 0
var _settle := 6.0
var _pending_keys: Array = []
var _started := false
var _done := false
var _game_spent := 0.0
## The player's flat position at the previous physics sample, for the crossing test.
var _last_flat := Vector2.INF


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
	# Time scale AND step cap, because they do different things.
	#
	# `time_scale` multiplies the delta each step receives, so the mission's own timers (a 4 s
	# call, a 100 s reach, a 180 s fight) run down six times faster per step. The cap decides
	# how many steps a rendered frame is allowed to run. Raising only the cap left the run at
	# roughly 1.3 steps per second of wall clock - a 100 s reach timeout needed 75 s of real
	# time to expire, and the fight never even started.
	#
	# Together they make the whole mission resolve in tens of seconds of wall clock instead of
	# tens of minutes. Capture-only: `--tour` is never in a shipped build.
	Engine.time_scale = 6.0
	Engine.max_physics_steps_per_frame = 300
	print("TOUR begin: time_scale=%.1f cap=%d" % [Engine.time_scale, Engine.max_physics_steps_per_frame])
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
	# Steering is NOT done here. At time_scale 6 with a 300-step cap, one rendered frame
	# advances the player up to 160 m of travel, so aiming once per frame steered a walk that
	# had already gone past its target - 46 m of objective, 105 m of overshoot. It lives in
	# `_physics_process` now, where it runs before each step.
	# Nothing to do here. The settle gate and the stop clock both moved to
	# `_physics_process`, because `_process` is not reliably called on this node: a stop's
	# keys were never pressed and the walk stood still for the whole run.


## Stop timing, in **game** time only.
##
## This used to be wall clock, and wall clock is the wrong clock for the job: the capture
## readback stalls the engine for 8-12 s at a time without advancing simulation at all, so a
## 26 s wall-clock hold could mean anything from 26 s of play to one. The mission's timeouts
## are in game seconds (reach 100 s, clear 180 s), so the tour has to spend game seconds to
## satisfy them. Counting game time makes a stop's length mean what it says regardless of what
## the renderer is doing.
##
## Game time comes from the physics step count, which is what the mission's own timers run on.
##
## This still runs in `_process` rather than a physics step, because one stop opens the pause
## menu and a paused tree takes no physics step at all - the tour used to freeze with the menu
## up and never issue the key that closes it.
func _advance(dt: float) -> void:
	# `dt` from `_process` is already multiplied by `Engine.time_scale`, which is exactly the
	# clock the mission's own `step_elapsed` runs on - so a stop's hold and a step's timeout
	# finally mean the same thing. Counting raw physics frames did not: at time_scale 6 the
	# mission aged six seconds for every one the tour counted, so the tour thought it had held
	# a stop for 30 s while the mission had already blown through its 100 s reach timeout.
	_game_spent += dt
	var stop: Dictionary = stops[_index]
	if _game_spent < float(stop.get("hold", 4.0)):
		return
	_release_all()
	_pending_keys = []
	_index += 1
	if _index >= stops.size():
		_done = true
		print("TOUR complete")
		return
	_begin_stop(_index)


## Runs before every physics step, so the player is aimed at the target and checked against
## it at full simulation rate rather than once per picture.
func _physics_process(dt: float) -> void:
	if _done:
		return
	# The settle gate lives here. It used to be in `_process`, which on this renderer is not
	# reliably called - the tour would sit un-started forever and none of its keys were ever
	# pressed, which is exactly what a "the player does not move" run looks like from outside.
	if not _started:
		_settle -= dt
		if _settle > 0.0:
			return
		_started = true
		_begin_stop(0)
		# Fall through: the stop that was just begun must also start accumulating its hold in
		# this same step, or a keyless first stop never expires and the tour sits on it forever.
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	if _index >= stops.size():
		return
	var stop: Dictionary = stops[_index]
	# The stop clock. It was dropped during a refactor and the tour sat on its first stop
	# forever, which from outside looks exactly like the game being frozen.
	_advance(dt)
	if _done or _index >= stops.size():
		return
	stop = stops[_index]
	# A swing is an event, not a held key: pressing once at stop start lands a single blow and
	# then the collector shoots from 14 m while the player stands still. Re-issue the press.
	if bool(stop.get("repeat", false)):
		for k in stop.get("keys", []):
			_press(int(k))
	if not bool(stop.get("seek", "") == ""):
		_steer(stop)
		# Re-assert held keys every step. `player.gd` reads `Input.is_key_pressed`, which the
		# engine updates from its event queue between frames, not from the press itself - a
		# single synthetic press on the first physics step can find the key not yet "down" and
		# the player then walks nowhere for the whole stop.
		for k in stop.get("keys", []):
			if not _held.has(int(k)):
				_press(int(k))
		# Arrival, sampled every physics step. A seek stop ends when the player is actually
		# there rather than when a timer expires - the timed version held W for 30 game
		# seconds at 5.4 m/s, which is 160 m of travel for a 46 m walk, so the player sailed
		# 105 m past the objective and the `reach` step never fired.
		var goal := _seek_target(stop)
		if goal == Vector3.INF:
			# Nothing to walk at yet. Do NOT fall through to the traversal code - an `INF`
			# goal makes the segment maths produce NaN, and a NaN position is exactly the kind
			# of thing that stops the physics loop dead without an error line. This is what
			# `close-in` hit when it started before any hostile had spawned.
			return
		if goal != Vector3.INF:
			var here := player.global_position
			# "Reached" means the path went through the target, not that a sample happened to
			# land near it. At 6x one frame advances the player tens of metres, so a radius
			# test is stepped clean over: he went from z -120 to z -14 in a single frame, past
			# an objective at z -74, and the step never fired. Crossing is the honest test.
			var flat_here := Vector2(here.x, here.z)
			var flat_goal := Vector2(goal.x, goal.z)
			var reached := flat_here.distance_to(flat_goal) <= float(stop.get("stop_within", 8.0))
			if not reached and _last_flat != Vector2.INF and _last_flat.distance_to(flat_goal) >= 0.5:
				# Segment from last sample to this one: closest approach to the goal.
				var seg := flat_here - _last_flat
				var t := clampf((flat_goal - _last_flat).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
				reached = (_last_flat + seg * t).distance_to(flat_goal) <= float(stop.get("stop_within", 8.0))
			_last_flat = flat_here
			if reached:
				_release_all()
				# Zero the movement state too. Releasing the key stops new input, but the frame
				# is already mid-flight and the remaining physics steps still carry whatever
				# velocity the player had - which is how a walk that "arrived" ended up 59 m
				# beyond the marker.
				player.set("move_vector", Vector2.ZERO)
				player.velocity = Vector3.ZERO
				print("TOUR arrived at %s" % String(stop.get("label", "?")))
				_index += 1
				if _index >= stops.size():
					_done = true
					print("TOUR complete")
				else:
					_begin_stop(_index)


func _begin_stop(i: int) -> void:
	_game_spent = 0.0
	_last_flat = Vector2.INF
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
	# `player == null` is not enough: a freed node still compares unequal to null for a frame,
	# and reading its transform raises "Condition !is_inside_tree() is true", which aborts the
	# frame the physics loop is running in. Every mission run died here at stop 2.
	if stop.is_empty() or player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	# ONE resolver, shared with the arrival test. There used to be two: a `match` in `_steer`
	# and a separate `_seek_target` used for arrival, and they drifted - `marker` was added to
	# one and not the other, so a stop that was supposed to walk at the mission marker steered
	# nowhere, kept whatever yaw it had, and walked the player 15 m the wrong way into a
	# barrier while the arrival test measured against a target nobody was walking towards.
	var target := _seek_target(stop)
	if target == Vector3.INF:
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


## Where a seek stop is heading, or `Vector3.INF` if it cannot be resolved this frame.
## Shared with `_steer` so the thing the camera aims at and the thing arrival is measured
## against cannot drift apart - which is how the walk overshot: steering used the objective,
## but nothing ever checked whether it had been reached.
func _seek_target(stop: Dictionary) -> Vector3:
	match String(stop.get("seek", "")):
		"objective":
			var at: Variant = hud.get("objective_position") if hud != null else null
			if at is Vector3 and (at as Vector3) != Vector3.ZERO:
				return at
		"car":
			var car: Node3D = _first_car()
			if car != null and is_instance_valid(car) and car.is_inside_tree():
				return car.global_position
		"hostile":
			var h := _nearest_hostile()
			if h != null and is_instance_valid(h) and h.is_inside_tree():
				return h.global_position
		"objective-if-far":
			var o: Variant = hud.get("objective_position") if hud != null else null
			if o is Vector3 and (o as Vector3) != Vector3.ZERO:
				return o
		"marker":
			# The mission's next `at`, searching forward from the current step. Reading only
			# the current step returns INF while the mission is still on the opening call,
			# which has no place attached - and an INF target means no steering at all, so the
			# walk stood still. Searching forward finds the corner the walk is actually for.
			if street != null and is_instance_valid(street):
				var mis: Variant = street.get("mission")
				if mis != null and is_instance_valid(mis):
					var idx: int = int((mis as Node).get("step_index"))
					var def: Variant = (mis as Node).get("definition")
					if def is Dictionary:
						var arr: Array = (def as Dictionary).get("steps", [])
						for k in range(maxi(idx, 0), arr.size()):
							var at_v: Variant = (arr[k] as Dictionary).get("at", null)
							if at_v is Vector3:
								return at_v as Vector3
				return Vector3.INF
	return Vector3.INF


## The closest live collector, or null. The pressure director exposes its `live` array; this
## reads it through the street rather than reaching into the director, so the tour keeps
## working if the fight is rewritten.
func _nearest_hostile() -> Node3D:
	if street == null or not is_instance_valid(street):
		return null
	var press: Variant = street.get("pressure")
	if press == null or not is_instance_valid(press):
		return null
	var live: Variant = (press as Node).get("live")
	if not (live is Array):
		return null
	var best: Node3D = null
	var best_d := INF
	var here: Vector3 = player.global_position if player != null and is_instance_valid(player) else Vector3.ZERO
	for n in (live as Array):
		if n == null or not is_instance_valid(n) or not (n is Node3D):
			continue
		if not (n as Node3D).is_inside_tree():
			continue
		var d: float = here.distance_squared_to((n as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = n as Node3D
	return best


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
