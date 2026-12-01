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
	var steps: Array = definition.get("steps", [])
	if step_index >= steps.size():
		_finish()
		return
	var step: Dictionary = steps[step_index]
	step_started.emit(step_index, step)
	if String(step.get("kind", "")) == "call":
		wants_call.emit(String(step.get("speaker", "?")), String(step.get("line", "")),
			float(step.get("seconds", 4.0)))


func _process(dt: float) -> void:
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
		# The street has to be empty and the wave has to have been live. Checking only the
		# count fires on frame one, before anything has spawned, and the step passes without
		# a fight.
		return _hostiles <= 0 and step_elapsed > 6.0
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
		if flat.length() > radius:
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
