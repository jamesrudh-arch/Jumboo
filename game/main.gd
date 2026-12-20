extends Node3D

# The previous unapproved gameplay prototype was removed. The opening now
# connects to a provisional call; its establishing shot is a placeholder.
var shot: Node3D
var call_scene: Node3D
var gameplay_checkpoint_override := ""
var _m01_scene: Node
var _m02_transition_pending := false
# Test overrides are set before this node enters the scene tree.
var studio_duration := 3.7
var title_duration := 4.0
var establishing_duration := 30.0


func _ready() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("10171d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("8b9b9b")
	environment.ambient_light_energy = 0.7
	world.environment = environment
	add_child(world)
	shot = preload("res://studio_intro_3d.gd").new()
	add_child(shot)
	if shot.load_error != "":
		_show_load_error(shot.load_error)
		return
	await get_tree().create_timer(studio_duration, false).timeout
	if is_instance_valid(shot):
		shot.reveal_title()
	await get_tree().create_timer(title_duration, false).timeout
	if is_instance_valid(shot):
		remove_child(shot)
		shot.queue_free()
		remove_child(world)
		world.queue_free()
		call_scene = preload("res://provisional_call.tscn").instantiate()
		call_scene.establishing_duration = establishing_duration
		call_scene.call_completed.connect(_on_opening_call_completed, CONNECT_ONE_SHOT)
		add_child(call_scene)


func _on_opening_call_completed() -> void:
	if not is_instance_valid(call_scene):
		return
	call_scene.queue_free()
	var campaign = get_node_or_null("/root/CampaignState")
	var completed: Array = campaign.state.campaign.get("completed_missions", []) if campaign else []
	if completed.has("M01_THE_EMPTY_ROOM"):
		var next_scene: PackedScene = load("res://scenes/ashfield_m02.tscn")
		if next_scene == null:
			_show_load_error("Could not load playable Ashfield M02: The Collection Route")
			return
		var next_instance := next_scene.instantiate()
		next_instance.name = "AshfieldM02"
		if not gameplay_checkpoint_override.is_empty():
			next_instance.campaign_checkpoint_override = (
				gameplay_checkpoint_override.get_basename() + "_m02.json"
			)
		add_child(next_instance)
		return
	var gameplay: PackedScene = load("res://scenes/ashfield.tscn")
	if gameplay == null:
		_show_load_error("Could not load the recovered Ashfield M01 gameplay scene")
		return
	_m01_scene = gameplay.instantiate()
	if not gameplay_checkpoint_override.is_empty():
		_m01_scene.get_node("Mission").checkpoint_path = gameplay_checkpoint_override
	_m01_scene.get_node("Mission").phase_changed.connect(_on_m01_phase_changed)
	add_child(_m01_scene)


func _on_m01_phase_changed(new_phase: String) -> void:
	if new_phase == "complete" and not _m02_transition_pending:
		_m02_transition_pending = true
		call_deferred("_transition_to_m02")


func _transition_to_m02() -> void:
	# Remove M01 synchronously before M02 enters the tree. queue_free() leaves M01's player,
	# HUD, mission controller and interactables in their groups until the end of the frame; M02's
	# HUD can otherwise bind to the stale M01 player, and phase-gated M02 interactions can see
	# the completed M01 mission controller. This is a scene ownership transition, not a visual fade.
	if is_instance_valid(_m01_scene):
		var completed_m01 := _m01_scene
		_m01_scene = null
		remove_child(completed_m01)
		completed_m01.free()
	var next_scene: PackedScene = load("res://scenes/ashfield_m02.tscn")
	if next_scene == null:
		_show_load_error("Could not load playable Ashfield M02: The Collection Route")
		return
	var instance := next_scene.instantiate()
	instance.name = "AshfieldM02"
	if not gameplay_checkpoint_override.is_empty():
		instance.campaign_checkpoint_override = (
			gameplay_checkpoint_override.get_basename() + "_m02.json"
		)
	add_child(instance)


# Error-only diagnostics, not a replacement for the approved 3D identity.
func _show_load_error(message: String) -> void:
	push_error(message)
	var layer := CanvasLayer.new()
	add_child(layer)
	var background := ColorRect.new()
	background.color = Color("10171d")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(background)
	var label := Label.new()
	label.text = (
		"IDENTITY COULD NOT START\n"
		+ message
		+ "\nPlease reopen the project and allow imports to finish."
	)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(label)
