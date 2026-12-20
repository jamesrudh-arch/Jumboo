extends CanvasLayer
## Cinematic subtitle track.
##
## Deliberately separate from MissionHUD: the HUD's `say()` auto-hides after four seconds, which is correct
## for gameplay barks and wrong for a cutscene where the line has to stay up while the shot holds. This layer
## shows whatever cue is active, carries a speaker label, and offers a background plate because V10 requires
## "subtitle background options" and legibility over a dark interior is not the same problem as over sky.
##
## Cues come from a data array so dialogue stays language-ready rather than being string-literal in the script.

const DISPLAY_FONT: Font = preload("res://assets/fonts/BebasNeue-Regular.ttf")

@export var show_background := true

var _margin: MarginContainer
var _plate: PanelContainer
var _speaker: Label
var _line: Label
var _hint: Label


func _ready() -> void:
	layer = 5
	_build()


func _build() -> void:
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_margin.offset_top = -300
	_margin.offset_bottom = -74
	_margin.add_theme_constant_override("margin_left", 96)
	_margin.add_theme_constant_override("margin_right", 96)
	_margin.add_theme_constant_override("margin_bottom", 74)
	add_child(_margin)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_END
	col.add_theme_constant_override("separation", 6)
	_margin.add_child(col)

	_plate = PanelContainer.new()
	_plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.022, 0.028, 0.92)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 12
	sb.content_margin_bottom = 14
	if show_background:
		_plate.add_theme_stylebox_override("panel", sb)
	col.add_child(_plate)

	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 3)
	_plate.add_child(inner)

	_speaker = Label.new()
	_speaker.add_theme_font_override("font", DISPLAY_FONT)
	_speaker.add_theme_font_size_override("font_size", 24)
	_speaker.add_theme_color_override("font_color", Color(0.95, 0.62, 0.31))
	inner.add_child(_speaker)

	_line = Label.new()
	_line.add_theme_font_size_override("font_size", 30)
	_line.add_theme_color_override("font_color", Color(0.94, 0.93, 0.90))
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2.ZERO
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(_line)
	get_viewport().size_changed.connect(_sync_line_width)
	_sync_line_width()

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_color_override("font_color", Color(0.84, 0.84, 0.82))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	inner.add_child(_hint)

	_plate.visible = false
	_hint.visible = false


func _sync_line_width() -> void:
	if _line == null:
		return
	var viewport_width := get_viewport().get_visible_rect().size.x
	var side_margin := 32.0 if viewport_width < 900.0 else 96.0
	_margin.add_theme_constant_override("margin_left", roundi(side_margin))
	_margin.add_theme_constant_override("margin_right", roundi(side_margin))
	_line.custom_minimum_size.x = maxf(320.0, viewport_width - 2.0 * side_margin - 44.0)


## Shows one cue. `speaker` is the on-screen label; `line` is the subtitle text.
func show_cue(speaker: String, line: String) -> void:
	if speaker.strip_edges() == "":
		_speaker.visible = false
	else:
		_speaker.visible = true
		_speaker.text = speaker
	_line.text = line
	_plate.visible = true


func clear_cue() -> void:
	_plate.visible = false


## The skip affordance. V10 requires skip to be distinguishable from "advance dialogue", so the label is
## persistent and explicit rather than a bare icon.
func set_hint(text: String) -> void:
	_hint.text = text
	_hint.visible = text != ""


func is_showing() -> bool:
	return _plate.visible
