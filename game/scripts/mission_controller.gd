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
var checkpoint_path := ""
var campaign_path := ""
const NEXT_MISSION_SCENE := "res://scenes/m02_collection_route.tscn"

## Ordered objective keys, in the order V10 lists them.
const OBJECTIVE_KEYS := ["search_home", "reconstruct_route", "question_witness", "follow_receipt"]

var save_paths: Node
var runtime = null
var current_objective: int = 0
var _mission_started_msec := 0
## Distinct footprint objects already traced, so repeats do not inflate progress.
var _footprint_sources := {}
var phase: String = "start"
var _continue_button: Button

## Progress bookkeeping that survives a checkpoint.
var state := {
	"found_latch": false,
	"found_drawers": false,
	"found_phone": false,
	"found_receipt": false,
	"found_clothing": false,
	"found_yard_gate": false,
	"unknown_call_heard": false,
	"phone_followup_answered": false,
	"footprints_traced": 0,
	"footprints_total": 0,
	"route_origin_identified": false,
	"route_reconstructed": false,
	"mags_protected": false,
	"mags_exposed": false,
	"calloway_route_asked": false,
	"calloway_address_asked": false,
	"calloway_ledger_asked": false,
	"calloway_witness": false,
	"reached_flat": false,
	"flat_notice_checked": false,
	"flat_letterbox_checked": false,
	"flat_service_marks_checked": false,
	"flat_entry_reconstructed": false,
	"flat_carbon_slip_recovered": false,
	"debt_token": 0,
}

## Two street witnesses whose conversation is part of the mission.
var witnesses := {}


func _ready() -> void:
	save_paths = get_node_or_null("/root/SavePaths")
	if not save_paths.require_valid():
		return
	checkpoint_path = save_paths.path("m01_checkpoint.json")
	campaign_path = save_paths.path("campaign_save.json")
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
	_create_continue_button()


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
	if key == "inspect_flat_notice":
		return current_objective == 3 and bool(state["reached_flat"]) and not bool(state["flat_notice_checked"])
	if key == "inspect_flat_letterbox":
		return current_objective == 3 and bool(state["reached_flat"]) and not bool(state["flat_letterbox_checked"])
	if key == "inspect_flat_service_marks":
		return current_objective == 3 and bool(state["reached_flat"]) and not bool(state["flat_service_marks_checked"])
	if key == "deduce_flat_entry":
		return current_objective == 3 and bool(state["reached_flat"]) \
			and bool(state["flat_notice_checked"]) and bool(state["flat_letterbox_checked"]) \
			and bool(state["flat_service_marks_checked"]) and not bool(state["flat_entry_reconstructed"])
	if key == "reach_flat":
		return current_objective == 3 and not bool(state["reached_flat"])
	if key == "recover_flat_carbon_slip":
		return current_objective == 3 and bool(state["flat_entry_reconstructed"]) \
			and not bool(state["flat_carbon_slip_recovered"])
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
	if key == "reach_flat":
		return current_objective == 3 and not bool(state["reached_flat"])
	if key == "inspect_flat_notice":
		return current_objective == 3 and bool(state["reached_flat"]) and not bool(state["flat_notice_checked"])
	if key == "inspect_flat_letterbox":
		return current_objective == 3 and bool(state["reached_flat"]) and not bool(state["flat_letterbox_checked"])
	if key == "inspect_flat_service_marks":
		return current_objective == 3 and bool(state["reached_flat"]) and not bool(state["flat_service_marks_checked"])
	if key == "deduce_flat_entry":
		return current_objective == 3 and bool(state["reached_flat"]) \
			and bool(state["flat_notice_checked"]) and bool(state["flat_letterbox_checked"]) \
			and bool(state["flat_service_marks_checked"]) and not bool(state["flat_entry_reconstructed"])
	if key == "recover_flat_carbon_slip":
		return current_objective == 3 and bool(state["flat_entry_reconstructed"]) \
			and not bool(state["flat_carbon_slip_recovered"])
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
			_say("UNKNOWN CALLER", "The answer is in what he left behind. Ask one thing before I hang up.")
			_ask("MARCUS", "What do you ask the caller?", [
				{"id": "phone_ask_route", "text": "Where did Theo go after the room?"},
				{"id": "phone_ask_tap", "text": "How do you know his old signal?"},
				{"id": "phone_ask_reason", "text": "Why risk calling me?"},
			])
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
			_ask_route_origin()
		"inspect_flat_notice":
			state["flat_notice_checked"] = true
			_say("Marcus", "The building notice lists 12 Kesler Row, but the front units are residential. The delivery times are handwritten beside the rear-stair column.")
			save_checkpoint()
		"inspect_flat_letterbox":
			state["flat_letterbox_checked"] = true
			_say("Marcus", "The slot marked 3B has a fresh carbon edge caught under the lip. The receipt's ink transfer is the same blue-black.")
			save_checkpoint()
		"inspect_flat_service_marks":
			state["flat_service_marks_checked"] = true
			_say("Marcus", "New scrape on the service-side jamb, old dust on the street door. The delivery went up the rear stair.")
			save_checkpoint()
		"deduce_flat_entry":
			_ask("MARCUS", "The notice points to the rear stair, the letterbox matches the receipt, and the scrape is on the service jamb. Which entrance did the collector use?", [
				{"id": "flat_use_service_stair", "text": "The service stair to 3B; the marks and paper match."},
				{"id": "flat_use_front_door", "text": "The street door; it is the most direct entrance."},
				{"id": "flat_no_route", "text": "The receipt does not identify an entrance."},
			])
		"recover_flat_carbon_slip":
			state["flat_carbon_slip_recovered"] = true
			_say("Marcus", "A carbon slip is tucked behind the slot. Theo's account is marked OPEN and routed through the collection network. This wasn't a random abduction.")
			_complete(3)
			_finish_mission()
		"talk_mags":
			_open_mags_choice()
		"talk_calloway":
			_open_calloway()
		"reach_flat":
			state["reached_flat"] = true
			_say("Marcus", "Kesler Row, number 12. The receipt gets me to the building, not through the door. I need to match the delivery notice, the letterbox and the fresh marks before I choose an entrance.")
			if bool(state["mags_protected"]):
				_say("Marcus", "Calloway kept Mags out of it. No code, no shortcut. The paper trail has to be enough.")
			else:
				_say("Marcus", "I used Mags's name. The heat is up; someone may already know I'm here. I still need the right entry, not a fight in the street.")
			save_checkpoint()


func _check_search() -> void:
	# Inspecting the phone plays the call in-scene; five room findings plus the yard gate complete the
	# authored warehouse-and-yard search before the separate route-reconstruction objective begins.
	var phone_investigation_done := bool(state["found_phone"]) and bool(state["phone_followup_answered"])
	var n := int(state["found_latch"]) + int(state["found_drawers"]) \
		+ int(phone_investigation_done) + int(state["found_receipt"]) \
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
	_say("Calloway", "Three questions. Ask about the route, the address, and what was left behind. Then I am done.")
	_ask_calloway_topic()


func _ask_calloway_topic() -> void:
	if current_objective != 2 or bool(state["calloway_witness"]):
		return
	var choices: Array = []
	if not bool(state["calloway_route_asked"]):
		choices.append({"id": "calloway_ask_route", "text": "Which route did the collection van use?"})
	if not bool(state["calloway_address_asked"]):
		choices.append({"id": "calloway_ask_address", "text": "Where did the delivery go?"})
	if not bool(state["calloway_ledger_asked"]):
		choices.append({"id": "calloway_ask_ledger", "text": "What did the collector leave behind?"})
	if choices.is_empty():
		state["calloway_witness"] = true
		_complete(2)
		return
	_ask("CALLOWAY", "What do you press him on?", choices)


func _resolve_calloway_topic(option: String) -> void:
	if current_objective != 2 or bool(state["calloway_witness"]):
		return
	match option:
		"calloway_ask_route":
			state["calloway_route_asked"] = true
			if bool(state["mags_protected"]):
				_say("Calloway", "The van uses the rear lane on Tuesdays. Mags told you the day; she never saw who rode in it.")
			else:
				_say("Calloway", "You said Mags's name out loud. The crew will change the hour, but the Tuesday rear-lane mark is still on the receipt.")
		"calloway_ask_address":
			state["calloway_address_asked"] = true
			_say("Calloway", "Number 12, Kesler Row, unit 3B. The slip is a delivery loop, not a front-door call.")
		"calloway_ask_ledger":
			state["calloway_ledger_asked"] = true
			_say("Calloway", "The ledger travels with its keeper. He leaves a carbon copy in the unit's service letterbox after the last round.")
	if bool(state["calloway_route_asked"]) and bool(state["calloway_address_asked"]) \
			and bool(state["calloway_ledger_asked"]):
		state["calloway_witness"] = true
		_complete(2)
	else:
		save_checkpoint()
		_ask_calloway_topic()


func _ask_route_origin() -> void:
	_ask("MARCUS", "The first print is under the forced window. The tread points out, not in. Where did the set begin?", [
		{"id": "route_origin_window", "text": "At the window; the toe points into the yard."},
		{"id": "route_origin_gate", "text": "At the gate; the person came in from the lane."},
		{"id": "route_origin_unsure", "text": "There is not enough evidence to tell."},
	])


func _ask_route_exit() -> void:
	_ask("MARCUS", "The chain hangs on the yard side and the prints continue to the fence. How did the person leave?", [
		{"id": "route_exit_gate", "text": "Out through the yard gate; the chain was never opened from the street."},
		{"id": "route_exit_window", "text": "Back out through the forced window."},
		{"id": "route_exit_unsure", "text": "The exit cannot be placed yet."},
	])


## Single entry point for a chosen dialogue option, so the UI and any script share one path.
func on_dialogue_choice(option: String) -> void:
	match option:
		"protect_mags":
			choose_protect_mags()
		"expose_mags":
			choose_expose_mags()
		"phone_ask_route":
			state["phone_followup_answered"] = true
			_say("UNKNOWN CALLER", "Kesler Row, unit 3B. The receipt will get you to the building; follow the rear-lane marks to the service entry.")
			if runtime: runtime.flags["m01_phone_route_hint"] = true
			_check_search()
			save_checkpoint()
		"phone_ask_tap":
			state["phone_followup_answered"] = true
			_say("UNKNOWN CALLER", "Theo kept the two-tap signal after you both left the room. Someone close enough to know that has been watching the back lane.")
			_check_search()
			save_checkpoint()
		"phone_ask_reason":
			state["phone_followup_answered"] = true
			_say("UNKNOWN CALLER", "I carried the return slips. I called because Theo's name is still open in their book, and that means he is alive for now.")
			_check_search()
			save_checkpoint()
		"route_origin_window":
			if current_objective == 1 and not bool(state["route_origin_identified"]):
				state["route_origin_identified"] = true
				_say("MARCUS", "Out through the window. The tread keeps that direction across the yard.")
				save_checkpoint()
				_ask_route_exit()
		"route_origin_gate", "route_origin_unsure":
			if current_objective == 1 and not bool(state["route_reconstructed"]):
				_say("MARCUS", "The first print's toe faces away from the window. Start with direction, then test the chain against the last mark.")
				_ask_route_origin()
		"route_exit_gate":
			if current_objective == 1 and bool(state["route_origin_identified"]) \
					and not bool(state["route_reconstructed"]) and bool(state["found_yard_gate"]) \
					and int(state["footprints_traced"]) >= int(state["footprints_total"]):
				state["route_reconstructed"] = true
				if runtime: runtime.flags["m01_route_reconstructed"] = true
				_say("MARCUS", "In through the forced window, across the yard, out through the gate. The chain and one-way tread agree.")
				_complete(1)
		"route_exit_window", "route_exit_unsure":
			if current_objective == 1 and bool(state["route_origin_identified"]) and not bool(state["route_reconstructed"]):
				_say("MARCUS", "The chain is still hooked on the yard side. Compare that with the last print at the fence.")
				_ask_route_exit()
		"calloway_ask_route", "calloway_ask_address", "calloway_ask_ledger":
			_resolve_calloway_topic(option)
		"flat_use_service_stair":
			if current_objective == 3 and bool(state["reached_flat"]) \
					and bool(state["flat_notice_checked"]) and bool(state["flat_letterbox_checked"]) \
					and bool(state["flat_service_marks_checked"]) and not bool(state["flat_entry_reconstructed"]):
				state["flat_entry_reconstructed"] = true
				_say("MARCUS", "Service stair to 3B. The notice, carbon edge and jamb scrape all point to the same delivery path.")
				save_checkpoint()
		"flat_use_front_door", "flat_no_route":
			if current_objective == 3 and bool(state["reached_flat"]) and not bool(state["flat_entry_reconstructed"]):
				_say("MARCUS", "The front has old dust and no delivery mark. Check what the back stair and slot have in common.")
				_ask("MARCUS", "Which entry matches the evidence?", [
					{"id": "flat_use_service_stair", "text": "The service stair to 3B; the marks and paper match."},
					{"id": "flat_use_front_door", "text": "The street door; it is the most direct entrance."},
					{"id": "flat_no_route", "text": "The receipt does not identify an entrance."},
				])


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
			runtime.save_to(campaign_path)
			state["debt_token"] = int(runtime.tokens)
			# V10: "Marcus gains the first debt token and learns Theo's disappearance is tied to an
			# organised collection network, not a random abduction."
			runtime.flags["knows_collection_network"] = true
			phase = "complete"
			emit_signal("phase_changed", phase)
			emit_signal("consequence", "first_debt_token")
			_say("Marcus", "This isn't a kidnapping. It's a collection. And Theo is an entry in a book.")
			save_checkpoint()
			if _continue_button:
				_continue_button.visible = true


func _create_continue_button() -> void:
	var layer := CanvasLayer.new()
	layer.name = "M01CampaignContinue"
	layer.layer = 8
	_continue_button = Button.new()
	_continue_button.name = "ContinueToM02"
	_continue_button.text = "CONTINUE  ·  THE COLLECTION ROUTE"
	_continue_button.custom_minimum_size = Vector2(440, 58)
	_continue_button.anchor_left = .5
	_continue_button.anchor_right = .5
	_continue_button.anchor_top = .88
	_continue_button.anchor_bottom = .88
	_continue_button.offset_left = -220
	_continue_button.offset_right = 220
	_continue_button.offset_top = -30
	_continue_button.offset_bottom = 30
	_continue_button.visible = phase == "complete"
	_continue_button.pressed.connect(_continue_to_m02)
	layer.add_child(_continue_button)
	get_parent().add_child(layer)


func _continue_to_m02() -> void:
	if not runtime or not bool(runtime.completed.get(MISSION, false)):
		return
	if ResourceLoader.exists(NEXT_MISSION_SCENE):
		get_tree().change_scene_to_file(NEXT_MISSION_SCENE)
	else:
		push_error("M01: next mission scene missing " + NEXT_MISSION_SCENE)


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
	var serialized := JSON.stringify(payload)
	if not save_paths.write_json_atomic(checkpoint_path, payload):
		push_warning("M01: could not atomically write checkpoint")
		return
	print("[M01_CHECKPOINT] action=save path=%s data=%s" % [checkpoint_path, serialized])
	emit_signal("checkpoint_saved", phase)


func load_checkpoint() -> bool:
	var parsed = save_paths.load_json(checkpoint_path)
	if not parsed is Dictionary:
		return false
	var serialized := JSON.stringify(parsed)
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
	# Older v1 checkpoints saved the phone as found before the caller's follow-up had become an
	# authored choice. Reopen that single clue on load rather than silently counting an unanswered call.
	if bool(state.get("found_phone", false)) and not bool(state.get("phone_followup_answered", false)):
		state["found_phone"] = false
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
	print("[M01_CHECKPOINT] action=load path=%s data=%s" % [checkpoint_path, serialized])
	emit_signal("phase_changed", phase)
	return true


func clear_checkpoint() -> void:
	save_paths.delete_file(checkpoint_path)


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
