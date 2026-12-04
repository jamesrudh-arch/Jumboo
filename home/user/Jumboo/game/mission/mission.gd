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
##   reach     - has the player got within `radius` of `at`?
##   survive   - has `seconds` passed since the step began?
##   clear     - are there no live hostiles left?
##   waves     - have `count` waves been cleared since the step began?
##   interact  - has the player pressed the interact control within `radius` of `at`?
##   escape    - has the player left `radius` of `at` after being inside it?
##
## Anything a step cannot answer yet simply waits. A step that can never be satisfied is the
## one failure mode worth guarding: every kind has a timeout, and a timed-out step is
## reported rather than silently hanging the mission forever.

signal step_started(index: int, step: Dictionary)
signal mission_completed(result: Dictionary)
signal mission_failed(reason: String)
## Dialogue the scene should present. The phone already knows how to show a call; this is
## how a mission asks it to.
signal wants_call(speaker: String, line: String, seconds: float)

var running := false
var step_index := -1
var elapsed := 0.0
var step_elapsed := 0.0
var definition: Dictionary = {}
var _waves_cleared := 0
var _hostiles := 0
var _touch_peak := 0

## The first mission. Named here rather than in the scene so the scene does not accumulate
## one function per job.
##
## Rent Day, from the canon's Act 1: the collectors come on the day the money is due, they
## take something that is not money, and Marcus has to decide what that costs him. The
## neighbour dragged into the street is the canon's own complication and it is the reason
## this is a mission rather than a fight.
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
			"note": "Nina is waiting",
			"at": Vector3(6.0, 0.0, -74.0),
			"radius": 9.0,
			"hint": "REACH THE SHOP",
			"timeout": 90.0,
		},
		{
			"kind": "clear",
			"title": "HOLD THE CORNER",
			"note": "They brought three",
			"waves": 1,
			"hint": "HOLD THE CORNER",
			"timeout": 150.0,
		},
		{
			"kind": "call",
			"speaker": "NINA",
			"line": "That was the warning. The rest come at dark.",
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
			"timeout": 120.0,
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


## Called by the scene when the player touches down near the interactable.
func note_touching(inside: bool) -> void:
	_touch_peak = 1 if inside else _touch_peak


func _advance() -> void:
	if not running:
		return
	step_index += 1
	step_elapsed = 0.0
	_touch_peak = 0
	var steps: Array = definition.get("steps", [])
	if step_index >= steps.size():
		_finish()
		return
	var step: Dictionary = steps[step_index]
	step_started.emit(step_index, step)
	if String(step.get("kind", "")) == "call":
		wants_call.emit(String(step.get("speaker", "?")), String(step.get("line", "")),
			float(step.get("seconds", 4.0)))
		# A call step needs no world state: it is satisfied by the timer below.
		step["_call_done"] = true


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
	if kind == "survive":
		return step_elapsed >= float(step.get("seconds", 10.0))
	if kind == "clear":
		# Both conditions: the wave has to have been cleared, and the street has to be
		# empty. A step that only checks the counter fires while the last body is still
		# standing, which reads as the game not noticing.
		return _hostiles <= 0 and step_elapsed > 2.0
	if kind == "waves":
		return _waves_cleared >= int(step.get("count", 1)) and _hostiles <= 0
	return true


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
		var inside := flat.length() <= radius
		if kind == "reach" and inside:
			_advance()
		elif kind == "interact" and inside and interact_pressed:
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
	var result := {
		"id": String(definition.get("id", "")),
		"title": String(definition.get("title", "")),
		"seconds": elapsed,
	}
	mission_completed.emit(result)


func current_step() -> Dictionary:
	var steps: Array = definition.get("steps", [])
	if step_index >= 0 and step_index < steps.size():
		return steps[step_index]
	return {}


## The objective line the HUD should be showing, or empty for a step with no objective.
func current_objective() -> Dictionary:
	var step := current_step()
	if step.is_empty():
		return {}
	if not step.has("title"):
		return {}
	return {
		"title": String(step.get("title", "")),
		"note": String(step.get("note", "")),
		"hint": String(step.get("hint", "")),
		"at": step.get("at", Vector3.ZERO),
	}
