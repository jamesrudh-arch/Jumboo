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
## Name of the world event the mission controller listens for. This is what lets an object in the scene
## drive mission logic without the mission knowing which object fired.
@export var world_event: String = ""
@export var once_only: bool = true
## Optional phase gate keeps later mission objects from being consumed before their objective opens.
@export var required_phase: String = ""
## Persistent campaign mission key used when this object writes evidence.
@export var campaign_mission_id: String = "M01_THE_EMPTY_ROOM"

signal investigated(by: Node)

var _used := false
## Stable per-object identity used for repeatable interactables, so the mission can count DISTINCT sources
## instead of presses. Without it, one footprint pressed twice satisfied a three-print objective.
var _interact_id := 0
var runtime = null
var _result_count := 0


func _ready() -> void:
	add_to_group("interactable")
	if _interact_id == 0:
		_interact_id = int(abs(get_instance_id()) % 100000)


func can_interact() -> bool:
	if not required_phase.is_empty():
		for mission in get_tree().get_nodes_in_group("mission_controller"):
			if str(mission.get("phase")) != required_phase:
				return false
	if once_only:
		return not _used
	# A repeatable object (a footprint to trace) stays usable, but only counts once toward its objective
	# so the player cannot stand still and farm progress.
	return _result_count < 1 or not once_only


func interact(by: Node) -> Dictionary:
	if not can_interact():
		return {"ok": false, "why": "already_used"}
	_used = true
	_result_count = int(_result_count) + 1
	var result := {"ok": true, "evidence": evidence_id, "objective": objective_index}

	if runtime == null:
		runtime = _find_runtime()
	if runtime:
		# NOTE: the mission controller owns objective completion, because several objects can feed one
		# objective (four search items, three footprint traces). Completing the objective here would mark
		# it done on the first interaction and make the others pointless.
		if reveals_flag != "":
			runtime.flags[reveals_flag] = true
	_record_campaign_evidence()
	_notify_mission()

	emit_signal("investigated", by)
	_visual_feedback()
	return result


func _notify_mission() -> void:
	if world_event == "":
		return
	# A repeatable object only reports its first interaction, because its objective counts distinct traces,
	# not repeated presses on the same one.
	if not once_only and _result_count > 1:
		return
	# Repeatable objects report a source-scoped key so the mission can count distinct objects. The exported
	# `world_event` is never mutated: the mission counts how many objects carry it at startup, and rewriting
	# it here silently drove that count to zero (which made the footprint objective complete instantly).
	var key: String = world_event
	if not once_only:
		key = "%s:%d" % [world_event, int(_interact_id)]
	for n in get_tree().get_nodes_in_group("mission_controller"):
		if n.has_method("on_world_event"):
			n.on_world_event(key, {"evidence": evidence_id, "target": name, "source_id": _interact_id})
		return


func _record_campaign_evidence() -> void:
	if evidence_id.is_empty():
		return
	var campaign = get_node_or_null("/root/CampaignState")
	if campaign == null:
		return
	campaign.record_evidence(
		evidence_id,
		{
			"mission_id": campaign_mission_id,
			"object_id": name,
			"event_key": world_event,
			"prompt": prompt_text,
			"revealed_flag": reveals_flag,
		}
	)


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
