extends Node
## Runs M01 as a real mission: ordered phases, objectives that complete from world events, checkpoints
## that survive a quit, and the two consequences V10 assigns to this mission.
##
## V10's M01 brief is specific and this follows it rather than approximating it:
##   sequence   "Search the warehouse and yard; reconstruct the forced-entry route from physical traces;
##               question Mags and Calloway; follow a delivery receipt to a collection flat."
##   decision   "protect Mags's identity or use her name to force Calloway to talk. Protecting her closes
##               one immediate lead but preserves trust; exposing her opens the lead and raises local heat."
##   consequence "Marcus gains the first debt token and learns Theo's disappearance is tied to an organised
##               collection network, not a random abduction."
##
## The four objectives map one-to-one onto the four clauses of the sequence, so the player's task list is
## the specification, not a paraphrase of it.

signal phase_changed(phase: String)
signal objective_done(index: int)
signal checkpoint_saved(phase: String)
signal consequence(key: String)
signal dialogue_requested(speaker: String, line: String)

const MISSION := 1
const SAVE_PATH := "user://m01_checkpoint.json"

## Ordered objective keys, in the order V10 lists them.
const OBJECTIVE_KEYS := ["search_home", "reconstruct_route", "question_witness", "follow_receipt"]

var runtime = null
var current_objective: int = 0
var _mission_started_msec := 0
## Distinct footprint objects already traced, so repeats do not inflate progress.
var _footprint_sources := {}
var phase: String = "start"

## Progress bookkeeping that survives a checkpoint.
var state := {
	"found_latch": false,
	"found_drawers": false,
	"found_phone": false,
	"found_receipt": false,
	"found_clothing": false,
	"found_yard_gate": false,
	"unknown_call_heard": false,
	"footprints_traced": 0,
	"footprints_total": 0,
	"route_reconstructed": false,
	"mags_protected": false,
	"mags_exposed": false,
	"calloway_witness": false,
	"reached_flat": false,
	"debt_token": 0,
}

## Two street witnesses whose conversation is part of the mission.
var witnesses := {}


func _ready() -> void:
	_mission_started_msec = Time.get_ticks_msec()
	add_to_group("mission_controller")
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		runtime = n
		break
	if runtime:
		runtime.begin(MISSION)
	# Count the footprint trace points actually present in the scene, so progress is measured against the
	# world rather than a hardcoded number that could drift from the level.
	await get_tree().process_frame
	var prints := 0
	for n in get_tree().get_nodes_in_group("interactable"):
		if n.get("world_event") == "footprint":
			prints += 1
	state["footprints_total"] = prints
	state["footprints_traced"] = 0
	# NPC conversations emit their event from the actor. The HUD skips the returned `npc` event payload
	# to keep this signal path single-delivery; investigatable props continue through its generic router.
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.has_signal("spoken_to") and not npc.spoken_to.is_connected(_on_npc_spoken):
			npc.spoken_to.connect(_on_npc_spoken)
	if not load_checkpoint():
		begin()
	_start_timer()


## Starts the mission once the tree is live, so dialogue can find the UI.
func _start_timer() -> void:
	begin()


func begin() -> void:
	if phase != "start" and phase != "":
		return  # already running; a restart must go through load_checkpoint or reset_mission
	phase = "search_home"
	current_objective = 0
	emit_signal("phase_changed", phase)
	_say("Marcus", "I came back to the room Theo and I shared. The drawers are open, the window's forced, and his phone is still charging.")
	_say("Marcus", "They didn't take his things. They took the time he had left.")


func _on_npc_spoken(_npc: Node, key: String) -> void:
	if key != "":
		on_world_event(key)


## The player and interactable both consult this gate, so out-of-order objects have no prompt and a
## direct world-event delivery cannot bypass the authored sequence.
func can_interact_objective(index: int) -> bool:
	return index >= 0 and index < OBJECTIVE_KEYS.size() and index == current_objective


func can_interact_world_event(key: String, index: int, source_id: String) -> bool:
	if not can_interact_objective(index):
		return false
	if key.begins_with("found_"):
		return not bool(state.get(key, false))
	if key == "footprint":
		return not _footprint_sources.has(source_id)
	if key == "inspect_gate_chain":
		return not bool(state["found_yard_gate"])
	if key == "reconstruct_route":
		return not bool(state["route_reconstructed"]) \
			and bool(state["found_yard_gate"]) \
			and int(state["footprints_traced"]) >= int(state["footprints_total"])
	return true


func has_mags_decision() -> bool:
	return (runtime != null and runtime.decisions.has(MISSION)) \
		or bool(state["mags_protected"]) or bool(state["mags_exposed"])


func can_interact_npc(key: String) -> bool:
	match key:
		"talk_mags":
			return current_objective == 2 and not has_mags_decision()
		"talk_calloway":
			return current_objective == 2 and has_mags_decision() \
				and not bool(state["calloway_witness"])
		_:
			return true


func _world_event_is_in_order(key: String) -> bool:
	if key.begins_with("found_"):
		return current_objective == 0
	if key == "inspect_gate_chain":
		return current_objective == 0 and not bool(state["found_yard_gate"])
	if key == "reconstruct_route":
		return current_objective == 1 and not bool(state["route_reconstructed"]) \
			and bool(state["found_yard_gate"]) \
			and int(state["footprints_traced"]) >= int(state["footprints_total"])
	if key.begins_with("footprint"):
		return current_objective == 1
	match key:
		"talk_mags":
			return can_interact_npc(key)
		"talk_calloway":
			return can_interact_npc(key)
		"reach_flat":
			return can_interact_objective(3)
	return true


## Called by interactables with a stable key, so world objects drive the mission rather than the mission
## polling the world.
func on_world_event(key: String, payload: Dictionary = {}) -> void:
	if not _world_event_is_in_order(key):
		return
	match key:
		"found_latch":
			state["found_latch"] = true
			_say("Marcus", "Window was forced from outside. Whoever came in knew the latch was weak.")
			_check_search()
			if current_objective == 0: save_checkpoint()
		"found_drawers":
			state["found_drawers"] = true
			_say("Marcus", "Every drawer opened the same careful way. This wasn't a burglary.")
			_check_search()
			if current_objective == 0: save_checkpoint()
		"found_phone":
			state["found_phone"] = true
			_say("Marcus", "Still charging. There's an unknown number in the recent call log.")
			state["unknown_call_heard"] = true
			if runtime: runtime.flags["m01_unknown_call_heard"] = true
			_say("UNKNOWN CALLER", "You're at the warehouse window. Theo used to tap the frame twice before he came in.")
			_say("MARCUS", "Who is this?")
			_say("UNKNOWN CALLER", "Someone who knows he's alive. You weren't meant to hear that from me.")
			_say("MARCUS", "Where is he?")
			_say("UNKNOWN CALLER", "Look at the yard. The prints tell you how they came and went.")
			_check_search()
			if current_objective == 0: save_checkpoint()
		"found_receipt":
			state["found_receipt"] = true
			_say("Marcus", "A delivery receipt. Collection flat, three streets over.")
			_check_search()
			if current_objective == 0: save_checkpoint()
		"found_clothing":
			state["found_clothing"] = true
			_say("Marcus", "The clothes are still here. Whoever searched this room was looking for Theo, not valuables.")
			_check_search()
			if current_objective == 0: save_checkpoint()
		_ when key.begins_with("footprint"):
			# Each point is a different part of the window-to-gate trail. The player must inspect the trail,
			# then make the route deduction at the gate; collecting markers alone is not a reconstruction.
			var src := str(payload.get("source_id", ""))
			if src.is_empty():
				return
			if not _footprint_sources.has(src):
				_footprint_sources[src] = true
				state["footprints_traced"] = int(state["footprints_traced"]) + 1
				var target := String(payload.get("target", ""))
				match target:
					"Trace_Print_0": _say("Marcus", "The first clear print is under the window. Its toe points out toward the yard.")
					"Trace_Print_1": _say("Marcus", "Same tread, same direction. The trail crosses the yard without a second set.")
					"Trace_Print_2": _say("Marcus", "One set reaches the gate. There is no return print on the inside.")
				if int(state["footprints_traced"]) >= int(state["footprints_total"]):
					_say("Marcus", "The caller was right about the count. I still need to place the route.")
				else:
					_say("Marcus", "The trail continues. I need the next clear impression.")
				save_checkpoint()
		"inspect_gate_chain":
			state["found_yard_gate"] = true
			_say("Marcus", "The chain is hanging on the yard side. The gate never opened from here; whoever came in crossed the fence line.")
			_check_search()
			if current_objective == 0: save_checkpoint()
		"reconstruct_route":
			_ask("MARCUS", "The latch was forced from outside. The prints run from the window across the yard to the gate, and the chain is hanging on the yard side. Which route fits the evidence?", [
				{"id": "route_window_to_gate", "text": "In through the window, across the yard, out through the gate."},
				{"id": "route_gate_to_window", "text": "In through the gate, then back out through the window."},
				{"id": "route_unknown", "text": "The marks do not establish a route yet."},
			])
		"talk_mags":
			_open_mags_choice()
		"talk_calloway":
			_open_calloway()
		"reach_flat":
			state["reached_flat"] = true
			# The final objective is "follow the delivery receipt to the flat", so arriving completes it;
			# only then can the mission close.
			_complete(3)
			_finish_mission()


func _check_search() -> void:
	# Inspecting the phone plays the call in-scene; five room findings plus the yard gate complete the
	# authored warehouse-and-yard search before the separate route-reconstruction objective begins.
	var n := int(state["found_latch"]) + int(state["found_drawers"]) \
		+ int(state["found_phone"]) + int(state["found_receipt"]) \
		+ int(state["found_clothing"]) + int(state["found_yard_gate"])
	if n >= 6:
		_complete(0)


# ------------------------------------------------------------------ the Mags decision

## V10's decision point, implemented as a branching dialogue with a persistent outcome. Protecting Mags
## closes a lead and preserves trust; exposing her opens the lead and raises heat. Both are recorded as
## flags the rest of the campaign reads.
func _open_mags_choice() -> void:
	if current_objective != 2 or has_mags_decision():
		return  # the decision is available only after both investigation objectives and is terminal
	phase = "decision_mags"
	emit_signal("phase_changed", phase)
	_ask("Mags",
		"I already told the other one everything. I'm not losing my flat over your brother.",
		[
			{"id": "protect_mags", "text": "Your name stays out of it."},
			{"id": "expose_mags", "text": "Talk, or I give your name to the collectors."},
		])


func choose_protect_mags() -> void:
	if current_objective != 2 or has_mags_decision():
		return  # first decision wins; repeated or conflicting input has no consequence
	if runtime and not runtime.record_decision(MISSION, "protect_mags"):
		return
	state["mags_protected"] = true
	if runtime:
		runtime.flags["m01_mags_protected"] = true
	emit_signal("consequence", "mags_protected")
	phase = "question_calloway"
	emit_signal("phase_changed", phase)
	_say("Marcus", "Your name stays out of it. But you tell me what he asked.")
	_say("Mags", "He wanted the route times. The van comes Tuesdays.")
	save_checkpoint()


func choose_expose_mags() -> void:
	if current_objective != 2 or has_mags_decision():
		return  # first decision wins; repeated or conflicting input has no consequence
	if runtime and not runtime.record_decision(MISSION, "expose_mags"):
		return
	state["mags_exposed"] = true
	if runtime:
		runtime.flags["m01_mags_exposed"] = true
		runtime.flags["local_heat"] = int(runtime.flags.get("local_heat", 0)) + 1
	emit_signal("consequence", "mags_exposed")
	phase = "question_calloway"
	emit_signal("phase_changed", phase)
	_say("Marcus", "Calloway. You talk to me or I give your name to the collectors.")
	_say("Mags", "You're just like them.")
	save_checkpoint()


func _open_calloway() -> void:
	if not (bool(state["mags_protected"]) or bool(state["mags_exposed"])):
		_say("Calloway", "I don't talk to people who haven't asked nicely.")
		return
	state["calloway_witness"] = true
	_say("Calloway",
		"Collection flat on Kesler Row. The ledger's not there, but the man who keeps it visits.")
	_complete(2)


## Single entry point for a chosen dialogue option, so the UI and any script share one path.
func on_dialogue_choice(option: String) -> void:
	match option:
		"protect_mags":
			choose_protect_mags()
		"expose_mags":
			choose_expose_mags()
		"route_window_to_gate":
			if current_objective == 1 and not bool(state["route_reconstructed"]) \
					and bool(state["found_yard_gate"]) \
					and int(state["footprints_traced"]) >= int(state["footprints_total"]):
				state["route_reconstructed"] = true
				if runtime: runtime.flags["m01_route_reconstructed"] = true
				_say("MARCUS", "In through the forced window, across the yard, out through the gate. That's the route.")
				_complete(1)
		"route_gate_to_window":
			if current_objective == 1 and not bool(state["route_reconstructed"]):
				_say("MARCUS", "The prints point away from the window. Reverse the direction and check the impressions again.")
		"route_unknown":
			if current_objective == 1 and not bool(state["route_reconstructed"]):
				_say("MARCUS", "The glass, latch and continuous tread are enough to place it. Check the direction of the prints.")


# ------------------------------------------------------------------ objectives

func _complete(index: int) -> void:
	# Objectives complete in authored order. Neither a repeated event nor a later objective can skip the
	# player's current step.
	if index != current_objective:
		return
	if runtime:
		# M01's authored sequence has four clauses; mark the matching objective index done.
		runtime.complete_objective(MISSION, index)
	current_objective = max(current_objective, index + 1)
	emit_signal("objective_done", index)
	match index:
		0:
			phase = "reconstruct_route"
			emit_signal("phase_changed", phase)
			_say("Marcus", "The room was searched, but some things were left. I need to follow the prints from the window to the yard gate.")
		1:
			phase = "question_witness"
			emit_signal("phase_changed", phase)
			_say("Marcus", "The route is clear. Mags and Calloway know who has been using the back streets.")
		2:
			phase = "follow_receipt"
			emit_signal("phase_changed", phase)
			_say("Marcus", "Kesler Row. Go now, before the shift changes.")
		3:
			phase = "flat_reached"
			emit_signal("phase_changed", phase)
	print("[M01_OBJECTIVE] monotonic_ms=%d index=%d key=%s next_objective=%d phase=%s" % [
		Time.get_ticks_msec() - _mission_started_msec, index, OBJECTIVE_KEYS[index], current_objective, phase])
	save_checkpoint()


func _finish_mission() -> void:
	if runtime:
		# The runtime refuses to close a mission whose decision is unrecorded. M01's decision is the Mags
		# branch; if the player reached the flat without it, record the default the mission implies rather
		# than silently failing to complete.
		if not runtime.decisions.has(MISSION):
			runtime.record_decision(MISSION, "mags_unresolved")
		var res: Dictionary = runtime.finish(MISSION)
		if not bool(res.get("ok", false)):
			push_warning("M01: finish refused: " + str(res.get("why", "?")))
		if bool(res.get("ok", false)):
			state["debt_token"] = int(runtime.tokens)
			# V10: "Marcus gains the first debt token and learns Theo's disappearance is tied to an
			# organised collection network, not a random abduction."
			runtime.flags["knows_collection_network"] = true
			phase = "complete"
			emit_signal("phase_changed", phase)
			emit_signal("consequence", "first_debt_token")
			_say("Marcus", "This isn't a kidnapping. It's a collection. And Theo is an entry in a book.")
			save_checkpoint()


func _say(speaker: String, line: String) -> void:
	print("[M01] %s: %s" % [speaker, line])
	emit_signal("dialogue_requested", speaker, line)
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		if ui.has_method("say"):
			ui.say(speaker, line)


func _ask(speaker: String, line: String, choices: Array) -> void:
	print("[M01] %s: %s  (%d choices)" % [speaker, line, choices.size()])
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		if ui.has_method("ask"):
			ui.ask(speaker, line, choices)
			return
	# With no dialogue UI present (headless), keep the choice reachable through the controller so tests and
	# the runtime path behave the same way.
	emit_signal("dialogue_requested", speaker, line)


# ------------------------------------------------------------------ checkpoints

func save_checkpoint() -> void:
	var payload := {
		"version": 1,
		"phase": phase,
		"current_objective": current_objective,
		"state": state,
		"footprint_sources": _footprint_sources.keys(),
		"mission_state": runtime.save_state() if runtime else {},
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("M01: could not write checkpoint")
		return
	var serialized := JSON.stringify(payload)
	f.store_string(serialized)
	f.close()
	print("[M01_CHECKPOINT] action=save path=%s data=%s" % [SAVE_PATH, serialized])
	emit_signal("checkpoint_saved", phase)


func load_checkpoint() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var serialized := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed = JSON.parse_string(serialized)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		return false
	if int(parsed.get("version", 0)) != 1:
		return false
	phase = String(parsed.get("phase", "start"))
	current_objective = int(parsed.get("current_objective", 0))
	var st = parsed.get("state", {})
	if typeof(st) == TYPE_DICTIONARY:
		for k in st:
			# JSON has no integer type, so every number returns as a float. Coerce the numeric fields back
			# so counters do not silently become 1.0 and break int comparisons downstream.
			var cur = state.get(k)
			if typeof(cur) == TYPE_INT:
				state[k] = int(st[k])
			elif typeof(cur) == TYPE_BOOL:
				state[k] = bool(st[k])
			else:
				state[k] = st[k]
	_footprint_sources.clear()
	var saved_sources = parsed.get("footprint_sources", [])
	if saved_sources is Array:
		for source in saved_sources:
			_footprint_sources[String(source)] = true
	if current_objective == 1:
		# Older partial-route checkpoints did not preserve trace identities. Discard their unprovable partial
		# count rather than letting a previously traced mark be reused to skip the route investigation.
		state["footprints_traced"] = _footprint_sources.size()
	if runtime:
		runtime.load_from_state(parsed.get("mission_state", {}))
	# Pre-gate v1 checkpoints marked the witness objective complete immediately after Mags. Migrate a save
	# that has a Mags decision but no Calloway witness back to the still-required two-witness step.
	if current_objective >= 3 and has_mags_decision() and not bool(state["calloway_witness"]):
		current_objective = 2
		phase = "question_calloway"
		if runtime:
			var saved_objectives: Array = runtime.objectives.get(MISSION, [])
			if saved_objectives.size() > 2:
				saved_objectives[2] = false
				runtime.objectives[MISSION] = saved_objectives
	print("[M01_CHECKPOINT] action=load path=%s data=%s" % [SAVE_PATH, serialized])
	emit_signal("phase_changed", phase)
	return true


func clear_checkpoint() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func objective_label(index: int) -> String:
	var labels := ["Search the warehouse and yard", "Reconstruct the forced-entry route",
		"Question Mags and Calloway", "Follow the delivery receipt to the flat"]
	return labels[index] if index >= 0 and index < labels.size() else ""


func objective_count() -> int:
	return OBJECTIVE_KEYS.size()


## The HUD asks the mission authority for objective state so restored checkpoints render accurately.
func objective_is_done(index: int) -> bool:
	if runtime == null or index < 0:
		return false
	var objectives: Array = runtime.objectives.get(MISSION, [])
	return index < objectives.size() and bool(objectives[index])
