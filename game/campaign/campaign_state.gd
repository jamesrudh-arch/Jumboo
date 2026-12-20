extends Node
## Versioned campaign, mission, evidence and knowledge state. Narrative definitions
## are data-driven and intentionally kept out of this reusable persistence layer.

signal state_changed
signal mission_changed(mission_id: String, mission_state: Dictionary)

const SAVE_VERSION := 1
const SAVE_PATH := "user://cinder_campaign.json"
const TEMP_PATH := "user://cinder_campaign.json.tmp"
const BACKUP_PATH := "user://cinder_campaign.json.bak"

var state: Dictionary = {}
var save_path := SAVE_PATH
var temp_path := TEMP_PATH
var backup_path := BACKUP_PATH


func _ready() -> void:
	state = _fresh_state()
	load_game()


func _fresh_state() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"campaign": {"active_mission": "", "completed_missions": [], "failed_missions": []},
		"missions": {},
		"evidence": {},
		"knowledge": {},
		"relationships": {},
		"world_flags": {},
		"choices": {},
		"event_ids": [],
	}


func reset_fresh() -> void:
	state = _fresh_state()
	state_changed.emit()


func begin_mission(
	mission_id: String, prerequisites: Array[String] = [], required_objectives: Array[String] = []
) -> bool:
	if mission_id.strip_edges().is_empty():
		return false
	if not str(state.campaign.get("active_mission", "")).is_empty():
		return false
	for prerequisite in prerequisites:
		if not state.campaign.completed_missions.has(prerequisite):
			return false
	var existing: Dictionary = state.missions.get(mission_id, {})
	if str(existing.get("status", "")) == "complete":
		return false
	var mission := existing.duplicate(true)
	mission["status"] = "active"
	mission["checkpoint"] = mission.get("checkpoint", "start")
	mission["objectives"] = mission.get("objectives", {})
	mission["checkpoint_objectives"] = mission.get("objectives", {}).duplicate(true)
	mission["checkpoint_campaign_state"] = _campaign_effect_snapshot()
	mission["required_objectives"] = required_objectives.duplicate()
	mission["updated_unix"] = int(Time.get_unix_time_from_system())
	state.missions[mission_id] = mission
	state.campaign.active_mission = mission_id
	mission_changed.emit(mission_id, mission.duplicate(true))
	state_changed.emit()
	return save_game()


func set_mission_objective(
	mission_id: String, objective_id: String, completed: bool, result: Dictionary = {}
) -> bool:
	if objective_id.is_empty() or not state.missions.has(mission_id):
		return false
	var mission: Dictionary = state.missions[mission_id]
	if mission.get("status") != "active":
		return false
	var objectives: Dictionary = mission.get("objectives", {}).duplicate(true)
	var objective_result := result.duplicate(true)
	objective_result["complete"] = completed
	objectives[objective_id] = objective_result
	mission["objectives"] = objectives
	state.missions[mission_id] = mission
	mission_changed.emit(mission_id, mission.duplicate(true))
	state_changed.emit()
	return save_game()


func set_checkpoint(mission_id: String, checkpoint_id: String) -> bool:
	if checkpoint_id.is_empty() or not state.missions.has(mission_id):
		return false
	var mission: Dictionary = state.missions[mission_id]
	if mission.get("status") != "active":
		return false
	mission["checkpoint"] = checkpoint_id
	mission["checkpoint_objectives"] = mission.get("objectives", {}).duplicate(true)
	mission["checkpoint_campaign_state"] = _campaign_effect_snapshot()
	state.missions[mission_id] = mission
	state_changed.emit()
	return save_game()


func fail_and_recover(mission_id: String, reason: String) -> bool:
	if not state.missions.has(mission_id):
		return false
	var mission: Dictionary = state.missions[mission_id]
	if mission.get("status") != "active":
		return false
	mission["status"] = "active"
	mission["last_failure"] = reason
	mission["failure_count"] = int(mission.get("failure_count", 0)) + 1
	mission["objectives"] = mission.get("checkpoint_objectives", {}).duplicate(true)
	_restore_campaign_effect_snapshot(mission.get("checkpoint_campaign_state", {}))
	state.campaign.active_mission = mission_id
	state.missions[mission_id] = mission
	mission_changed.emit(mission_id, mission.duplicate(true))
	state_changed.emit()
	return save_game()


func complete_mission(mission_id: String) -> bool:
	if not state.missions.has(mission_id):
		return false
	var mission: Dictionary = state.missions[mission_id]
	if mission.get("status") != "active":
		return false
	var objective_state: Dictionary = mission.get("objectives", {})
	for objective_id in mission.get("required_objectives", []):
		if not bool(objective_state.get(objective_id, {}).get("complete", false)):
			return false
	mission["status"] = "complete"
	mission["completed_unix"] = int(Time.get_unix_time_from_system())
	state.missions[mission_id] = mission
	if not state.campaign.completed_missions.has(mission_id):
		state.campaign.completed_missions.append(mission_id)
	state.campaign.active_mission = ""
	mission_changed.emit(mission_id, mission.duplicate(true))
	state_changed.emit()
	return save_game()


func record_evidence(evidence_id: String, record: Dictionary) -> bool:
	if evidence_id.is_empty() or state.evidence.has(evidence_id):
		return false
	var item := record.duplicate(true)
	item["evidence_id"] = evidence_id
	item["acquired_unix"] = int(Time.get_unix_time_from_system())
	item["recipients"] = []
	state.evidence[evidence_id] = item
	state_changed.emit()
	return save_game()


func transfer_knowledge(
	event_id: String, recipient_id: String, evidence_ids: Array[String], facts: Array[String]
) -> bool:
	if event_id.is_empty() or recipient_id.is_empty() or state.event_ids.has(event_id):
		return false
	for evidence_id in evidence_ids:
		if not state.evidence.has(evidence_id):
			return false
	for fact in facts:
		if fact.is_empty():
			return false
	var event := {
		"event_id": event_id,
		"recipient_id": recipient_id,
		"evidence_ids": evidence_ids.duplicate(),
		"facts": facts.duplicate(),
		"transferred_unix": int(Time.get_unix_time_from_system()),
	}
	var recipient_events: Array = state.knowledge.get(recipient_id, [])
	recipient_events.append(event)
	state.knowledge[recipient_id] = recipient_events
	for evidence_id in evidence_ids:
		var evidence: Dictionary = state.evidence[evidence_id]
		var recipients: Array = evidence.get("recipients", [])
		if not recipients.has(recipient_id):
			recipients.append(recipient_id)
		evidence["recipients"] = recipients
		state.evidence[evidence_id] = evidence
	state.event_ids.append(event_id)
	state_changed.emit()
	return save_game()


func knows_fact(person_id: String, fact: String) -> bool:
	for event in state.knowledge.get(person_id, []):
		if event.get("facts", []).has(fact):
			return true
	return false


func commit_choice(choice_id: String, option_id: String, effects: Dictionary = {}) -> bool:
	if choice_id.is_empty() or option_id.is_empty() or state.choices.has(choice_id):
		return false
	var choice := {"option_id": option_id, "committed_unix": int(Time.get_unix_time_from_system())}
	state.choices[choice_id] = choice
	for key in effects:
		state.world_flags[str(key)] = effects[key]
	state_changed.emit()
	return save_game()


func set_relationship(person_id: String, relationship: int) -> void:
	if person_id.is_empty():
		return
	state.relationships[person_id] = clampi(relationship, -100, 100)
	state_changed.emit()
	save_game()


func set_world_flag(flag_id: String, value: Variant) -> void:
	if flag_id.is_empty():
		return
	state.world_flags[flag_id] = value
	state_changed.emit()
	save_game()


func _campaign_effect_snapshot() -> Dictionary:
	return {
		"evidence": state.evidence.duplicate(true),
		"knowledge": state.knowledge.duplicate(true),
		"relationships": state.relationships.duplicate(true),
		"world_flags": state.world_flags.duplicate(true),
		"choices": state.choices.duplicate(true),
		"event_ids": state.event_ids.duplicate(true),
	}


func _restore_campaign_effect_snapshot(snapshot: Dictionary) -> void:
	for key in ["evidence", "knowledge", "relationships", "world_flags", "choices", "event_ids"]:
		if snapshot.has(key):
			state[key] = snapshot[key].duplicate(true)


func save_game() -> bool:
	if not _is_valid_state(state):
		push_error("Campaign save rejected: invalid in-memory state")
		return false
	if not _write_verified_temp():
		return false
	return _commit_temp_save()


func _write_verified_temp() -> bool:
	var temp := FileAccess.open(temp_path, FileAccess.WRITE)
	if temp == null:
		push_error(
			(
				"Campaign save could not open temporary file: %s"
				% error_string(FileAccess.get_open_error())
			)
		)
		return false
	temp.store_string(JSON.stringify(state, "\t"))
	temp.flush()
	var write_error := temp.get_error()
	temp.close()
	if write_error != OK:
		return false
	var verify := FileAccess.open(temp_path, FileAccess.READ)
	if verify == null:
		return false
	var parsed: Variant = _parse_json(verify.get_as_text())
	verify.close()
	return _is_valid_state(parsed)


func _commit_temp_save() -> bool:
	var save_abs := ProjectSettings.globalize_path(save_path)
	var temp_abs := ProjectSettings.globalize_path(temp_path)
	var backup_abs := ProjectSettings.globalize_path(backup_path)
	if FileAccess.file_exists(save_path):
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_abs)
		if DirAccess.rename_absolute(save_abs, backup_abs) != OK:
			return false
	if DirAccess.rename_absolute(temp_abs, save_abs) == OK:
		return true
	if FileAccess.file_exists(backup_path):
		DirAccess.rename_absolute(backup_abs, save_abs)
	return false


func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var file := FileAccess.open(save_path, FileAccess.READ)
	if file == null:
		return _recover_backup()
	var parsed: Variant = _parse_json(file.get_as_text())
	file.close()
	if parsed is Dictionary and int(parsed.get("version", -1)) != SAVE_VERSION:
		return _recover_backup()
	if not _is_valid_state(parsed):
		return _recover_backup()
	state = parsed
	state_changed.emit()
	return true


func load_snapshot_text(text: String) -> bool:
	var parsed: Variant = _parse_json(text)
	if not _is_valid_state(parsed):
		return false
	state = parsed
	state_changed.emit()
	return true


func _recover_backup() -> bool:
	if not FileAccess.file_exists(backup_path):
		state = _fresh_state()
		return false
	var backup := FileAccess.open(backup_path, FileAccess.READ)
	if backup == null:
		state = _fresh_state()
		return false
	var parsed: Variant = _parse_json(backup.get_as_text())
	backup.close()
	if not _is_valid_state(parsed):
		state = _fresh_state()
		return false
	state = parsed
	return true


func _parse_json(text: String) -> Variant:
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return null
	return parser.data


func _is_valid_state(candidate: Variant) -> bool:
	if not candidate is Dictionary:
		return false
	if int(candidate.get("version", -1)) != SAVE_VERSION:
		return false
	for required in [
		"campaign",
		"missions",
		"evidence",
		"knowledge",
		"relationships",
		"world_flags",
		"choices",
		"event_ids"
	]:
		if (
			not candidate.has(required)
			or not candidate[required] is Dictionary and required != "event_ids"
		):
			return false
	if (
		not candidate.campaign is Dictionary
		or not candidate.campaign.has("active_mission")
		or not candidate.campaign.has("completed_missions")
	):
		return false
	if not candidate.event_ids is Array or not candidate.campaign.completed_missions is Array:
		return false
	return true
