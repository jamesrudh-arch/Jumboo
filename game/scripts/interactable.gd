extends Node3D
## A piece of the world the player can investigate.
##
## V10's mission dossiers are built out of investigate-and-collect verbs: "search the warehouse and yard",
## "inspect the mark", "photograph the route", "intercept a paper ledger". Each of those is a world object
## that answers to a prompt. This node is that object, and it reports into the mission runtime so that
## investigating something actually advances an objective instead of only printing a line.

@export var prompt_text: String = "Inspect"
@export var mission_number: int = 1
@export var objective_index: int = 0
## Optional: a fact this object reveals, stored as a persistent flag.
@export var reveals_flag: String = ""
@export var evidence_id: String = ""
@export var once_only: bool = true

signal investigated(by: Node)

var _used := false
var runtime = null


func _ready() -> void:
	add_to_group("interactable")


func can_interact() -> bool:
	return not (_used and once_only)


func interact(by: Node) -> Dictionary:
	if not can_interact():
		return {"ok": false, "why": "already_used"}
	_used = true
	var result := {"ok": true, "evidence": evidence_id, "objective": objective_index}

	if runtime == null:
		runtime = _find_runtime()
	if runtime:
		if objective_index >= 0:
			runtime.complete_objective(mission_number, objective_index)
		if reveals_flag != "":
			runtime.flags[reveals_flag] = true

	emit_signal("investigated", by)
	_visual_feedback()
	return result


func _find_runtime() -> Node:
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		return n
	return null


## Investigating something should be visible, not just internal state. Emissive lift plus a small scale
## pop, both reverted, so a searched object reads as searched.
func _visual_feedback() -> void:
	var meshes: Array = find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		if m.material_override == null and m.mesh != null and m.mesh.get_surface_count() > 0:
			var mat = m.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				var dup: StandardMaterial3D = mat.duplicate()
				dup.emission_enabled = true
				dup.emission = Color(0.35, 0.75, 0.95)
				dup.emission_energy_multiplier = 0.45
				m.material_override = dup
	var tw := create_tween()
	tw.tween_property(self, "scale", scale * 1.06, 0.08)
	tw.tween_property(self, "scale", scale / 1.06, 0.12)
