extends Node

## Missions: a job with steps, a reason, and an end.
##
## The build has had a street, a fight and an objective marker, but no *job*. The marker said
## "reach the shop" and then a wave of collectors arrived with no explanation of who they
## were, why they were there, or what finishing meant. That is a sandbox, and the difference
## between a sandbox and a game is not content: it is that a job has steps, a cost, and an
## ending you are told about.
##
## A mission here is data - a list of steps - driven by one runner. The runner owns exactly
## three things: which step is current, whether the step's condition has been met, and what
## happens when the last one is. Everything else (spawning, dialogue, scores) is emitted as a
## signal for the scene to act on, so a second mission costs a dictionary and no code.
##
## Steps are checked against the world once a frame. A step kind is a string, and each one
## answers one question:
##
##   call     - a line arrives from someone; satisfied by its own duration
##   reach    - has the player got within `radius` of `at`?
##   clear    - are there no live hostiles left?
##   waves    - have `count` waves been cleared since the step began?
##   interact - has the player pressed interact within `radius` of `at`?
##   escape   - has the player left `radius` of `at` after being inside it?
##
## Every step carries a timeout and a timed-out step is reported rather than hanging the
## mission forever. That is the only failure mode here worth engineering against.

signal step_started(index: int, step: Dictionary)
signal mission_completed(result: Dictionary)
signal wants_call(speaker: String, line: String, seconds: float)

var running := false
var step_index := -1
var elapsed := 0.0
var step_elapsed := 0.0
var definition: Dictionary = {}
var _waves_cleared := 0
var _hostiles := 0
## True once a hostile has been alive during the current `clear` step.
var _saw_hostiles := false
var _prev_world := Vector3.ZERO
var _has_prev := false


## Rent Day, from the canon's Act 1.
##
## The collectors come on the day the money is due, and they take something that is not
## money. This is the mission because it is the cheapest proof of the whole loop and it uses
## nothing that does not already exist: a call, a walk, a fight, a second call, and leaving.
const RENT_DAY := {
	"id": "rent_day",
	"title": "RENT DAY",
	"note": "Collectors on the block",
	"steps": [
		{
			"kind": "call",
			"speaker": "NINA",
			"line": "They're on your street, Marcus. Both ends.",
			"seconds": 4.0,
			"hint": "LISTEN",
		},
		{
			"kind": "reach",
			"title": "GET TO THE CORNER",
			"note": "Nina is waiting by the shop",
			"at": Vector3(6.0, 0.0, -74.0),
			"radius": 9.0,
			"hint": "REACH THE SHOP",
			"timeout": 100.0,
		},
		{
			"kind": "clear",
			"title": "HOLD THE CORNER",
			"note": "Three of them, and they are not asking",
			"hint": "HOLD THE CORNER",
			"timeout": 180.0,
		},
		{
			"kind": "call",
			"speaker": "NINA",
			"line": "That was the warning. The rest come back at dark.",
			"seconds": 4.5,
			"hint": "LISTEN",
		},
		{
			"kind": "escape",
			"title": "GET OFF THE STREET",
			"note": "Before the rest arrive",
			"at": Vector3(6.0, 0.0, -120.0),
			"radius": 26.0,
			"hint": "GET OFF THE STREET",
			"timeout": 140.0,
		},
	],
}


func play(def: Dictionary) -> void:
	if running:
		return
	definition = def
	step_index = -1
	elapsed = 0.0
	_waves_cleared = 0
	running = true
	_advance()


## Called by the scene when a wave is cleared, so `waves` steps can count.
func note_wave_cleared() -> void:
	_waves_cleared += 1


## Called by the scene when the hostile count changes. The mission does not walk the tree
## itself: the scene already knows, and a second opinion is a second thing to get wrong.
func note_hostiles(count: int) -> void:
	_hostiles = count


func _advance() -> void:
	if not running:
		return
	step_index += 1
	step_elapsed = 0.0
	_saw_hostiles = false
	var steps: Array = definition.get("steps", [])
	if step_index >= steps.size():
		_finish()
		return
	var step: Dictionary = steps[step_index]
	step_started.emit(step_index, step)
	if String(step.get("kind", "")) == "call":
		wants_call.emit(String(step.get("speaker", "?")), String(step.get("line", "")),
			float(step.get("seconds", 4.0)))


## The mission advances on the **physics** step, not on `_process`.
##
## It was on `_process`, and on this renderer `_process` does not reliably run: with a frame
## every 2-5 s the mission sat on step 0 - the opening call - for the whole run, while
## `_physics_process` on the same node counted hundreds of steps. The mission never advanced
## because the code that advances it was never called.
##
## Physics is also the correct clock for step timeouts: they are in seconds of *simulation*,
## and the physics step count is the only honest measure of that when a frame can carry five
## seconds of it.
func _physics_process(dt: float) -> void:
	if not running:
		return
	elapsed += dt
	step_elapsed += dt
	var steps: Array = definition.get("steps", [])
	if step_index < 0 or step_index >= steps.size():
		return
	var step: Dictionary = steps[step_index]
	if _step_satisfied(step):
		_advance()
		return
	var limit := float(step.get("timeout", 0.0))
	if limit > 0.0 and step_elapsed > limit:
		# Never hang. A step that has not resolved in its own time limit is treated as done,
		# and the reason is printed so it can be found rather than guessed at.
		push_warning("Mission step %d (%s) timed out after %.0fs" % [
			step_index, String(step.get("kind", "?")), limit])
		_advance()


func _step_satisfied(step: Dictionary) -> bool:
	var kind := String(step.get("kind", ""))
	if kind == "call":
		return step_elapsed >= float(step.get("seconds", 4.0))
	if kind == "clear":
		# The street has to be empty, and it has to have *been* occupied. Requiring only
		# `_hostiles <= 0` and a few seconds passed the step before anything had spawned: the
		# log showed `kind=clear host=0` on one tick and the next step on the next, so the
		# fight that the mission is named for never happened and the run went straight to the
		# escape. `_saw_hostiles` latches the first frame a hostile is actually alive, so the
		# step cannot resolve until there was a fight to win.
		if _hostiles > 0:
			_saw_hostiles = true
		return _saw_hostiles and _hostiles <= 0 and step_elapsed > 6.0
	if kind == "waves":
		return _waves_cleared >= int(step.get("count", 1)) and _hostiles <= 0
	# Every remaining kind is resolved by `check_world`, which needs the player. Returning
	# true here would pass them on the first frame - which is exactly what happened: the
	# "get to the corner" step completed before the player had moved, and the mission jumped
	# from the opening call straight into the fight.
	return false


## Steps that need the player's position are checked here rather than in `_step_satisfied`,
## because they need the player node and the mission deliberately does not hold one.
func check_world(player_position: Vector3, interact_pressed: bool) -> void:
	if not running:
		return
	var steps: Array = definition.get("steps", [])
	if step_index < 0 or step_index >= steps.size():
		return
	var step: Dictionary = steps[step_index]
	var kind := String(step.get("kind", ""))
	if kind == "reach" or kind == "interact":
		var at: Vector3 = step.get("at", Vector3.ZERO)
		var radius := float(step.get("radius", 6.0))
		var flat := Vector2(player_position.x - at.x, player_position.z - at.z)
		# Arriving means the path went through the marker, not that a sample landed near it.
		#
		# This is checked in the world rather than in `_physics_process` because the position
		# only arrives here once a frame. At the capture time scale one frame can advance the
		# player 100 m, so a 9 m radius is stepped clean over: the run showed the player going
		# from z -120 to z -14 past a marker at z -74 without ever being inside the circle,
		# and the step timed out while he stood two streets beyond it.
		var reached := flat.length() <= radius
		if not reached:
			var prev := Vector2(_prev_world.x - at.x, _prev_world.z - at.z)
			if _has_prev and prev.length() > 0.5:
				var seg := flat - prev
				var t := clampf((-prev).dot(seg) / maxf(seg.length_squared(), 0.0001), 0.0, 1.0)
				reached = (prev + seg * t).length() <= radius
		_prev_world = player_position
		_has_prev = true
		if not reached:
			return
		if kind == "reach" or interact_pressed:
			_advance()
	elif kind == "escape":
		var at2: Vector3 = step.get("at", Vector3.ZERO)
		var radius2 := float(step.get("radius", 20.0))
		var flat2 := Vector2(player_position.x - at2.x, player_position.z - at2.z)
		# Track whether the player has been inside yet: leaving a place you were never at is
		# not an escape, it is spawning outside the zone.
		if flat2.length() <= radius2 * 1.4:
			step["_was_inside"] = true
		elif bool(step.get("_was_inside", false)):
			_advance()


func _finish() -> void:
	running = false
	mission_completed.emit({
		"id": String(definition.get("id", "")),
		"title": String(definition.get("title", "")),
		"seconds": elapsed,
	})


func current_step() -> Dictionary:
	var steps: Array = definition.get("steps", [])
	if step_index >= 0 and step_index < steps.size():
		return steps[step_index]
	return {}


## The objective line the HUD should be showing, or empty for a step with no objective.
func current_objective() -> Dictionary:
	var step := current_step()
	if step.is_empty() or not step.has("title"):
		return {}
	return {
		"title": String(step.get("title", "")),
		"note": String(step.get("note", "")),
		"hint": String(step.get("hint", "")),
		"at": step.get("at", Vector3.ZERO),
	}
