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


func _ui_scale() -> float:
	var size := get_window().size
	var scale := minf(size.x / 1280.0, size.y / 720.0)
	# Web exports resize the canvas in CSS while keeping Godot's logical window at 1280x720.
	# Read the browser viewport there, otherwise the responsive minimums never activate.
	if OS.has_feature("web"):
		var browser_scale = JavaScriptBridge.eval("Math.min(window.innerWidth / 1280.0, window.innerHeight / 720.0)")
		if typeof(browser_scale) == TYPE_FLOAT or typeof(browser_scale) == TYPE_INT:
			if float(browser_scale) > 0.0:
				scale = float(browser_scale)
	return maxf(0.01, scale)


func _responsive_font_size(base_size: int, minimum_screen_size: int) -> int:
	return maxi(base_size, roundi(float(minimum_screen_size) / _ui_scale()))


func _apply_typography() -> void:
	speaker_label.add_theme_font_override("font", DISPLAY_FONT)
	speaker_label.add_theme_font_size_override("font_size", _responsive_font_size(24, 18))
	line_label.add_theme_font_size_override("font_size", _responsive_font_size(22, 18))
	hint.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
	for choice in choice_box.get_children():
		if choice is Button:
			choice.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))


func _ready() -> void:
	add_to_group("dialogue_ui")
	get_viewport().size_changed.connect(_apply_typography)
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
		hint.text = "[E] continue"
	else:
		choice_box.visible = true
		_choice_waiting = true
		hint.text = "choose"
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
			if event.is_action_pressed("choice_%d" % (i + 1)):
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
