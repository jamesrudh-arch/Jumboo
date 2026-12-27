extends CanvasLayer
## Dialogue box and choice UI.
##
## M01's decision point is a two-option choice with opposite consequences, so the UI has to present a real
## branching decision, not a line of flavour text. Lines queue; choices wait for input and cannot be
## skipped past.

signal choice_made(option: String)

const DISPLAY_FONT: Font = preload("res://assets/fonts/BebasNeue-Regular.ttf")

@onready var panel: PanelContainer = $Root/DialoguePanel
@onready var speaker_label: Label = $Root/DialoguePanel/VBox/Speaker
@onready var line_label: Label = $Root/DialoguePanel/VBox/Line
@onready var choice_box: VBoxContainer = $Root/DialoguePanel/VBox/Choices
@onready var hint: Label = $Root/DialoguePanel/VBox/Hint

var _queue: Array = []
var _active := false
var _choices: Array = []
var _choice_waiting := false
var _last_tap_advance_usec := -80000


func _ui_scale() -> float:
	var logical_size := get_viewport().get_visible_rect().size
	var window_size := get_window().size
	var scale := minf(window_size.x / logical_size.x, window_size.y / logical_size.y)
	# A Web export may keep a fixed logical canvas or expand it with CSS. Normalize against
	# the actual viewport to apply the font floor in screen pixels in either configuration.
	if OS.has_feature("web"):
		var browser_width = JavaScriptBridge.eval("window.innerWidth")
		var browser_height = JavaScriptBridge.eval("window.innerHeight")
		if (typeof(browser_width) == TYPE_FLOAT or typeof(browser_width) == TYPE_INT) and (typeof(browser_height) == TYPE_FLOAT or typeof(browser_height) == TYPE_INT):
			scale = minf(float(browser_width) / logical_size.x, float(browser_height) / logical_size.y)
	return maxf(0.01, scale)


func _responsive_font_size(base_size: int, minimum_screen_size: int) -> int:
	return maxi(base_size, roundi(float(minimum_screen_size) / _ui_scale()))


func _apply_typography() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var compact := viewport_size.x < 900.0 or _ui_scale() < 0.85
	var panel_width := minf(960.0, maxf(300.0, viewport_size.x - (24.0 if compact else 32.0)))
	var panel_bottom := 12.0 if compact else minf(40.0, maxf(16.0, viewport_size.y * 0.08))
	var panel_height := minf(300.0, maxf(200.0, viewport_size.y - panel_bottom - 16.0))
	if compact:
		# Portrait gameplay needs a real touchable dialogue area, but not the oversized desktop panel.
		# Hide the mission HUD and touch layer while this modal is active so its text/buttons are unobscured.
		panel_height = 254.0 if _choice_waiting else 156.0
		panel_height = minf(panel_height, viewport_size.y - panel_bottom - 12.0)
	if _active:
		if _choice_waiting:
			hint.text = "Tap a choice" if compact else "choose"
		else:
			hint.text = "[Tap] / [E] continue" if compact else "[E] continue"
	panel.offset_left = -panel_width * 0.5
	panel.offset_right = panel_width * 0.5
	panel.offset_top = -panel_height - panel_bottom
	panel.offset_bottom = -panel_bottom
	speaker_label.add_theme_font_override("font", DISPLAY_FONT)
	speaker_label.add_theme_font_size_override("font_size", _responsive_font_size(20 if compact else 24, 18))
	line_label.add_theme_font_size_override("font_size", _responsive_font_size(18 if compact else 22, 18))
	hint.add_theme_font_size_override("font_size", _responsive_font_size(16 if compact else 18, 16))
	for choice in choice_box.get_children():
		if choice is Button:
			choice.add_theme_font_size_override("font_size", _responsive_font_size(16 if compact else 18, 16))


func _ready() -> void:
	add_to_group("dialogue_ui")
	get_viewport().size_changed.connect(_apply_typography)
	panel.gui_input.connect(_on_panel_gui_input)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_typography()
	panel.visible = false
	choice_box.visible = false


func say(speaker: String, line: String) -> void:
	_queue.append({"speaker": speaker, "line": line})
	if not _active:
		_advance()


func ask(speaker: String, line: String, choices: Array) -> void:
	# choices: [{ "id": "protect_mags", "text": "Keep her name out of it" }, ...]
	_queue.append({"speaker": speaker, "line": line, "choices": choices})
	if not _active:
		_advance()


func _advance() -> void:
	if _queue.is_empty():
		_active = false
		panel.visible = false
		return
	_active = true
	panel.visible = true
	var entry: Dictionary = _queue.pop_front()
	speaker_label.text = String(entry.get("speaker", ""))
	line_label.text = String(entry.get("line", ""))
	var ch: Array = entry.get("choices", [])
	for c in choice_box.get_children():
		c.queue_free()
	if ch.is_empty():
		choice_box.visible = false
		_choice_waiting = false
		var compact := get_viewport().get_visible_rect().size.x < 900.0 or _ui_scale() < 0.85
		hint.text = "[Tap] / [E] continue" if compact else "[E] continue"
	else:
		choice_box.visible = true
		_choice_waiting = true
		var compact := get_viewport().get_visible_rect().size.x < 900.0 or _ui_scale() < 0.85
		hint.text = "Tap a choice" if compact else "choose"
		_choices = ch
		for i in ch.size():
			var b := Button.new()
			b.text = "%d. %s" % [i + 1, String(ch[i].get("text", ""))]
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(0, 56)
			b.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var opt := String(ch[i].get("id", ""))
			b.pressed.connect(func(): _pick(opt))
			choice_box.add_child(b)
	_apply_typography()


func _pick(option: String) -> void:
	if not _choice_waiting:
		return
	_choice_waiting = false
	choice_box.visible = false
	_choices = []
	emit_signal("choice_made", option)
	for m in get_tree().get_nodes_in_group("mission_controller"):
		if m.has_method("on_dialogue_choice"):
			m.on_dialogue_choice(option)
	_advance()


func _on_panel_gui_input(event: InputEvent) -> void:
	# The virtual action layer is hidden during modal dialogue so it cannot cover text or choices.
	# Make the dialogue plate itself the touch target for ordinary lines; choices remain explicit buttons.
	if not _active or _choice_waiting:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance_from_tap()
		panel.accept_event()
	elif event is InputEventScreenTouch and event.pressed:
		_advance_from_tap()
		panel.accept_event()


func _advance_from_tap() -> void:
	# Web/mobile can deliver a screen-touch and its emulated mouse press for the same finger action.
	# Coalesce that pair so one tap cannot skip two queued dialogue lines.
	var now := Time.get_ticks_usec()
	if now - _last_tap_advance_usec < 80000:
		return
	_last_tap_advance_usec = now
	_advance()


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if _choice_waiting:
		# Number keys pick a choice, so a branch cannot be dismissed accidentally.
		for i in _choices.size():
			if event is InputEventKey and event.pressed and not event.echo:
				var k: int = event.keycode
				if k == KEY_1 + i:
					_pick(String(_choices[i].get("id", "")))
					get_viewport().set_input_as_handled()
					return
		for i in _choices.size():
			var action := "choice_%d" % (i + 1)
			if InputMap.has_action(action) and event.is_action_pressed(action):
				_pick(String(_choices[i].get("id", "")))
				get_viewport().set_input_as_handled()
				return
		return
	if event.is_action_pressed("interact"):
		_advance()
		get_viewport().set_input_as_handled()


func is_active() -> bool:
	return _active


func has_choices() -> bool:
	return _choice_waiting


func current_choices() -> Array:
	return _choices
