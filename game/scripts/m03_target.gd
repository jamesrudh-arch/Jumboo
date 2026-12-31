extends Node3D
## Stable, mission-authored interaction source for M03. Each target owns a durable source ID and event ID;
## the controller validates objective order and records event IDs idempotently.

@export var target_key: String = ""
@export var prompt_text: String = "Inspect"
@export var source_entity_id: String = ""
@export var event_id: String = ""
@export var interact_range: float = 2.4

var mission: Node


func _ready() -> void:
	add_to_group("interactable")
	if source_entity_id.is_empty():
		source_entity_id = "M03_SOURCE_" + target_key.to_upper()
	if event_id.is_empty():
		event_id = "M03_EVENT_" + target_key.to_upper()


func can_interact() -> bool:
	return is_instance_valid(mission) and mission.can_interact_target(target_key)


func interact(by: Node) -> Dictionary:
	if not can_interact():
		return {"ok": false, "why": "mission_gate"}
	return mission.handle_target_event(target_key, source_entity_id, event_id, by)
