extends Node
## Mission state machine, driven entirely by data parsed from V10.
##
## V10 requires three things of the mission runtime that data alone cannot provide:
##   1. Every mission is a sequence of ordered objectives with a real completion state.
##   2. Every mission carries a player decision that must be recorded and must matter later.
##   3. Boss victories (M08, M16, M24, M32, M40, M48) must write persistent, irreversible world state,
##      and the four endings must be gated on explicit persistent flags with automated tests.
##
## This node owns those, plus save/load, so that "persistent consequence" is an implemented system
## rather than a sentence in a document.

signal objective_completed(mission: int, index: int)
signal mission_completed(mission: int)
signal decision_recorded(mission: int, option: String)
signal consequence_applied(key: String)

const DATA_PATH := "res://data/missions.json"
const SAVE_VERSION := 1
## Missions whose victory writes irreversible world state (V10: "persistent institutional consequence").
const BOSS_MISSIONS := [8, 16, 24, 32, 40, 48]
const ENDING_NAMES := ["Clean Hands", "Iron Hand", "Burn It Down", "Debt Paid \u00b7 Hidden"]

var save_paths: Node
var data: Dictionary = {}
var missions: Array = []

## Persistent run state.
var completed: Dictionary = {}      # mission number -> true
var objectives: Dictionary = {}     # mission number -> Array[bool]
var decisions: Dictionary = {}      # mission number -> chosen option key
var flags: Dictionary = {}          # arbitrary persistent flags (boss consequences, interlude results)
var tokens: int = 0                 # debt tokens, earned per V10
var interludes_done: Array = []
var ending: String = ""


func _ready() -> void:
	# Data is loaded lazily by `ensure_loaded()` as well, because a caller may construct this node and
	# query it before the tree has processed _ready (a headless SceneTree test does exactly that).
	save_paths = get_node_or_null("/root/SavePaths")
	ensure_loaded()


var _loaded := false


## Idempotent initialiser. Safe to call before or after _ready.
func ensure_loaded() -> bool:
	if _loaded:
		return missions.size() == 48
	_loaded = true
	return load_data()


func load_data() -> bool:
	if not FileAccess.file_exists(DATA_PATH):
		push_error("MissionRuntime: missing " + DATA_PATH)
		return false
	var raw := FileAccess.get_file_as_string(DATA_PATH)
	var parsed = JSON.parse_string(raw)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		push_error("MissionRuntime: %s is not a JSON object" % DATA_PATH)
		return false
	data = parsed
	missions = data.get("missions", [])
	return missions.size() == 48


func mission(number: int) -> Dictionary:
	if not _loaded:
		ensure_loaded()
	if number < 1 or number > missions.size():
		return {}
	return missions[number - 1]


## Objectives are authored as a semicolon-delimited ordered sequence in V10 ("... ; ... ; ...").
## Deriving them keeps the graph in step with the specification instead of retyping it.
func objectives_for(number: int) -> Array:
	var m := mission(number)
	if m.is_empty():
		return []
	var seq := String(m.get("sequence", ""))
	var out: Array = []
	for part in seq.split(";"):
		var t := part.strip_edges()
		# Drop a trailing period so objectives read as tasks, and skip empties.
		if t.ends_with("."):
			t = t.substr(0, t.length() - 1)
		if t != "":
			out.append(t)
	return out


func begin(number: int) -> bool:
	if mission(number).is_empty():
		return false
	if not objectives.has(number):
		var o: Array = []
		o.resize(objectives_for(number).size())
		o.fill(false)
		objectives[number] = o
	return true


func complete_objective(number: int, index: int) -> bool:
	if not objectives.has(number):
		return false
	var o: Array = objectives[number]
	if index < 0 or index >= o.size() or o[index]:
		return false
	o[index] = true
	emit_signal("objective_completed", number, index)
	return true


func objectives_done(number: int) -> bool:
	if not objectives.has(number):
		return false
	var o: Array = objectives[number]
	if o.is_empty():
		return false
	for v in o:
		if not v:
			return false
	return true


## Records the player's choice for a mission. V10 gives every mission exactly one decision point, so a
## mission cannot complete without one recorded - that is what makes the choice meaningful rather than
## decorative.
func record_decision(number: int, option: String) -> bool:
	# Decisions are terminal campaign facts. Repeating the same input is a no-op; a later caller can never
	# replace the first recorded branch with another option.
	if decisions.has(number) or option.strip_edges().is_empty():
		return false
	decisions[number] = option
	emit_signal("decision_recorded", number, option)
	return true


func finish(number: int) -> Dictionary:
	## Returns a result dict describing what changed, so callers never have to infer it.
	var res := {"mission": number, "ok": false, "boss": false, "consequence": ""}
	if mission(number).is_empty():
		return res
	if not objectives_done(number):
		res["why"] = "objectives_incomplete"
		return res
	if not decisions.has(number):
		res["why"] = "decision_not_recorded"
		return res
	if completed.has(number):
		res["why"] = "already_complete"
		return res
	completed[number] = true
	tokens += 1
	res["ok"] = true
	if number in BOSS_MISSIONS:
		res["boss"] = true
		var key := "boss_%02d" % number
		flags[key] = true
		res["consequence"] = key
		emit_signal("consequence_applied", key)
	emit_signal("mission_completed", number)
	return res


func complete_interlude(id: String) -> void:
	if id in interludes_done:
		return
	interludes_done.append(id)
	flags["interlude_" + id] = true


## Ending gating, implemented as explicit persistent flags (V10 section 04).
## The hidden ending has the strictest preconditions, so it is evaluated first; a run that satisfies it
## must not be downgraded to a public ending by ordering.
func evaluate_ending() -> String:
	var all_interludes := interludes_done.size() == 6
	var all_missions := completed.size() == 48
	var vane := bool(flags.get("boss_48", false))
	ending = ""
	if not (all_missions and vane):
		return ""
	# Debt Paid (hidden): all six interludes, the three envelope/route/message flags preserved, and no
	# district taken over.
	var preserved := int(flags.get("envelope_kept", false)) + int(flags.get("route_map_kept", false)) \
		+ int(flags.get("message_preserved", false))
	if all_interludes and preserved >= 3 and not bool(flags.get("iron_hand_chosen", false)):
		ending = ENDING_NAMES[3]
	elif bool(flags.get("iron_hand_chosen", false)):
		ending = ENDING_NAMES[1]
	elif bool(flags.get("burn_it_down_chosen", false)):
		ending = ENDING_NAMES[2]
	else:
		ending = ENDING_NAMES[0]
	return ending


# ------------------------------------------------------------------ persistence

func save_state() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"completed": completed.duplicate(),
		"objectives": objectives.duplicate(true),
		"decisions": decisions.duplicate(),
		"flags": flags.duplicate(),
		"tokens": tokens,
		"interludes": interludes_done.duplicate(),
		"ending": ending,
	}


func _resolve_save_paths() -> bool:
	if not is_instance_valid(save_paths):
		var scene_tree := Engine.get_main_loop() as SceneTree
		if scene_tree != null:
			save_paths = scene_tree.root.get_node_or_null("SavePaths")
	return is_instance_valid(save_paths)


func save_to(path: String) -> bool:
	if not _resolve_save_paths():
		push_error("MissionRuntime: SavePaths autoload is missing")
		return false
	return save_paths.write_json_atomic(path, save_state())


func load_from(path: String) -> bool:
	if not _resolve_save_paths() or not save_paths.is_safe_path(path):
		push_error("MissionRuntime: SavePaths rejected load path")
		return false
	var parsed = save_paths.load_json(path)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		return false
	if int(parsed.get("version", 0)) != SAVE_VERSION:
		# A save from a different schema is migrated or rejected, never silently misread.
		push_warning("MissionRuntime: save version %s != %d, refusing" % [
			str(parsed.get("version")), SAVE_VERSION])
		return false
	# JSON object keys are strings, so a mission-numbered dictionary comes back as {"24": ...}. Re-key to
	# integers or every later `decisions.has(24)` fails on a save that loaded perfectly well.
	completed = _int_keys(parsed.get("completed", {}))
	objectives = _int_keys(parsed.get("objectives", {}))
	decisions = _int_keys(parsed.get("decisions", {}))
	flags = parsed.get("flags", {})
	tokens = int(parsed.get("tokens", 0))
	interludes_done = parsed.get("interludes", [])
	ending = String(parsed.get("ending", ""))
	return true


## Restores from an in-memory state dictionary (as produced by save_state), rather than from a file.
## Mission checkpoints embed a save_state snapshot, so they need this to restore without a second file.
## Re-keys a JSON round-tripped dictionary to integer keys, and leaves non-numeric keys alone.
func _int_keys(d) -> Dictionary:
	var out := {}
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for k in d:
		var key = k
		if typeof(k) == TYPE_STRING and String(k).is_valid_int():
			key = int(k)
		out[key] = d[k]
	return out


func load_from_state(d) -> bool:
	if typeof(d) != TYPE_DICTIONARY or d.is_empty():
		return false
	if int(d.get("version", 0)) != SAVE_VERSION:
		return false
	completed = _int_keys(d.get("completed", {}))
	objectives = _int_keys(d.get("objectives", {}))
	decisions = _int_keys(d.get("decisions", {}))
	flags = d.get("flags", {})
	tokens = int(d.get("tokens", 0))
	interludes_done = d.get("interludes", [])
	ending = String(d.get("ending", ""))
	return true


## Total objectives across the campaign. Used by the test harness and by progress display.
func total_objectives() -> int:
	var n := 0
	for i in range(1, missions.size() + 1):
		n += objectives_for(i).size()
	return n
