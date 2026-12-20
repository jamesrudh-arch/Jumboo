class_name InteractionTarget
extends Area3D
## Reusable world interaction contract for evidence, doors, devices, vehicles,
## NPC conversation and mission-specific mechanisms.

signal interacted(actor: Node, interaction_id: String)

@export var interaction_id := ""
@export var prompt := "Interact"
@export var event_type := "interact"
@export var event_target := ""
@export var one_shot := false
@export var enabled := true
@export var evidence_record: Dictionary = {}
@export var event_payload: Dictionary = {}

var _consumed := false


func can_interact(_actor: Node) -> bool:
	return enabled and not _consumed


func interact(actor: Node) -> bool:
	if not can_interact(actor):
		return false
	if interaction_id.is_empty():
		push_warning("Interaction target has no stable interaction_id: %s" % get_path())
		return false
	interacted.emit(actor, interaction_id)
	return true


func consume() -> void:
	if one_shot:
		_consumed = true


func objective_target() -> String:
	return event_target if not event_target.is_empty() else interaction_id
