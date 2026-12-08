extends CanvasLayer
## Minimal HUD: objective line, interaction prompt, subtitle line, and a live readout used by the
## automated test harness. Built in code because there is no editor to author a .tscn scene.

var _objective: Label
var _prompt: Label
var _subtitle: Label
var _state: Label
var _panel: PanelContainer

var _subtitle_timer := 0.0


func _ready() -> void:
	layer = 10

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 28)
	root.add_theme_constant_override("margin_top", 22)
	root.add_theme_constant_override("margin_right", 28)
	root.add_theme_constant_override("margin_bottom", 26)
	add_child(root)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	root.add_child(col)

	# Objective, top-left
	_objective = _label("", 20, Color(0.92, 0.90, 0.84))
	col.add_child(_objective)

	_state = _label("", 12, Color(0.55, 0.57, 0.60))
	col.add_child(_state)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	# Subtitle, bottom
	_subtitle = _label("", 17, Color(0.95, 0.93, 0.88))
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_subtitle)

	# Prompt, below subtitle
	_prompt = _label("", 15, Color(0.80, 0.78, 0.70))
	col.add_child(_prompt)

	print("HUD ready")


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


func set_objective(text: String) -> void:
	_objective.text = text


func set_prompt(text: String) -> void:
	_prompt.text = text


func set_state_text(text: String) -> void:
	_state.text = text


func show_line(text: String) -> void:
	_subtitle.text = text
	_subtitle_timer = 5.0


func _process(delta: float) -> void:
	if _subtitle_timer > 0.0:
		_subtitle_timer -= delta
		if _subtitle_timer <= 0.0:
			_subtitle.text = ""
