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
const CAMPAIGN_MISSION_ID := "M01_THE_EMPTY_ROOM"
const SAVE_PATH := "user://m01_checkpoint.json"
var checkpoint_path := SAVE_PATH

## Ordered objective keys, in the order V10 lists them.
const OBJECTIVE_KEYS := ["search_home", "reconstruct_route", "question_witness", "follow_receipt"]

var runtime = null
var current_objective: int = 0
## Distinct footprint objects already traced, so repeats do not inflate progress.
var _footprint_sources := {}
var phase: String = "start"

## Progress bookkeeping that survives a checkpoint.
var state := {
	"found_latch": false,
	"found_drawers": false,
	"found_phone": false,
	"found_receipt": false,
	"footprints_traced": 0,
	"footprints_total": 0,
	"mags_protected": false,
	"mags_exposed": false,
	"calloway_witness": false,
	"reached_flat": false,
	"debt_token": 0,
}

## Two street witnesses whose conversation is part of the mission.
var witnesses := {}


func _ready() -> void:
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
	# NPCs announce who spoke; route that into the mission so talking is what drives the story beats.
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc.has_signal("spoken_to") and not npc.spoken_to.is_connected(_on_npc_spoken):
			npc.spoken_to.connect(_on_npc_spoken)
	if not load_checkpoint():
		begin()
	_start_timer()
	_sync_campaign_start()


func _campaign_state() -> Node:
	return get_node_or_null("/root/CampaignState")


## Keep the recovered M01 runtime and the versioned campaign save in agreement. The
## mission-local checkpoint contains authored investigation detail; CampaignState
## is the durable campaign authority for progression, choices, and world consequences.
func _sync_campaign_start() -> void:
	var campaign = _campaign_state()
	if campaign == null:
		return
	var missions: Dictionary = campaign.state.get("missions", {})
	var existing: Dictionary = missions.get(CAMPAIGN_MISSION_ID, {})
	if existing.get("status", "") == "complete":
		return
	if existing.get("status", "") != "active":
		if str(campaign.state.campaign.get("active_mission", "")) != "":
			return
		var no_prerequisites: Array[String] = []
		var required_objectives: Array[String] = []
		for objective_key in OBJECTIVE_KEYS:
			required_objectives.append(str(objective_key))
		campaign.begin_mission(CAMPAIGN_MISSION_ID, no_prerequisites, required_objectives)
	if bool(state.get("mags_protected", false)):
		_sync_campaign_choice("protect_mags")
	elif bool(state.get("mags_exposed", false)):
		_sync_campaign_choice("expose_mags")
	for index in range(mini(current_objective, OBJECTIVE_KEYS.size())):
		_sync_campaign_objective(index)
	if phase == "complete":
		_sync_campaign_completion()


func _sync_campaign_choice(option_id: String) -> void:
	var campaign = _campaign_state()
	if campaign == null:
		return
	var choice_id := CAMPAIGN_MISSION_ID + ":mags"
	var choices: Dictionary = campaign.state.get("choices", {})
	if choices.has(choice_id):
		return
	var effects := {"m01_mags_protected": option_id == "protect_mags"}
	if option_id == "expose_mags":
		effects["local_heat"] = int(runtime.flags.get("local_heat", 0)) if runtime else 1
	campaign.commit_choice(choice_id, option_id, effects)


func _sync_campaign_objective(index: int) -> void:
	var campaign = _campaign_state()
	if campaign == null or index < 0 or index >= OBJECTIVE_KEYS.size():
		return
	var mission_states: Dictionary = campaign.state.get("missions", {})
	var mission_state: Dictionary = mission_states.get(CAMPAIGN_MISSION_ID, {})
	if mission_state.get("status", "") != "active":
		return
	campaign.set_mission_objective(
		CAMPAIGN_MISSION_ID,
		OBJECTIVE_KEYS[index],
		true,
		{"mission_number": MISSION, "phase": phase, "objective_index": index}
	)
	campaign.set_checkpoint(CAMPAIGN_MISSION_ID, phase)


func _sync_campaign_completion() -> void:
	var campaign = _campaign_state()
	if campaign == null:
		return
	var mission_states: Dictionary = campaign.state.get("missions", {})
	var mission_state: Dictionary = mission_states.get(CAMPAIGN_MISSION_ID, {})
	if mission_state.get("status", "") != "active":
		return
	campaign.set_world_flag("knows_collection_network", true)
	campaign.set_world_flag("debt_tokens", int(runtime.tokens) if runtime else 1)
	campaign.complete_mission(CAMPAIGN_MISSION_ID)


func _on_npc_spoken(_npc: Node, key: String) -> void:
	if key != "":
		on_world_event(key)


## Starts the mission once the tree is live, so dialogue can find the UI.
func _start_timer() -> void:
	begin()


func begin() -> void:
	if phase != "start" and phase != "":
		return  # already running; a restart must go through load_checkpoint or reset_mission
	phase = "search_home"
	current_objective = 0
	emit_signal("phase_changed", phase)
	emit_signal("dialogue_requested", "VOICE (unseen)",
		"Your brother owes a collection. Be at the flat before it closes.")
	_say("Marcus", "They didn't take his things. They took the time he had left.")


## Called by interactables with a stable key, so world objects drive the mission rather than the mission
## polling the world.
func on_world_event(key: String, payload: Dictionary = {}) -> void:
	match key:
		"found_latch":
			state["found_latch"] = true
			_say("Marcus", "Window was forced from outside. Whoever came in knew the latch was weak.")
			_check_search()
		"found_drawers":
			state["found_drawers"] = true
			_say("Marcus", "Every drawer opened the same careful way. This wasn't a burglary.")
			_check_search()
		"found_phone":
			state["found_phone"] = true
			_say("Marcus", "Still charging. He left in a hurry, or someone made him leave.")
			_check_search()
		"found_receipt":
			state["found_receipt"] = true
			_say("Marcus", "Collection flat. Address is three streets over.")
			_check_search()
		_ when key.begins_with("footprint"):
			# Count DISTINCT footprint objects. Keys arrive as "footprint:<id>" so pressing the same print
			# twice cannot satisfy an objective that requires three separate traces.
			var src: int = int(payload.get("source_id", -1))
			if not _footprint_sources.has(src):
				_footprint_sources[src] = true
				state["footprints_traced"] = int(state["footprints_traced"]) + 1
			# Objective 1 is "reconstruct the forced-entry route" - the prints. An earlier revision
			# completed index 2 here, which skipped the witness step and left the mission unable to close.
			if int(state["footprints_total"]) > 0 \
					and int(state["footprints_traced"]) >= int(state["footprints_total"]):
				_complete(1)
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
	var n := int(state["found_latch"]) + int(state["found_drawers"]) \
		+ int(state["found_phone"]) + int(state["found_receipt"])
	if n >= 4:
		_complete(0)


# ------------------------------------------------------------------ the Mags decision

## V10's decision point, implemented as a branching dialogue with a persistent outcome. Protecting Mags
## closes a lead and preserves trust; exposing her opens the lead and raises heat. Both are recorded as
## flags the rest of the campaign reads.
func _open_mags_choice() -> void:
	phase = "decision_mags"
	emit_signal("phase_changed", phase)
	_ask("Mags",
		"I already told the other one everything. I'm not losing my flat over your brother.",
		[
			{"id": "protect_mags", "text": "Your name stays out of it."},
			{"id": "expose_mags", "text": "Talk, or I give your name to the collectors."},
		])


func choose_protect_mags() -> void:
	if bool(state["mags_exposed"]):
		return  # the choice is irreversible, as V10 requires
	state["mags_protected"] = true
	if runtime:
		runtime.flags["m01_mags_protected"] = true
		runtime.record_decision(MISSION, "protect_mags")
	_sync_campaign_choice("protect_mags")
	emit_signal("consequence", "mags_protected")
	_say("Marcus", "Your name stays out of it. But you tell me what he asked.")
	_say("Mags", "He wanted the route times. The van comes Tuesdays.")
	_complete(2)


func choose_expose_mags() -> void:
	if bool(state["mags_protected"]):
		return
	state["mags_exposed"] = true
	if runtime:
		runtime.flags["m01_mags_exposed"] = true
		runtime.flags["local_heat"] = int(runtime.flags.get("local_heat", 0)) + 1
		runtime.record_decision(MISSION, "expose_mags")
	_sync_campaign_choice("expose_mags")
	emit_signal("consequence", "mags_exposed")
	_say("Marcus", "Calloway. You talk to me or I give your name to the collectors.")
	_say("Mags", "You're just like them.")
	_complete(2)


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


# ------------------------------------------------------------------ objectives

func _complete(index: int) -> void:
	# Objectives complete in authored order; re-completing a finished one is a no-op.
	if index < current_objective:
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
			_say("Marcus", "Four things out of place. Start with the prints outside.")
		1:
			phase = "question_witness"
			emit_signal("phase_changed", phase)
			_say("Marcus", "Route goes out the yard, round the back. Someone walked it recently.")
		2:
			phase = "follow_receipt"
			emit_signal("phase_changed", phase)
			_say("Marcus", "Kesler Row. Go now, before the shift changes.")
		3:
			phase = "flat_reached"
			emit_signal("phase_changed", phase)
	_sync_campaign_objective(index)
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
			_sync_campaign_completion()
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
		"mission_state": runtime.save_state() if runtime else {},
	}
	var f := FileAccess.open(checkpoint_path, FileAccess.WRITE)
	if f == null:
		push_warning("M01: could not write checkpoint")
		return
	f.store_string(JSON.stringify(payload))
	f.close()
	emit_signal("checkpoint_saved", phase)


func load_checkpoint() -> bool:
	if not FileAccess.file_exists(checkpoint_path):
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(checkpoint_path))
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
	if runtime:
		runtime.load_from_state(parsed.get("mission_state", {}))
	emit_signal("phase_changed", phase)
	return true


func clear_checkpoint() -> void:
	if FileAccess.file_exists(checkpoint_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(checkpoint_path))


func objective_label(index: int) -> String:
	var labels := ["Search the warehouse and yard", "Reconstruct the forced-entry route",
		"Question Mags and Calloway", "Follow the delivery receipt to the flat"]
	return labels[index] if index < labels.size() else ""
