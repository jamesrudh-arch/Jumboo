extends CanvasLayer

## The pause menu. A phone game with no menu has no way out of it, and no way to see
## the controls or the objective; this is the smallest honest version of both.
##
## Everything is stopped while this is up (`get_tree().paused = true`), and the menu
## itself is built with `PROCESS_MODE_WHEN_PAUSED` so its buttons still work.


const ITEMS := [
	{"id": "resume", "title": "RESUME", "note": "back to the street"},
	{"id": "mission", "title": "MISSION", "note": "what you are doing, and where"},
	{"id": "controls", "title": "CONTROLS", "note": "thumb, look, fire, crouch, swap"},
	{"id": "quit", "title": "QUIT TO DESKTOP", "note": "stop the game"},
]


func _ready() -> void:
	# Above everything the HUD draws. The HUD's own layer is 2 and the controls are 1, so
	# this sits over both; the first version used 3, which was under nothing and still never
	# appeared for a different reason - it was paused on the frame it was added.
	layer = 40
	# ALWAYS, not WHEN_PAUSED: the menu is opened in the same frame the tree is paused, and
	# a CanvasItem whose process is suspended on that frame never gets its first draw. The
	# menu was in the tree, at the top of the draw order, and invisible - this is why.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.06, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 64)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)

	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color("F0EDE5"))
	column.add_child(title)

	var strap := Label.new()
	strap.text = "CINDER CITY  ·  HEARTHLINE"
	strap.add_theme_font_size_override("font_size", 14)
	strap.add_theme_color_override("font_color", Color("8EBAB6"))
	column.add_child(strap)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 18)
	column.add_child(gap)

	for item in ITEMS:
		var button := Button.new()
		button.text = "%s   —   %s" % [item["title"], item["note"]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(0, 62)
		button.add_theme_font_size_override("font_size", 20)
		button.add_theme_color_override("font_color", Color("F0EDE5"))
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.06, 0.09, 0.11, 0.9)
		normal.border_color = Color(0.55, 0.73, 0.71, 0.22)
		normal.set_border_width_all(1)
		normal.set_corner_radius_all(4)
		normal.content_margin_left = 18.0
		button.add_theme_stylebox_override("normal", normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.10, 0.15, 0.17, 0.95)
		hover.border_color = Color(0.88, 0.72, 0.49, 0.8)
		button.add_theme_stylebox_override("hover", hover)
		button.pressed.connect(_choose.bind(String(item["id"])))
		column.add_child(button)


func _choose(id: String) -> void:
	match id:
		"resume":
			get_parent().close_pause()
		"mission":
			_show_text("MISSION", _mission_text())
		"controls":
			_show_text("CONTROLS", _controls_text())
		"quit":
			get_tree().quit()


func _mission_text() -> String:
	var hud := get_parent()
	if hud and "objective_name" in hud and not String(hud.objective_name).is_empty():
		return "%s\n\nFollow the amber marker on the compass and the minimap." % hud.objective_name
	return "No objective set. Walk the street; the block is watching."


func _controls_text() -> String:
	return """Left thumb — move (push up to walk away from the camera)
Right side — drag to look
FIRE — hold to fire, or strike when unarmed
HIT — melee
DUCK — crouch, quieter and harder to hit
SWAP — next weapon
R — reload
ESC — this menu"""


func _show_text(heading: String, body: String) -> void:
	var sheet := PanelContainer.new()
	sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sheet.anchor_left = 0.5
	sheet.anchor_top = 0.5
	sheet.anchor_right = 0.5
	sheet.anchor_bottom = 0.5
	sheet.offset_left = -380.0
	sheet.offset_top = -220.0
	sheet.offset_right = 380.0
	sheet.offset_bottom = 220.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.07, 0.09, 0.98)
	style.border_color = Color(0.55, 0.73, 0.71, 0.35)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	sheet.add_theme_stylebox_override("panel", style)
	add_child(sheet)
	var column := VBoxContainer.new()
	sheet.add_child(column)
	var title := Label.new()
	title.text = heading
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color("E0B77E"))
	column.add_child(title)
	var text := Label.new()
	text.text = body
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_theme_font_size_override("font_size", 16)
	text.add_theme_color_override("font_color", Color("F0EDE5"))
	column.add_child(text)
	var close := Button.new()
	close.text = "BACK"
	close.custom_minimum_size = Vector2(0, 48)
	close.pressed.connect(func() -> void: sheet.queue_free())
	column.add_child(close)
