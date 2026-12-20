class_name MissionRuntime
extends Node
## Shared mission state machine. Scenes supply objectives and interactable IDs;
## this runtime owns progression, recovery, consequence commits and save hooks.

signal mission_started(mission_id: String)
signal objective_updated(mission_id: String, objective_id: String, complete: bool)
signal mission_failed(mission_id: String, reason: String, recovered_checkpoint: String)
signal mission_completed(mission_id: String)
signal choice_committed(mission_id: String, choice_id: String, option_id: String)

var campaign_state: Node
var definition: Dictionary = {}
var mission_id := ""
var active := false


func _ready() -> void:
	if campaign_state == null and get_tree().root.has_node("CampaignState"):
		campaign_state = get_tree().root.get_node("CampaignState")


func start_definition(mission_definition: MissionDefinition) -> bool:
	if mission_definition == null:
		return false
	return start(mission_definition.to_runtime_contract())


func start(mission_definition: Dictionary) -> bool:
	if not _validate_definition(mission_definition):
		return false
	if not is_instance_valid(campaign_state):
		return false
	definition = mission_definition.duplicate(true)
	mission_id = str(definition.id)
	var prerequisites: Array[String] = []
	for prerequisite in definition.get("prerequisites", []):
		prerequisites.append(str(prerequisite))
	var required_objectives: Array[String] = []
	for objective in definition.get("objectives", []):
		if bool(objective.get("required", true)):
			required_objectives.append(str(objective.id))
	if not campaign_state.begin_mission(mission_id, prerequisites, required_objectives):
		return false
	active = true
	mission_started.emit(mission_id)
	return true


func resume(mission_definition: Dictionary) -> bool:
	if not _validate_definition(mission_definition) or not is_instance_valid(campaign_state):
		return false
	mission_id = str(mission_definition.id)
	var stored: Dictionary = campaign_state.state.missions.get(mission_id, {})
	if stored.get("status") != "active":
		return false
	definition = mission_definition.duplicate(true)
	active = true
	return true


func report_event(event_type: String, target_id: String, payload: Dictionary = {}) -> Array[String]:
	var completed_ids: Array[String] = []
	if not active or event_type.is_empty():
		return completed_ids
	for objective in definition.get("objectives", []):
		var objective_id := str(objective.get("id", ""))
		if objective_id.is_empty():
			continue
		var previous: Dictionary = (
			campaign_state.state.missions[mission_id].get("objectives", {}).get(objective_id, {})
		)
		if bool(previous.get("complete", false)):
			continue
		if str(objective.get("event", "")) != event_type:
			continue
		var expected_target := str(objective.get("target", ""))
		if not expected_target.is_empty() and expected_target != target_id:
			continue
		var objective_result := payload.duplicate(true)
		objective_result["event"] = event_type
		objective_result["target"] = target_id
		if campaign_state.set_mission_objective(mission_id, objective_id, true, objective_result):
			completed_ids.append(objective_id)
			objective_updated.emit(mission_id, objective_id, true)
	return completed_ids


func report_interaction(
	interaction_id: String, event_type: String, event_target: String, payload: Dictionary = {}
) -> bool:
	if not active or interaction_id.is_empty():
		return false
	var interaction_payload := payload.duplicate(true)
	if event_type == "collect_evidence":
		var evidence_id := str(interaction_payload.get("evidence_id", event_target))
		var record: Dictionary = interaction_payload.get("evidence_record", {})
		if evidence_id.is_empty() or record.is_empty():
			return false
		if not campaign_state.record_evidence(evidence_id, record):
			if not campaign_state.state.evidence.has(evidence_id):
				return false
	return not report_event(event_type, event_target, interaction_payload).is_empty()


func set_checkpoint(checkpoint_id: String) -> bool:
	if not active:
		return false
	return campaign_state.set_checkpoint(mission_id, checkpoint_id)


func fail_and_recover(reason: String) -> bool:
	if not active or not campaign_state.fail_and_recover(mission_id, reason):
		return false
	var mission: Dictionary = campaign_state.state.missions[mission_id]
	mission_failed.emit(mission_id, reason, str(mission.get("checkpoint", "start")))
	return true


func commit_choice(choice_id: String, option_id: String, effects: Dictionary = {}) -> bool:
	if not active or choice_id.is_empty() or option_id.is_empty():
		return false
	var allowed: Dictionary = definition.get("choices", {})
	if not allowed.has(choice_id) or not allowed[choice_id].has(option_id):
		return false
	if not campaign_state.commit_choice(mission_id + ":" + choice_id, option_id, effects):
		return false
	choice_committed.emit(mission_id, choice_id, option_id)
	return true


func complete() -> bool:
	if not active or not is_instance_valid(campaign_state):
		return false
	for objective in definition.get("objectives", []):
		if not bool(objective.get("required", true)):
			continue
		var objective_id := str(objective.id)
		var saved: Dictionary = campaign_state.state.missions[mission_id].get("objectives", {}).get(
			objective_id, {}
		)
		if not bool(saved.get("complete", false)):
			return false
	if not campaign_state.complete_mission(mission_id):
		return false
	active = false
	mission_completed.emit(mission_id)
	return true


func is_objective_complete(objective_id: String) -> bool:
	if not active or not campaign_state.state.missions.has(mission_id):
		return false
	var objectives: Dictionary = campaign_state.state.missions[mission_id].get("objectives", {})
	return bool(objectives.get(objective_id, {}).get("complete", false))


func _validate_definition(candidate: Dictionary) -> bool:
	if str(candidate.get("id", "")).strip_edges().is_empty():
		return false
	if not candidate.get("objectives", []) is Array:
		return false
	if not candidate.get("prerequisites", []) is Array:
		return false
	if not candidate.get("choices", {}) is Dictionary:
		return false
	return (
		_validate_choice_contract(candidate.get("choices", {}))
		and _validate_objective_contract(candidate.get("objectives", []))
	)


func _validate_choice_contract(choices: Dictionary) -> bool:
	for choice_id in choices:
		var options: Variant = choices[choice_id]
		if str(choice_id).is_empty() or not options is Array or options.is_empty():
			return false
		var unique_options := {}
		for option_id in options:
			if str(option_id).is_empty() or unique_options.has(str(option_id)):
				return false
			unique_options[str(option_id)] = true
	return true


func _validate_objective_contract(objectives: Array) -> bool:
	var seen := {}
	for objective in objectives:
		if not objective is Dictionary:
			return false
		var objective_id := str(objective.get("id", ""))
		if objective_id.is_empty() or seen.has(objective_id):
			return false
		if bool(objective.get("required", true)) and str(objective.get("event", "")).is_empty():
			return false
		seen[objective_id] = true
	return true
