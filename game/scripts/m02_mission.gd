extends Node
## Playable M02, derived from the project's binding mission-data entry:
## photograph the route, tail its delivery vehicle, identify two stops, intercept its paper ledger.
## It owns no new narrative claims; dialogue is limited to the authored decision text.

signal phase_changed(phase: String)
signal objective_done(index: int)
signal mission_completed

const MISSION_NUMBER := 2
const CAMPAIGN_ID := "M02_THE_COLLECTION_ROUTE"
const PREREQUISITES: Array[String] = ["M01_THE_EMPTY_ROOM"]
const OBJECTIVE_KEYS: Array[String] = [
	"photograph_route", "tail_van", "identify_stops", "intercept_ledger"
]
const ROUTE_EVIDENCE := ["m02_route_a", "m02_route_b", "m02_route_c"]
const STOP_EVIDENCE := ["m02_stop_a", "m02_stop_b"]

var phase := "locked"
var mission_number := MISSION_NUMBER
var runtime: Node
var campaign: Node
var player: Node3D
var courier: AnimatableBody3D
var _tail_seconds := 0.0
var _tail_seconds_required := 7.0
var _tail_distance_min := 4.0
var _tail_distance_max := 21.0
var _tail_seen := false
var _tail_lost_seconds := 0.0
var _tail_suspicion := 0.0
var recovery_count := 0


func _ready() -> void:
	add_to_group("mission_controller")
	campaign = get_node_or_null("/root/CampaignState")
	runtime = get_node_or_null("../MissionRuntime")
	player = get_node_or_null("../Player")
	courier = get_node_or_null("../Courier")
	if campaign == null or runtime == null or player == null or courier == null:
		push_error("M02: required campaign, runtime, player or courier node is missing")
		return
	if courier.has_signal("stop_reached"):
		courier.stop_reached.connect(_on_courier_stop)
	if not campaign.state.campaign.completed_missions.has(PREREQUISITES[0]):
		push_error("M02 cannot begin before M01 completion")
		return
	var existing: Dictionary = campaign.state.missions.get(CAMPAIGN_ID, {})
	if existing.get("status", "") == "complete":
		phase = "complete"
		phase_changed.emit(phase)
		return
	if existing.get("status", "") != "active":
		if str(campaign.state.campaign.get("active_mission", "")) != "":
			push_error("M02 refused: another mission is active")
			return
		if not campaign.begin_mission(CAMPAIGN_ID, PREREQUISITES, OBJECTIVE_KEYS):
			push_error("M02 could not persist mission start")
			return
	# The M01 decision and receipt evidence alter this mission, not just its report.
	var flags: Dictionary = campaign.state.get("world_flags", {})
	var choices: Dictionary = campaign.state.get("choices", {})
	var m01_choice: Dictionary = choices.get("M01_THE_EMPTY_ROOM:mags", {})
	var exposed := str(m01_choice.get("option_id", "")) == "expose_mags"
	var heat := int(flags.get("local_heat", 0))
	var receipt_evidence: Dictionary = campaign.state.get("evidence", {}).get("m01_receipt", {})
	var recovered_receipt := not receipt_evidence.is_empty()
	_tail_seconds_required = 10.0 if exposed or heat > 0 else 7.0
	_tail_distance_min = 6.0 if exposed or heat > 0 else 4.0
	_tail_distance_max = 17.0 if exposed or heat > 0 else 21.0
	# Evidence from M01 remains in the shared campaign store and can seed the next objective's route clue.
	if recovered_receipt:
		campaign.set_world_flag("m02_entry_receipt_preserved", true)
	var mstate: Dictionary = campaign.state.missions.get(CAMPAIGN_ID, {})
	var objectives: Dictionary = mstate.get("objectives", {})
	var first_open := OBJECTIVE_KEYS.size()
	for i in OBJECTIVE_KEYS.size():
		if not bool(objectives.get(OBJECTIVE_KEYS[i], {}).get("complete", false)):
			first_open = i
			break
	if (
		first_open == OBJECTIVE_KEYS.size()
		and not campaign.state.choices.has(CAMPAIGN_ID + ":ledger")
	):
		first_open = 3
	phase = _phase_for_index(first_open)
	# Mark previously recorded pickups as consumed after the interactables register with the scene tree.
	await get_tree().process_frame
	_apply_saved_interactions()
	if phase == "tail_van":
		courier.start_route()
	elif phase == "identify_stops":
		var evidence: Dictionary = campaign.state.get("evidence", {})
		courier.start_route(1 if evidence.has(STOP_EVIDENCE[0]) else 0)
	elif phase == "await_garage":
		courier.start_route(2)
	elif phase == "intercept_ledger":
		courier.park_at_garage()
	elif phase == "complete":
		courier.park_at_garage()
	phase_changed.emit(phase)
	if runtime and runtime.has_method("begin"):
		runtime.begin(MISSION_NUMBER)


func _phase_for_index(index: int) -> String:
	match index:
		0:
			return "photograph_route"
		1:
			return "tail_van"
		2:
			return "identify_stops"
		3:
			return "await_garage"
		_:
			return "complete"


func _apply_saved_interactions() -> void:
	var evidence: Dictionary = campaign.state.get("evidence", {})
	for node in get_tree().get_nodes_in_group("interactable"):
		var eid := str(node.get("evidence_id"))
		if not eid.is_empty() and evidence.has(eid):
			node.set("_used", true)
	var saved_objectives: Dictionary = campaign.state.missions.get(CAMPAIGN_ID, {}).get(
		"objectives", {}
	)
	for i in OBJECTIVE_KEYS.size():
		if bool(saved_objectives.get(OBJECTIVE_KEYS[i], {}).get("complete", false)):
			if not runtime.objectives.has(MISSION_NUMBER):
				runtime.begin(MISSION_NUMBER)
			runtime.complete_objective(MISSION_NUMBER, i)


func _process(delta: float) -> void:
	if phase != "tail_van" or not is_instance_valid(player) or not is_instance_valid(courier):
		return
	var distance := player.global_position.distance_to(courier.global_position)
	if distance >= _tail_distance_min and distance <= _tail_distance_max:
		_tail_seconds += delta
		_tail_seen = true
		_tail_lost_seconds = 0.0
		_tail_suspicion = maxf(0.0, _tail_suspicion - delta * 0.5)
	elif distance < _tail_distance_min:
		_tail_seconds = maxf(0.0, _tail_seconds - delta)
		_tail_suspicion += delta
		_tail_lost_seconds = 0.0
	else:
		_tail_seconds = maxf(0.0, _tail_seconds - delta * 1.5)
		_tail_lost_seconds += delta
	if _tail_lost_seconds >= 8.0 or _tail_suspicion >= 5.0:
		_recover_to_tail_checkpoint()
		return
	if _tail_seconds >= _tail_seconds_required:
		_complete_objective(1)


func _recover_to_tail_checkpoint() -> void:
	if not campaign.fail_and_recover(CAMPAIGN_ID, "collection vehicle lost in Ashfield lanes"):
		return
	recovery_count += 1
	_tail_seconds = 0.0
	_tail_lost_seconds = 0.0
	_tail_suspicion = 0.0
	_tail_seen = false
	courier.start_route()
	phase = "tail_van"
	phase_changed.emit(phase)


func on_world_event(key: String, payload: Dictionary = {}) -> void:
	match key:
		"m02_route_photo":
			if phase == "photograph_route":
				var eid := str(payload.get("evidence", ""))
				if _evidence_count(ROUTE_EVIDENCE) >= ROUTE_EVIDENCE.size():
					_complete_objective(0)
		"m02_collection_stop":
			if phase == "identify_stops":
				if _evidence_count(STOP_EVIDENCE) >= STOP_EVIDENCE.size():
					_complete_objective(2)
		"m02_ledger":
			if phase == "intercept_ledger":
				_open_ledger_decision()
		"talk_calloway":
			_on_calloway_contact()


func _on_calloway_contact() -> void:
	if bool(campaign.state.world_flags.get("m02_calloway_briefing_seen", false)):
		return
	campaign.set_world_flag("m02_calloway_briefing_seen", true)
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		# This line is the existing Calloway line authored for M01, repeated here as a continuity callback.
		(
			ui
			. say(
				"CALLOWAY",
				"Collection flat on Kesler Row. The ledger's not there, but the man who keeps it visits."
			)
		)
		return


func _evidence_count(ids: Array) -> int:
	var records: Dictionary = campaign.state.get("evidence", {})
	var count := 0
	for id in ids:
		if records.has(id):
			count += 1
	return count


func _on_courier_stop(stop_index: int) -> void:
	if phase == "tail_van" and stop_index >= 0 and _tail_seconds >= _tail_seconds_required:
		_complete_objective(1)
	elif phase == "await_garage" and stop_index == 2:
		phase = "intercept_ledger"
		campaign.set_checkpoint(CAMPAIGN_ID, phase)
		phase_changed.emit(phase)


func _complete_objective(index: int) -> void:
	if index < 0 or index >= OBJECTIVE_KEYS.size():
		return
	var key: String = OBJECTIVE_KEYS[index]
	var saved: Dictionary = campaign.state.missions.get(CAMPAIGN_ID, {}).get("objectives", {})
	if bool(saved.get(key, {}).get("complete", false)):
		return
	if not (
		campaign
		. set_mission_objective(
			CAMPAIGN_ID,
			key,
			true,
			{
				"mission_number": MISSION_NUMBER,
				"phase": phase,
				"result": "complete",
			}
		)
	):
		push_error("M02 could not persist objective %s" % key)
		return
	if runtime and runtime.has_method("complete_objective"):
		runtime.complete_objective(MISSION_NUMBER, index)
	campaign.set_checkpoint(CAMPAIGN_ID, _phase_for_index(index + 1))
	objective_done.emit(index)
	phase = _phase_for_index(index + 1)
	phase_changed.emit(phase)
	if phase == "tail_van":
		courier.start_route()
	elif phase == "await_garage":
		courier.start_route(2)
	elif phase == "intercept_ledger":
		courier.park_at_garage()


func _open_ledger_decision() -> void:
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		(
			ui
			. ask(
				"APPROACH",
				"How will Marcus intercept the paper ledger?",
				[
					{"id": "quiet_seizure", "text": "Seize it quietly — preserve the evidence"},
					{
						"id": "public_confrontation",
						"text": "Confront the collector in public — give Calloway leverage"
					},
				]
			)
		)
		return


func on_dialogue_choice(option: String) -> void:
	if phase != "intercept_ledger" or option not in ["quiet_seizure", "public_confrontation"]:
		return
	var effects := {
		"m02_ledger_seized_quietly": option == "quiet_seizure",
		"calloway_leverage_over_marcus": option == "public_confrontation",
	}
	if not campaign.commit_choice(CAMPAIGN_ID + ":ledger", option, effects):
		push_warning("M02 ledger decision was already committed")
		return
	if runtime and runtime.has_method("record_decision"):
		runtime.record_decision(MISSION_NUMBER, option)
	var records: Dictionary = campaign.state.get("evidence", {})
	if records.has("m02_paper_ledger"):
		_complete_objective(3)
		_finish_mission()


func _finish_mission() -> void:
	var result: Dictionary = runtime.finish(MISSION_NUMBER) if runtime else {"ok": false}
	if not bool(result.get("ok", false)):
		push_error("M02 mission runtime refused completion: %s" % str(result))
		return
	campaign.set_world_flag("m02_collection_route_known", true)
	campaign.set_world_flag("hanlon_lead_open", true)
	if not campaign.complete_mission(CAMPAIGN_ID):
		push_error("M02 campaign persistence refused completion")
		return
	phase = "complete"
	phase_changed.emit(phase)
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		ui.say("LEAD", "The route points to Hanlon, the field supervisor for Knuckles Dunne.")
		break
	mission_completed.emit()


func objective_count() -> int:
	return OBJECTIVE_KEYS.size()


func objective_label(index: int) -> String:
	var list: Array = runtime.objectives_for(MISSION_NUMBER) if runtime else []
	if index < 0 or index >= list.size():
		return ""
	return str(list[index])


func objective_is_done(index: int) -> bool:
	if index < 0 or index >= OBJECTIVE_KEYS.size() or campaign == null:
		return false
	var status: Dictionary = campaign.state.missions.get(CAMPAIGN_ID, {}).get("objectives", {})
	return bool(status.get(OBJECTIVE_KEYS[index], {}).get("complete", false))


func mission_title() -> String:
	return "MISSION 02  ·  THE COLLECTION ROUTE"
