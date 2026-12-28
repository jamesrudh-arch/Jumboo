extends CanvasLayer
## On-screen controls for touch devices, plus keyboard/mouse passthrough.
##
## V10 targets iPhone 16 with iPhone 13 mini support, so the game has to be playable without a keyboard.
## This layer provides a left-thumb movement stick, a look area on the right, and buttons for interact,
## attack, run and jump. It feeds the same InputMap actions the desktop controller reads, so gameplay code
## has exactly one input path and the two device families cannot diverge.
##
## IMPORTANT: this is implemented and unit-tested for its input plumbing. It is NOT evidence of iPhone
## qualification - that requires running on a device through Xogot, which remains BLOCKED.

const STICK_RADIUS := 110.0

var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _stick_id := -1
var _look_id := -1
var _look_last := Vector2.ZERO
var _look_delta := Vector2.ZERO
var _active_stick_radius := STICK_RADIUS

var _stick_base: Control
var _stick_knob: Control
var _buttons: Dictionary = {}
var _touch_root: Control

var enabled := false


func _ready() -> void:
	add_to_group("touch_controls")
	# Touch controls are shown when the platform reports a touchscreen, and can be forced for testing.
	enabled = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	_build()
	get_viewport().size_changed.connect(_layout_controls)
	_layout_controls()
	_apply_visibility()
	if OS.has_feature("web"):
		print("[M01_TOUCH_STATUS] monotonic_us=%d enabled=%s touchscreen=%s visible=%s viewport=%s" % [
			Time.get_ticks_usec(), str(enabled), str(DisplayServer.is_touchscreen_available()), str(visible), str(get_viewport().get_visible_rect().size)])
		print("[M01_TOUCH_VISIBILITY] monotonic_us=%d visible=%s modal=unknown-at-ready" % [Time.get_ticks_usec(), str(visible)])


func _ui_scale() -> float:
	var logical_size := get_viewport().get_visible_rect().size
	var window_size := get_window().size
	var scale := minf(window_size.x / logical_size.x, window_size.y / logical_size.y)
	if OS.has_feature("web"):
		var browser_width = JavaScriptBridge.eval("window.innerWidth")
		var browser_height = JavaScriptBridge.eval("window.innerHeight")
		if (typeof(browser_width) == TYPE_FLOAT or typeof(browser_width) == TYPE_INT) and (typeof(browser_height) == TYPE_FLOAT or typeof(browser_height) == TYPE_INT):
			scale = minf(float(browser_width) / logical_size.x, float(browser_height) / logical_size.y)
	return maxf(0.01, scale)


func _process(_delta: float) -> void:
	# Dialogue buttons must remain the only visible interaction surface in a conversation; otherwise
	# the portrait layout stacks the virtual buttons over the actual choices.
	var modal := false
	for dialogue in get_tree().get_nodes_in_group("dialogue_ui"):
		if dialogue.has_method("is_active") and dialogue.is_active():
			modal = true
			break
	if modal and _stick_id != -1:
		var interrupted_id := _stick_id
		_stick_id = -1
		_release_stick()
		if OS.has_feature("web"):
			print("[M01_TOUCH_STICK] phase=modal-cancel monotonic_us=%d id=%d normalized=(0.0, 0.0) input_strength=0.0" % [Time.get_ticks_usec(), interrupted_id])
	if modal and _look_id != -1:
		var interrupted_look_id := _look_id
		_look_id = -1
		_look_delta = Vector2.ZERO
		if OS.has_feature("web"):
			print("[M01_TOUCH_LOOK] phase=modal-cancel monotonic_us=%d id=%d" % [Time.get_ticks_usec(), interrupted_look_id])
	var should_show := enabled and not modal
	if visible != should_show:
		visible = should_show
		if OS.has_feature("web"):
			print("[M01_TOUCH_VISIBILITY] monotonic_us=%d visible=%s modal=%s" % [
				Time.get_ticks_usec(), str(visible), str(modal)])


func _build() -> void:
	_touch_root = Control.new()
	_touch_root.name = "TouchRoot"
	_touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_root.process_mode = Node.PROCESS_MODE_ALWAYS
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_touch_root)

	_stick_base = _circle(_touch_root, Vector2.ZERO, 52.0, Color(1, 1, 1, 0.10))
	_stick_base.name = "StickBase"
	_stick_knob = _circle(_touch_root, Vector2.ZERO, 23.0, Color(1, 1, 1, 0.28))
	_stick_knob.name = "StickKnob"

	# Compact, edge-anchored action cluster. _layout_controls adapts these hit targets to portrait
	# phones and larger touch displays without hard-coding a desktop-sized 108 px button.
	_add_button(_touch_root, "attack", "HIT", Vector2.ZERO)
	_add_button(_touch_root, "interact", "USE", Vector2.ZERO)
	_add_button(_touch_root, "jump", "JMP", Vector2.ZERO)
	_add_button(_touch_root, "run", "RUN", Vector2.ZERO)


func _circle(parent: Control, offset: Vector2, radius: float, col: Color) -> Control:
	var c := ColorRect.new()
	c.color = col
	c.custom_minimum_size = Vector2(radius * 2, radius * 2)
	c.size = Vector2(radius * 2, radius * 2)
	c.anchor_left = 0.0
	c.anchor_top = 1.0
	c.anchor_right = 0.0
	c.anchor_bottom = 1.0
	c.offset_left = offset.x - radius
	c.offset_top = offset.y - radius
	c.offset_right = offset.x + radius
	c.offset_bottom = offset.y + radius
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func _add_button(parent: Control, action: String, label: String, offset: Vector2) -> void:
	var b := Button.new()
	b.name = "Btn_" + action
	b.text = label
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(108, 108)
	b.size = Vector2(108, 108)
	b.anchor_left = 1.0
	b.anchor_top = 1.0
	b.anchor_right = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = offset.x - 54
	b.offset_top = offset.y - 54
	b.offset_right = offset.x + 54
	b.offset_bottom = offset.y + 54
	b.modulate = Color(1, 1, 1, 0.55)
	b.button_down.connect(func(): _press(action, true))
	b.button_up.connect(func(): _press(action, false))
	parent.add_child(b)
	_buttons[action] = b


func _layout_controls() -> void:
	if _touch_root == null or _stick_base == null or _stick_knob == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var compact := viewport_size.x < 900.0
	var pixel_scale := _ui_scale()
	var stick_radius := maxf(44.0, 52.0 if compact else 74.0) / pixel_scale
	var knob_radius := maxf(20.0, 23.0 if compact else 32.0) / pixel_scale
	_active_stick_radius = (76.0 if compact else 110.0) / pixel_scale
	var stick_center := Vector2((stick_radius + 12.0 / pixel_scale), viewport_size.y - (stick_radius + 30.0 / pixel_scale))
	for control in [_stick_base, _stick_knob]:
		control.anchor_left = 0.0
		control.anchor_right = 0.0
		control.anchor_top = 0.0
		control.anchor_bottom = 0.0
	_stick_base.size = Vector2.ONE * stick_radius * 2.0
	_stick_base.offset_left = stick_center.x - stick_radius
	_stick_base.offset_top = stick_center.y - stick_radius
	_stick_base.offset_right = stick_center.x + stick_radius
	_stick_base.offset_bottom = stick_center.y + stick_radius
	_stick_knob.size = Vector2.ONE * knob_radius * 2.0
	_stick_knob.offset_left = stick_center.x - knob_radius
	_stick_knob.offset_top = stick_center.y - knob_radius
	_stick_knob.offset_right = stick_center.x + knob_radius
	_stick_knob.offset_bottom = stick_center.y + knob_radius
	_stick_origin = stick_center
	_stick_pos = stick_center

	# Keep touch hit targets usable after CSS/Retina scaling of the fixed logical game viewport.
	var button_size := maxf(72.0, 76.0 if compact else 96.0) / pixel_scale
	var inset := (14.0 if compact else 22.0) / pixel_scale
	var gap := (10.0 if compact else 14.0) / pixel_scale
	var bottom_row := (14.0 if compact else 24.0) / pixel_scale
	var upper_row := button_size + gap + bottom_row
	var placements := {
		"attack": Vector2(-inset, -bottom_row),
		"interact": Vector2(-inset, -upper_row),
		"jump": Vector2(-inset - button_size - gap, -bottom_row),
		"run": Vector2(-inset - button_size - gap, -upper_row),
	}
	for action in _buttons:
		var button: Button = _buttons[action]
		var right_bottom: Vector2 = placements[action]
		button.custom_minimum_size = Vector2.ONE * button_size
		button.size = Vector2.ONE * button_size
		button.offset_left = right_bottom.x - button_size
		button.offset_top = right_bottom.y - button_size
		button.offset_right = right_bottom.x
		button.offset_bottom = right_bottom.y
		button.add_theme_font_size_override("font_size", maxi(14, roundi((14.0 if compact else 18.0) / pixel_scale)))
	if OS.has_feature("web"):
		print("[M01_TOUCH_REFLOW] monotonic_us=%d viewport=%s" % [Time.get_ticks_usec(), str(viewport_size)])
		call_deferred("_log_touch_layout_deferred")


func _log_touch_layout_deferred() -> void:
	await get_tree().process_frame
	if not enabled:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	for control in [_stick_base, _stick_knob]:
		print("[M01_TOUCH_TARGET] name=%s rect=%s viewport=%s" % [
			control.name, str(control.get_global_rect()), str(viewport_size)])
	for action in _buttons:
		var button: Button = _buttons[action]
		print("[M01_TOUCH_TARGET] name=%s rect=%s viewport=%s" % [
			button.name, str(button.get_global_rect()), str(viewport_size)])
	print("[M01_TOUCH_GEOMETRY] base_diameter=%.2f active_radius=%.2f viewport=%s" % [
		_stick_base.size.x, _active_stick_radius, str(viewport_size)])


func _press(action: String, down: bool) -> void:
	# Emulate the InputMap action so the rest of the game reads one input source.
	if down:
		Input.action_press(action)
		if OS.has_feature("web"):
			print("[M01_TOUCH_PRESS] monotonic_us=%d action=%s" % [Time.get_ticks_usec(), action])
		if action == "interact":
			# Input.action_press updates polling state but does not dispatch an event to the player's
			# _unhandled_input path. Emit the corresponding action event for the real touch-button press.
			var event := InputEventAction.new()
			event.action = action
			event.pressed = true
			Input.parse_input_event(event)
	else:
		Input.action_release(action)


func _apply_visibility() -> void:
	visible = enabled


func set_enabled(on: bool) -> void:
	enabled = on
	_apply_visibility()


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			if p.x < get_viewport().get_visible_rect().size.x * 0.45 and _stick_id == -1:
				_stick_id = event.index
				_stick_origin = p
				_move_knob(p)
				if OS.has_feature("web"):
					print("[M01_TOUCH_STICK] phase=start monotonic_us=%d id=%d position=%s normalized=(0.0, 0.0) input_strength=0.0" % [Time.get_ticks_usec(), event.index, str(p)])
			elif _look_id == -1:
				_look_id = event.index
				_look_last = p
				if OS.has_feature("web"):
					print("[M01_TOUCH_LOOK] phase=start monotonic_us=%d id=%d position=%s" % [Time.get_ticks_usec(), event.index, str(p)])
		else:
			if event.index == _stick_id:
				var phase := "cancel" if event.canceled else "release"
				_stick_id = -1
				_release_stick()
				if OS.has_feature("web"):
					print("[M01_TOUCH_STICK] phase=%s monotonic_us=%d id=%d normalized=(0.0, 0.0) input_strength=0.0" % [phase, Time.get_ticks_usec(), event.index])
			elif event.index == _look_id:
				_look_id = -1
				_look_delta = Vector2.ZERO
				if OS.has_feature("web"):
					print("[M01_TOUCH_LOOK] phase=%s monotonic_us=%d id=%d" % ["cancel" if event.canceled else "release", Time.get_ticks_usec(), event.index])
	elif event is InputEventScreenDrag:
		if event.index == _stick_id:
			var d: Vector2 = event.position - _stick_origin
			if d.length() > _active_stick_radius:
				d = d.normalized() * _active_stick_radius
			_move_knob(_stick_origin + d)
			var n := d / _active_stick_radius
			# Screen X/Y grow rightward/downward; map stick motion to matching movement actions.
			_set_axis("move_left", "move_right", n.x)
			# Dragging upward maps to move_forward.
			_set_axis("move_forward", "move_back", n.y)
			if OS.has_feature("web"):
				var filtered := Input.get_vector("move_left", "move_right", "move_forward", "move_back", 0.18)
				print("[M01_TOUCH_STICK] phase=drag monotonic_us=%d id=%d position=%s normalized=%s raw_strength=%.4f filtered_input=%s filtered_strength=%.4f radius=%.2f" % [
					Time.get_ticks_usec(), event.index, str(event.position), str(n), n.length(), str(filtered), filtered.length(), _active_stick_radius])
		elif event.index == _look_id:
			var look_step: Vector2 = event.position - _look_last
			_look_delta += look_step
			_look_last = event.position
			if OS.has_feature("web"):
				print("[M01_TOUCH_LOOK] phase=drag monotonic_us=%d id=%d position=%s delta=%s" % [
					Time.get_ticks_usec(), event.index, str(event.position), str(look_step)])


func _set_axis(neg_action: String, pos_action: String, v: float) -> void:
	# Keep the analog axes intact here. The player applies one circular 0.18 deadzone to
	# the combined vector; filtering each axis separately loses valid near-threshold diagonals.
	if v > 0.0:
		Input.action_press(pos_action, clampf(v, 0.0, 1.0))
		Input.action_release(neg_action)
	elif v < 0.0:
		Input.action_press(neg_action, clampf(-v, 0.0, 1.0))
		Input.action_release(pos_action)
	else:
		Input.action_release(neg_action)
		Input.action_release(pos_action)


func _move_knob(at: Vector2) -> void:
	if _stick_knob == null:
		return
	_stick_pos = at
	var half: float = _stick_knob.size.x * 0.5
	_stick_knob.position = Vector2(at.x - half, at.y - half)


func _release_stick() -> void:
	for a in ["move_left", "move_right", "move_forward", "move_back"]:
		Input.action_release(a)
	if _stick_knob:
		_stick_knob.position = _stick_origin - _stick_knob.size * 0.5


## Consumed by the camera each frame. Returns and clears the accumulated look delta.
func take_look_delta() -> Vector2:
	var d := _look_delta
	_look_delta = Vector2.ZERO
	return d
