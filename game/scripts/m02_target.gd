extends Node3D
## Reusable world-facing interaction point used by the authored M02 route, stop and evidence objects.

@export var target_key := ""
@export var prompt_text := "Inspect"
@export var interact_range := 2.45


func _ready() -> void:
	add_to_group("interactable")


func can_interact() -> bool:
	for mission in get_tree().get_nodes_in_group("mission_controller"):
		if mission.has_method("can_interact_target"):
			return bool(mission.can_interact_target(target_key))
	return false


func interact(by: Node) -> Dictionary:
	if not can_interact():
		return {"ok": false, "why": "not_available"}
	for mission in get_tree().get_nodes_in_group("mission_controller"):
		if mission.has_method("on_m02_target"):
			return mission.on_m02_target(target_key, by)
	return {"ok": false, "why": "mission_missing"}
