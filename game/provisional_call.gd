extends Node3D

const BrandGeometry := preload("res://brand_geometry.gd")
## Provisional call and placeholder establishing shot. The two animated
## models have a known cut; the proper preceding story cinematic is unfinished.
signal call_completed

const PICKUP_PATH := "res://assets/intro/provisional_pickup.glb"
const TALK_PATH := "res://assets/intro/provisional_conversation.glb"
const VOICE_PATH := "res://assets/intro/first_call_preview.wav"
const RING_PATH := "res://assets/intro/incoming_ring.wav"
const CAPTION_DATA := preload("res://call_caption_data.gd")
const CALL_SECONDS := 23.0
const RING_SECONDS := 3.0
# The baked phone starts lifting shortly after 1.667 seconds.
const CONNECT_AT_PICKUP_SECONDS := 1.7

# Set by the opening before this node enters the tree. The standalone test
# uses zero; the default opening uses a temporary 30-second establishing shot.
var establishing_duration := 0.0
var establishing_elapsed := 0.0
var camera: Camera3D
## A separate wide lens for the establishing move. The scene camera is a 45 mm
## portrait-ish framing for the close act, which at any usable distance from the desk
## puts the room out of shot; the establishing move needs the room.
var establishing_camera: Camera3D
var stage_table: Node3D
var stage_floor: MeshInstance3D
var stage_table_legs: Array[MeshInstance3D] = []
var warehouse: Node3D

## The establishing move, as keys. It opens looking *out* through the shutter at the yard
## — the way out, shown before the scene traps us in — then turns and travels down the
## clear east lane to the desk. `pos` is the camera, `look` is what it aims at. Timing is
## normalised over the establishing duration, so the shot keeps its shape at any length.
const ESTABLISH_KEYS := [
	# The look-out beat is deliberately short: held any longer, the turn spent a third of
	# the move facing an unlit wall and the shot went dark in the middle.
	{"at": 0.00, "pos": Vector3(3.6, 2.15, 6.6), "look": Vector3(-3.4, 2.3, 16.0)},
	{"at": 0.18, "pos": Vector3(4.7, 2.05, 8.5), "look": Vector3(-4.4, 2.5, 17.0)},
	{"at": 0.46, "pos": Vector3(4.9, 1.88, 7.4), "look": Vector3(0.4, 2.35, 2.6)},
	{"at": 1.00, "pos": Vector3(2.75, 1.52, 3.5), "look": Vector3(0.42, 1.18, 0.46)},
]

var phase := "loading"
var error_message := ""
var pickup: Node3D
var conversation: Node3D
var pickup_animation: AnimationPlayer
var conversation_animation: AnimationPlayer
var ring_player: AudioStreamPlayer
var voice_player: AudioStreamPlayer
var pickup_phone: Node3D
var phone_rest_transform: Transform3D
var ringing_light: OmniLight3D
var ringing_elapsed := 0.0
var incoming_display_parts: Array[Node3D] = []
var connected_display_parts: Array[Node3D] = []
var pickup_connected := false
var pickup_counter_parts: Array[Node3D] = []
var conversation_counter_parts: Array[Node3D] = []
var current_pickup_second := -1
var current_conversation_second := -1
var captions_enabled := false
var caption_toggle: Button
var caption_panel: ColorRect
var caption_label: Label

func _ready() -> void:
	_setup_stage()
	_setup_caption_ui()
	# The two call models are ~28 MB of cooked geometry: a 23-second conversation and a
	# phone pickup, both fully rigged. Loading them is the single largest memory event in
	# the whole build, and on the browser and on a phone it is enough to push everything
	# loaded afterwards - the cast, the street, the audio - over the line. So the models are
	# optional and the call is written to work without them: audio and captions carry it,
	# which is what a call actually is. With the geometry present you also get the figures.
	pickup = _load_model(PICKUP_PATH, "pickup")
	if pickup != null:
		add_child(pickup)
		_prepare_stage_table()
		pickup_animation = _find_animation(pickup)
		conversation = _load_model(TALK_PATH, "conversation")
		if conversation != null:
			add_child(conversation)
			conversation.hide()
			conversation_animation = _find_animation(conversation)
	var models_ok := pickup_animation != null
	if not models_ok:
		push_warning("Call models unavailable; running the call on audio and captions.")
	var ring := _load_audio(RING_PATH)
	var voice := _load_audio(VOICE_PATH)
	if not ring or not voice:
		_fail("Call audio could not be loaded")
		return
	ring_player = AudioStreamPlayer.new()
	ring_player.stream = ring
	add_child(ring_player)
	voice_player = AudioStreamPlayer.new()
	voice_player.stream = voice
	add_child(voice_player)
	if models_ok:
		pickup_animation.play(_animation_name(pickup_animation))
		pickup_animation.seek(0.0, true)
		pickup_animation.pause()
		pickup_phone = pickup.find_child("phone grip control", true, false) as Node3D
		if pickup_phone:
			phone_rest_transform = pickup_phone.transform
			ringing_light = OmniLight3D.new()
			ringing_light.name = "ProvisionalRingingLight"
			ringing_light.position = Vector3(0, .025, 0)
			ringing_light.light_color = Color.WHITE
			ringing_light.light_energy = 0.0
			ringing_light.omni_range = .32
			pickup_phone.add_child(ringing_light)
		_prepare_pickup_display()
	if establishing_duration > 0.0:
		phase = "establishing"
		# Establish by moving through the space rather than by holding on a grey card.
		# The move is driven from `_process` off the engine clock rather than by a tween:
		# a tween can only push the position, so the shot could not be keyed to turn.
		_set_establishing_shot(0.0)
		establishing_camera.make_current()
		await get_tree().create_timer(establishing_duration, false).timeout
		if phase != "establishing":
			return
		_set_camera_progress(1.0)
		camera.make_current()
	if FileAccess.file_exists("res://.capture"):
		print("CALLFLOW ringing")
	phase = "ringing"
	ringing_elapsed = 0.0
	_update_ringing_visuals(0.0)
	ring_player.play()
	await get_tree().create_timer(RING_SECONDS, false).timeout
	if phase == "ringing":
		_begin_pickup()

func _begin_pickup() -> void:
	if phase != "ringing":
		return
	if pickup_animation == null:
		# No call geometry in this build: the audio still runs, so the call is heard, and
		# the captions still play, so it is read. Straight to the conversation beat.
		_begin_conversation_without_models()
		return
	if FileAccess.file_exists("res://.capture"):
		print("CALLFLOW pickup")
	phase = "pickup"
	ring_player.stop()
	pickup_phone.transform = phone_rest_transform
	ringing_light.light_energy = 0.0
	pickup_animation.animation_finished.connect(_pickup_finished, CONNECT_ONE_SHOT)
	pickup_animation.play()

## The audio-and-captions path. Everything the call does with geometry is skipped; the
## voice play, the caption track and the completion signal are not.
func _begin_conversation_without_models() -> void:
	phase = "conversation"
	ring_player.stop()
	voice_player.play()
	_set_counter(CALL_SECONDS, false)
	await get_tree().create_timer(CALL_SECONDS, false).timeout
	if phase != "conversation":
		return
	call_completed.emit()


func _pickup_finished(_name: StringName) -> void:
	if phase != "pickup":
		return
	pickup.hide()
	conversation.show()
	if FileAccess.file_exists("res://.capture"):
		print("CALLFLOW conversation")
	phase = "conversation"
	_set_counter(pickup_animation.get_animation(_animation_name(pickup_animation)).length - CONNECT_AT_PICKUP_SECONDS, false)
	conversation_animation.animation_finished.connect(_conversation_finished, CONNECT_ONE_SHOT)
	conversation_animation.play(_animation_name(conversation_animation))
	voice_player.play()

func _conversation_finished(_name: StringName) -> void:
	if phase != "conversation":
		return
	if FileAccess.file_exists("res://.capture"):
		print("CALLFLOW complete: pickup+conversation+audio played to the end")
	phase = "complete"
	call_completed.emit()

# Keep the same provisional table visible across the pickup/conversation cut.
# The slab remains the original diagnostic mesh; the simple supports and floor
# are neutral staging, not an approved location or finished environment.
func _prepare_stage_table() -> bool:
	stage_table = pickup.find_child("table", true, false) as Node3D
	if not stage_table:
		_fail("Pickup table is missing")
		return false
	stage_table.reparent(self, true)
	# The desk now stands in the warehouse rather than in a grey void: canon puts the
	# whole opening inside it ("the intro is *in* the warehouse", docs/THE_PIPELINE.md).
	# The warehouse supplies the floor and the light; the neutral floor and legs the
	# placeholder used are gone, and the names below are kept because the smoke tests
	# and the establishing camera both address them.
	warehouse = preload("res://warehouse_scene.gd").new()
	warehouse.name = "Warehouse"
	add_child(warehouse)
	stage_floor = warehouse.floor
	if stage_floor == null:
		_fail("Warehouse floor is missing")
		return false
	# The desk legs are dressed by the warehouse's desk alcove; keep the array pointing
	# at them so existing checks still measure a supported desk.
	stage_table_legs = warehouse.desk_legs
	return true

## A call model, through the same route the opening uses: glTF when this build has
## it, cooked geometry when it does not. The browser build registers no glTF type, so
## a hard `GLTFDocument.new()` here is a parse error that stops the whole script.
func _load_model(path: String, cooked_name := "") -> Node3D:
	# Animated call models come from their recipe on builds without glTF: the call is
	# driven by its AnimationPlayer, so geometry alone would not be enough.
	if cooked_name != "" and not BrandGeometry.has_gltf():
		var built := BrandGeometry.load_recipe(cooked_name)
		if built:
			return built
	var loaded := BrandGeometry.load_any(path, cooked_name)
	var model = loaded[0]
	# Optional, per the comment in `_ready()`. A missing call model must never surface as
	# an error card: audio and captions carry the call, and a full-screen "CALL TEST COULD
	# NOT START" over the opening is indistinguishable from the game being broken.
	if model == null:
		push_warning("Call model unavailable (%s): %s" % [cooked_name, String(loaded[1])])
	return model

func _load_audio(path: String) -> AudioStream:
	if ResourceLoader.exists(path, "AudioStream"):
		var imported := load(path) as AudioStream
		if imported:
			return imported
	return AudioStreamWAV.load_from_file(path)

func _find_animation(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer and _animation_name(node) != "":
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation(child)
		if found:
			return found
	return null

func _animation_name(player: AnimationPlayer) -> StringName:
	for name in player.get_animation_list():
		if name != "RESET":
			return name
	return &""

func _setup_stage() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("10171d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("e0e6e8")
	environment.ambient_light_energy = 0.7
	world.environment = environment
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, -35, 0)
	light.light_energy = 1.5
	add_child(light)
	# A soft frontal fill supports face readability; this is provisional and
	# must still be reviewed with the actual renderer and target device.
	var fill := OmniLight3D.new()
	fill.name = "ProvisionalFaceFill"
	fill.position = Vector3(.3, 2.1, 2.6)
	fill.light_color = Color("f3e7d7")
	fill.light_energy = 1.4
	fill.omni_range = 6.0
	add_child(fill)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.18
	add_child(camera)
	_set_camera_progress(0.0 if establishing_duration > 0.0 else 1.0)
	camera.make_current()

	establishing_camera = Camera3D.new()
	establishing_camera.name = "EstablishingCamera"
	establishing_camera.fov = 62.0
	establishing_camera.near = 0.05
	establishing_camera.far = 260.0
	add_child(establishing_camera)


## One line of engine clock every tenth of a second, only when a capture harness stages
## `res://.capture`. Same contract as the studio's `CLOCK` line: it lets a screenshot be
## paired with the moment it depicts instead of guessed from wall time. Silent in play.
var _clock := 0.0

func _process(delta: float) -> void:
	if FileAccess.file_exists("res://.capture"):
		_clock += delta
		if int(_clock * 10.0) != int((_clock - delta) * 10.0):
			print("CLOCK call ", phase, " ", "%.2f" % _clock)
	if phase == "establishing" and establishing_duration > 0.0:
		establishing_elapsed += delta
		var t: float = clampf(establishing_elapsed / establishing_duration, 0.0, 1.0)
		_set_establishing_shot(t)
		_set_camera_progress(t)
	elif phase == "ringing":
		ringing_elapsed += delta
		_update_ringing_visuals(ringing_elapsed)
	elif phase == "pickup":
		var position := pickup_animation.current_animation_position
		if not pickup_connected and position >= CONNECT_AT_PICKUP_SECONDS:
			_set_pickup_connected()
		if pickup_connected:
			_set_counter(maxf(0.0, position - CONNECT_AT_PICKUP_SECONDS), true)
	elif phase == "conversation":
		var lead := pickup_animation.get_animation(_animation_name(pickup_animation)).length - CONNECT_AT_PICKUP_SECONDS
		_set_counter(lead + conversation_animation.current_animation_position, false)
	_update_captions()

# Optional whole-line captions are off by default. The CC control is available
# during the pre-call shot, before dialogue starts, and requires no tap to play.
func _setup_caption_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "CallCaptions"
	# Above the boot card at layer 1, below the gameplay HUD at layer 2. Without an explicit
	# layer this defaults to 1 and the boot card, also at 1 and added later, drew its opaque
	# background straight over the captions.
	layer.layer = 3
	add_child(layer)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	caption_toggle = Button.new()
	caption_toggle.name = "CaptionToggle"
	caption_toggle.toggle_mode = true
	caption_toggle.text = "CC OFF"
	caption_toggle.tooltip_text = "Toggle call captions"
	caption_toggle.anchor_left = 1.0
	caption_toggle.anchor_right = 1.0
	caption_toggle.offset_left = -156.0
	caption_toggle.offset_right = -36.0
	caption_toggle.offset_top = 36.0
	caption_toggle.offset_bottom = 96.0
	caption_toggle.add_theme_font_size_override("font_size", 22)
	root.add_child(caption_toggle)
	caption_toggle.toggled.connect(_set_captions_enabled)
	caption_panel = ColorRect.new()
	caption_panel.name = "CaptionBackground"
	caption_panel.color = Color(0.0, 0.0, 0.0, .82)
	caption_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_panel.anchor_left = .08
	caption_panel.anchor_right = .92
	caption_panel.anchor_top = 1.0
	caption_panel.anchor_bottom = 1.0
	caption_panel.offset_top = -162.0
	caption_panel.offset_bottom = -36.0
	root.add_child(caption_panel)
	caption_panel.hide()
	caption_label = Label.new()
	caption_label.name = "CaptionText"
	caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption_label.add_theme_font_size_override("font_size", 30)
	caption_label.add_theme_color_override("font_color", Color.WHITE)
	caption_panel.add_child(caption_label)
	caption_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption_label.offset_left = 16.0
	caption_label.offset_right = -16.0
	caption_label.offset_top = 8.0
	caption_label.offset_bottom = -8.0

func _set_captions_enabled(enabled: bool) -> void:
	captions_enabled = enabled
	caption_toggle.text = "CC ON" if enabled else "CC OFF"
	_update_captions()

func _update_captions() -> void:
	if not caption_panel:
		return
	var text := ""
	if captions_enabled:
		if phase == "ringing":
			text = "[Phone ringing]"
		elif phase == "conversation" and voice_player and voice_player.playing:
			var sample := int(voice_player.get_playback_position() * CAPTION_DATA.SAMPLE_RATE)
			text = CAPTION_DATA.text_at_sample(sample)
	caption_label.text = text
	caption_panel.visible = not text.is_empty()

# glTF cannot animate Blender visibility tracks. Reuse the already-exported
# connected display meshes; they are visual only, not interactive buttons.
func _prepare_pickup_display() -> bool:
	var talk_phone := conversation.find_child("phone grip control", true, false) as Node3D
	if not talk_phone:
		_fail("Conversation phone control is missing")
		return false
	for name in ["answer button", "answer caption", "decline button", "decline caption", "caller detail", "call state", "lower note"]:
		var incoming := pickup_phone.get_node_or_null(NodePath(name)) as Node3D
		if not incoming:
			_fail("Incoming phone display is missing: " + name)
			return false
		incoming_display_parts.append(incoming)
	for name in ["decline button", "decline caption", "call state", "lower note"]:
		var source := talk_phone.get_node_or_null(NodePath(name)) as Node3D
		if not source:
			_fail("Connected phone display is missing: " + name)
			return false
		var part := source.duplicate() as Node3D
		part.name = "connected " + name
		part.hide()
		pickup_phone.add_child(part)
		connected_display_parts.append(part)
	# Both scenes use the same pre-authored counter meshes. Hide every label
	# initially so only the selected second is ever visible on either phone.
	for second in range(27):
		var name := "elapsed call %02d" % second
		var source := talk_phone.get_node_or_null(NodePath(name)) as Node3D
		if not source:
			_fail("Connected call counter is missing: " + name)
			return false
		source.hide()
		conversation_counter_parts.append(source)
		var copy := source.duplicate() as Node3D
		copy.name = "connected " + name
		copy.hide()
		pickup_phone.add_child(copy)
		pickup_counter_parts.append(copy)
	_light_the_display()
	return true

## The phone's display was authored for a flat studio and reads as grey plastic in the
## shed: a lit screen barely differs from an unlit one at this distance. Rather than
## re-cook the model, give the display meshes an emissive tint so they carry their own
## light. Geometry, names and animation are untouched, so nothing else moves.
func _light_the_display() -> void:
	for part in incoming_display_parts + connected_display_parts:
		_make_emissive(part)
	for part in pickup_counter_parts + conversation_counter_parts:
		_make_emissive(part)


func _make_emissive(root: Node3D, depth: int = 0) -> void:
	if depth > 6:
		return
	for child in root.get_children():
		var mesh_node := child as MeshInstance3D
		if mesh_node and mesh_node.mesh:
			var count := mesh_node.mesh.get_surface_count()
			for s in count:
				var source := mesh_node.get_active_material(s) as StandardMaterial3D
				var lit: StandardMaterial3D
				if source:
					lit = source.duplicate() as StandardMaterial3D
				else:
					lit = StandardMaterial3D.new()
				# Moderate emission: the screen should glow, not bloom out into the room.
				lit.emission_enabled = true
				lit.emission = lit.albedo_color
				lit.emission_energy_multiplier = 1.35
				mesh_node.set_surface_override_material(s, lit)
		var child_3d := child as Node3D
		if child_3d:
			_make_emissive(child_3d, depth + 1)


func _set_pickup_connected() -> void:
	if pickup_connected:
		return
	pickup_connected = true
	for part in incoming_display_parts:
		part.hide()
	for part in connected_display_parts:
		part.show()
	_set_counter(0.0, true)

# Elapsed time begins at the pickup's connection point, not at dialogue start.
# The two exported phone poses remain discontinuous despite this UI continuity.
func _set_counter(seconds: float, on_pickup: bool) -> void:
	var second := clampi(int(floor(seconds)), 0, 26)
	var parts := pickup_counter_parts if on_pickup else conversation_counter_parts
	var previous := current_pickup_second if on_pickup else current_conversation_second
	if second == previous or parts.size() != 27:
		return
	if previous >= 0:
		parts[previous].hide()
	parts[second].show()
	if on_pickup:
		current_pickup_second = second
	else:
		current_conversation_second = second

# Timing matches the approved 3-second synthesized ringtone study. The light
# and vibration are real-time approximations, not a measured phone simulation.
func _ring_pulse_at(t: float) -> bool:
	return (t >= 0.0 and t < .75) or (t >= 1.55 and t < 2.3)

func _update_ringing_visuals(t: float) -> void:
	if not pickup_phone or not ringing_light:
		return
	if _ring_pulse_at(t):
		var wave := sin(TAU * 21.0 * t)
		pickup_phone.transform = Transform3D(phone_rest_transform.basis.rotated(Vector3.UP, .004 * wave), phone_rest_transform.origin + Vector3(.0007 * wave, 0, 0))
		ringing_light.light_energy = .35
	else:
		pickup_phone.transform = phone_rest_transform
		ringing_light.light_energy = 0.0

## The close camera's framing, used during the establishing move so that when the shot
## hands over there is no jump. It lerps between two framings of the desk.
func _set_camera_progress(progress: float) -> void:
	var smooth := smoothstep(0.0, 1.0, progress)
	# Two framings: the phone at the table, and the caller as they answer. Portrait
	# has less width than the 16:9 viewport this was tuned on, so the camera sits
	# back far enough to hold the figure and the table together.
	# The top of the head was cropping; the target sits a little lower and the
	# camera further back so the figure and the table read as one shot.
	camera.position = Vector3(3.5, 2.35, 7.1).lerp(Vector3(2.5, 2.2, 5.9), smooth)
	camera.look_at(Vector3(.16, 1.22, .18), Vector3.UP)

## The establishing move: interpolate the keys, ease it, and aim the camera. `look_at`
## is fine here because the position is set for this frame first — the earlier version
## aimed once and then let a tween move the camera past its own target.
func _set_establishing_shot(t: float) -> void:
	if not establishing_camera:
		return
	var eased := smoothstep(0.0, 1.0, t)
	var pos: Vector3 = ESTABLISH_KEYS[0]["pos"]
	var look: Vector3 = ESTABLISH_KEYS[0]["look"]
	for i in range(ESTABLISH_KEYS.size() - 1):
		var a: Dictionary = ESTABLISH_KEYS[i]
		var b: Dictionary = ESTABLISH_KEYS[i + 1]
		if eased >= float(a["at"]) and eased <= float(b["at"]):
			var span: float = maxf(float(b["at"]) - float(a["at"]), 0.0001)
			var k: float = smoothstep(0.0, 1.0, (eased - float(a["at"])) / span)
			pos = (a["pos"] as Vector3).lerp(b["pos"] as Vector3, k)
			look = (a["look"] as Vector3).lerp(b["look"] as Vector3, k)
			break
		if eased > float(b["at"]):
			pos = b["pos"]
			look = b["look"]
	# A slight drift in, so the room grows rather than sliding past.
	establishing_camera.position = pos
	establishing_camera.look_at(look, Vector3.UP)

func _fail(message: String) -> void:
	error_message = message
	phase = "error"
	push_error(message)
	var layer := CanvasLayer.new()
	add_child(layer)
	var label := Label.new()
	label.text = "CALL TEST COULD NOT START\n" + message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(label)
