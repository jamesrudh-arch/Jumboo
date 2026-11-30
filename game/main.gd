extends Node3D

## Emitted when the opening sequence is over and control should move to gameplay.
signal call_completed

# The previous unapproved gameplay prototype was removed. The opening now
# connects to a provisional call; its establishing shot is a placeholder.
var shot: Node3D
var call_scene: Node3D
# Test overrides are set before this node enters the scene tree.
var studio_duration := 3.7
var title_duration := 4.0
var establishing_duration := 30.0
# Set by a capture harness; the opening prints its engine clock so frames can be
# paired with the moment they show. Off in play.
var capture_clock := false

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
	# The command line reaches a game because it is passed straight through to Godot's
	# own arguments; play never passes it.
	# A capture harness stages this marker; a shipped build never has it. Command-line
	# flags cannot be used because the hosting shim builds the engine's own argv.
	if FileAccess.file_exists("res://.capture"):
		capture_clock = true
	shot.capture_clock = capture_clock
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
		# The call emits `call_completed` when the conversation animation ends.
		# Nothing listened to it, so the opening ran out into a held black frame
		# with no way forward: the one thing a cold open must never do is stop.
		# The hand-off is explicit and single-shot rather than a polled flag, so a
		# scene that fails to emit is visibly stuck instead of silently looping.
		if not call_scene.call_completed.is_connected(_on_call_completed):
			call_scene.call_completed.connect(_on_call_completed, CONNECT_ONE_SHOT)
		add_child(call_scene)


# The opening is over. What the player must get next is playable, not a title
# card, so this hands straight to the street.
#
# The swap is done here rather than by a scene change because the opening owns
# the camera and the environment it created; leaving them in the tree would stack
# two environments and two lights over the street.
func _on_call_completed() -> void:
	call_completed.emit()
	if is_instance_valid(call_scene):
		remove_child(call_scene)
		call_scene.queue_free()
	call_scene = null
	var street := preload("res://street_scene.gd").new()
	street.name = "CinderCityStreet"
	add_child(street)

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
	label.text = "IDENTITY COULD NOT START\n" + message + "\nPlease reopen the project and allow imports to finish."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(label)
