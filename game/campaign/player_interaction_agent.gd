extends Node
## Proximity interaction router. The active target, UI prompt and mission event
## all come from the same world object, avoiding stale contextual buttons.

signal focus_changed(target: InteractionTarget)
signal interaction_performed(target: InteractionTarget, succeeded: bool)

@export var actor: Node3D
@export var sensor: Area3D
@export var prompt_label: Label
@export var touch_interaction_button: Button
@export var mission_runtime: MissionRuntime
@export_range(0.03, 0.5, 0.01) var selection_interval := 0.12

var _targets: Array[InteractionTarget] = []
var _focused: InteractionTarget
var _selection_elapsed := 0.0


func _ready() -> void:
	if mission_runtime == null and get_tree().root.has_node("MissionRuntimeService"):
		mission_runtime = get_tree().root.get_node("MissionRuntimeService") as MissionRuntime
	if actor == null:
		actor = get_parent() as Node3D
	if sensor != null:
		sensor.area_entered.connect(_on_area_entered)
		sensor.area_exited.connect(_on_area_exited)
	if touch_interaction_button != null:
		touch_interaction_button.pressed.connect(try_interact)
	_update_prompt()


func _process(delta: float) -> void:
	_selection_elapsed += delta
	if _selection_elapsed < selection_interval:
		return
	_selection_elapsed = 0.0
	_refresh_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and event.physical_keycode == KEY_E
	):
		if try_interact():
			get_viewport().set_input_as_handled()


func try_interact() -> bool:
	if not is_instance_valid(_focused) or actor == null:
		return false
	var target := _focused
	if not target.can_interact(actor):
		return false
	var payload := target.event_payload.duplicate(true)
	if not target.evidence_record.is_empty():
		payload["evidence_record"] = target.evidence_record.duplicate(true)
	if target.event_type == "collect_evidence":
		if not is_instance_valid(mission_runtime) or not mission_runtime.active:
			return false
		payload["evidence_id"] = target.objective_target()
		if not mission_runtime.report_interaction(
			target.interaction_id, target.event_type, target.objective_target(), payload
		):
			return false
	var succeeded := target.interact(actor)
	if succeeded:
		target.consume()
		if is_instance_valid(mission_runtime) and target.event_type != "collect_evidence":
			mission_runtime.report_interaction(
				target.interaction_id, target.event_type, target.objective_target(), payload
			)
	interaction_performed.emit(target, succeeded)
	return succeeded


func _on_area_entered(area: Area3D) -> void:
	if area is InteractionTarget and not _targets.has(area):
		_targets.append(area)
		_refresh_focus()


func _on_area_exited(area: Area3D) -> void:
	if area is InteractionTarget:
		_targets.erase(area)
		if _focused == area:
			_set_focus(null)
		_refresh_focus()


func _refresh_focus() -> void:
	var nearest: InteractionTarget
	var best_distance := INF
	for candidate in _targets:
		if (
			not is_instance_valid(candidate)
			or not candidate.is_inside_tree()
			or not candidate.enabled
		):
			continue
		if actor != null and not candidate.can_interact(actor):
			continue
		var distance_squared := (
			actor.global_position.distance_squared_to(candidate.global_position)
			if actor != null
			else 0.0
		)
		if distance_squared < best_distance:
			best_distance = distance_squared
			nearest = candidate
	_set_focus(nearest)


func _set_focus(target: InteractionTarget) -> void:
	if _focused == target:
		return
	_focused = target
	_update_prompt()
	focus_changed.emit(_focused)


func _update_prompt() -> void:
	if prompt_label == null:
		return
	prompt_label.visible = is_instance_valid(_focused)
	if is_instance_valid(_focused):
		prompt_label.text = "E · TAP  |  " + _focused.prompt
