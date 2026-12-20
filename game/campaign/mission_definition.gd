class_name MissionDefinition
extends Resource
## Authoring contract for a playable mission. Each objective is an event/target
## predicate consumed by MissionRuntime; this class contains no campaign plot.

@export var mission_id := ""
@export var prerequisite_ids: Array[String] = []
@export var objectives: Array[Dictionary] = []
@export var choices: Dictionary = {}
@export var retry_policy := "checkpoint"


func to_runtime_contract() -> Dictionary:
	return {
		"id": mission_id,
		"prerequisites": prerequisite_ids.duplicate(),
		"objectives": objectives.duplicate(true),
		"choices": choices.duplicate(true),
		"retry_policy": retry_policy,
	}
