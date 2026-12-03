extends CanvasLayer

## The HUD: vitals, weapon, ammo, mission, compass, objective marker, and the pause menu.
##
## Built in code so there is no scene to fall out of sync with. The layout is landscape
## first (see `project.godot`): minimap and compass top-left, mission panel top-right,
## vitals bottom-left, weapon and ammo bottom-right under the fire cluster's thumb.
##
## The objective marker is a law of action games, not decoration: without one the player
## cannot tell which way the mission is, and a street with no direction reads as empty.

const Arsenal = preload("res://combat/arsenal.gd")
const Compass = preload("res://ui/compass.gd")
const Minimap = preload("res://ui/minimap.gd")
const PauseMenu = preload("res://ui/pause_menu.gd")

var player: Node3D = null
var world: Node3D = null

var root: Control = null
var vitals: PanelContainer = null
var health_bar: ProgressBar = null
var health_label: Label = null
var armour_bar: ProgressBar = null
var weapon_label: Label = null
var ammo_label: Label = null
var banner: Label = null
var banner_note: Label = null
var banner_holder: VBoxContainer = null
var crosshair: Control = null
var compass: Control = null
var minimap: Control = null
var marker: Control = null

## The viewport size the layout was last computed for. See `_process`.
var _last_view := Vector2(-1.0, -1.0)
var objective_panel: PanelContainer = null
var objective_title: Label = null
var objective_note: Label = null
var squad_label: Label = null

## Where the objective is, in world metres. Set by whatever owns the mission.
var objective_position := Vector3.ZERO
var objective_name := ""

var _pressure: Node = null
var _banner_tween: Tween = null
var _paused_menu: CanvasLayer = null
var _deferred_pause := false


func _ready() -> void:
	layer = 2
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_build_vitals()
	_build_weapon_readout()
	_build_banner()
	_build_crosshair()
	_build_compass()
	_build_minimap()
	_build_marker()
	_build_objective()


func bind_player(node: Node3D) -> void:
	player = node
	if player.has_signal("health_changed"):
		player.health_changed.connect(_on_health_changed)
	if player.has_signal("weapon_changed"):
		player.weapon_changed.connect(func(_w: Dictionary) -> void: _refresh_weapon())
	_on_health_changed(player.health, player.max_health)
	_refresh_weapon()


func bind_world(node: Node3D) -> void:
	world = node
	if minimap and minimap.has_method("bind_world"):
		minimap.bind_world(node)


## Sets the current objective and points the marker and compass at it.
func set_objective(title: String, note: String, at: Vector3) -> void:
	objective_name = title
	objective_position = at
	if objective_title:
		objective_title.text = title
	if objective_note:
		objective_note.text = note
	if objective_panel:
		objective_panel.visible = true
	if minimap and minimap.has_method("set_objective"):
		minimap.set_objective(at)


func _build_vitals() -> void:
	vitals = PanelContainer.new()
	vitals.name = "Vitals"
	vitals.add_theme_stylebox_override("panel", _plate_style())
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vitals)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	vitals.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	column.add_child(header)

	health_label = Label.new()
	health_label.text = "MARCUS"
	health_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_label.add_theme_font_size_override("font_size", 15)
	health_label.add_theme_color_override("font_color", Color("F0EDE5"))
	header.add_child(health_label)

	squad_label = Label.new()
	squad_label.text = "88"
	squad_label.add_theme_font_size_override("font_size", 13)
	squad_label.add_theme_color_override("font_color", Color("8B9B9B"))
	squad_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	squad_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(squad_label)

	health_bar = _bar(Color("E0B77E"), Vector2(210, 9))
	column.add_child(health_bar)

	armour_bar = _bar(Color("8EBAB6"), Vector2(210, 5))
	armour_bar.value = 60.0
	column.add_child(armour_bar)


func _bar(fill_colour: Color, size: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = size
	bar.show_percentage = false
	bar.max_value = 100.0
	bar.value = 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_colour
	fill.set_corner_radius_all(2)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.06, 0.09, 0.11, 0.9)
	back.set_corner_radius_all(2)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	return bar


func _build_weapon_readout() -> void:
	var plate := PanelContainer.new()
	plate.name = "WeaponReadout"
	plate.add_theme_stylebox_override("panel", _plate_style())
	# Display only. A PanelContainer stops mouse/touch by default, and this plate sits in
	# layer 2 over the touch controls in layer 1 - it was eating the fire button.
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(plate)
	# Bottom-right, clear of the fire cluster's thumb arc.
	plate.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	plate.anchor_left = 1.0
	plate.anchor_top = 1.0
	plate.anchor_right = 1.0
	plate.anchor_bottom = 1.0
	# Clear of the thumb cluster, which occupies the bottom-right 260 px square.
	plate.offset_left = -300.0
	plate.offset_top = -336.0
	plate.offset_right = -18.0
	plate.offset_bottom = -276.0

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	plate.add_child(column)

	weapon_label = Label.new()
	weapon_label.text = "SIDEARM"
	weapon_label.add_theme_font_size_override("font_size", 14)
	weapon_label.add_theme_color_override("font_color", Color("8EBAB6"))
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(weapon_label)

	ammo_label = Label.new()
	ammo_label.text = "-- / --"
	ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_label.add_theme_font_size_override("font_size", 26)
	ammo_label.add_theme_color_override("font_color", Color("F0EDE5"))
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(ammo_label)


func _build_banner() -> void:
	banner_holder = VBoxContainer.new()
	banner_holder.name = "Banner"
	banner_holder.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_holder.anchor_left = 0.5
	banner_holder.anchor_right = 0.5
	banner_holder.offset_left = -320.0
	banner_holder.offset_right = 320.0
	banner_holder.offset_top = 120.0
	banner_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_holder.modulate.a = 0.0
	root.add_child(banner_holder)

	banner = Label.new()
	banner.add_theme_font_size_override("font_size", 30)
	banner.add_theme_color_override("font_color", Color("F0EDE5"))
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_holder.add_child(banner)

	banner_note = Label.new()
	banner_note.add_theme_font_size_override("font_size", 15)
	banner_note.add_theme_color_override("font_color", Color("8EBAB6"))
	banner_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_holder.add_child(banner_note)


func _build_crosshair() -> void:
	crosshair = Control.new()
	crosshair.name = "Crosshair"
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.anchor_left = 0.5
	crosshair.anchor_top = 0.5
	crosshair.anchor_right = 0.5
	crosshair.anchor_bottom = 0.5
	crosshair.offset_left = -14.0
	crosshair.offset_top = -14.0
	crosshair.offset_right = 14.0
	crosshair.offset_bottom = 14.0
	root.add_child(crosshair)

	for i in 4:
		var tick := ColorRect.new()
		tick.color = Color(0.94, 0.93, 0.90, 0.75)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var horizontal := i % 2 == 0
		if horizontal:
			tick.size = Vector2(7.0, 1.5)
			tick.position = Vector2(14.0 + (8.0 if i == 0 else -15.0), 13.2)
		else:
			tick.size = Vector2(1.5, 7.0)
			tick.position = Vector2(13.2, 14.0 + (8.0 if i == 2 else -15.0))
		crosshair.add_child(tick)

	var dot := ColorRect.new()
	dot.color = Color(0.94, 0.93, 0.90, 0.55)
	dot.size = Vector2(2.0, 2.0)
	dot.position = Vector2(13.0, 13.0)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair.add_child(dot)


func _build_compass() -> void:
	compass = Compass.new()
	compass.name = "Compass"
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(compass)


func _build_minimap() -> void:
	minimap = Minimap.new()
	minimap.name = "Minimap"
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(minimap)


func _build_marker() -> void:
	marker = Control.new()
	marker.name = "ObjectiveMarker"
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.visible = false
	root.add_child(marker)

	var diamond := ColorRect.new()
	diamond.color = Color("E0B77E")
	diamond.size = Vector2(10.0, 10.0)
	diamond.position = Vector2(7.0, 0.0)
	diamond.rotation = PI * 0.25
	diamond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.add_child(diamond)

	var distance := Label.new()
	distance.name = "Distance"
	distance.text = "0 m"
	distance.add_theme_font_size_override("font_size", 12)
	distance.add_theme_color_override("font_color", Color("E0B77E"))
	distance.position = Vector2(-16.0, 13.0)
	distance.size = Vector2(56.0, 16.0)
	distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	marker.add_child(distance)


func _build_objective() -> void:
	objective_panel = PanelContainer.new()
	objective_panel.name = "ObjectivePanel"
	objective_panel.add_theme_stylebox_override("panel", _plate_style())
	objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	objective_panel.anchor_left = 1.0
	objective_panel.anchor_right = 1.0
	objective_panel.offset_left = -330.0
	objective_panel.offset_top = 18.0
	objective_panel.offset_right = -18.0
	root.add_child(objective_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	objective_panel.add_child(column)

	var kicker := Label.new()
	kicker.text = "OBJECTIVE"
	kicker.add_theme_font_size_override("font_size", 11)
	kicker.add_theme_color_override("font_color", Color("8B9B9B"))
	column.add_child(kicker)

	objective_title = Label.new()
	objective_title.text = ""
	objective_title.add_theme_font_size_override("font_size", 16)
	objective_title.add_theme_color_override("font_color", Color("F0EDE5"))
	objective_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(objective_title)

	objective_note = Label.new()
	objective_note.text = ""
	objective_note.add_theme_font_size_override("font_size", 12)
	objective_note.add_theme_color_override("font_color", Color("E0B77E"))
	column.add_child(objective_note)

	objective_panel.visible = false


func _plate_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.088, 0.114, 0.82)
	style.border_color = Color(0.55, 0.73, 0.71, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	return style


func _layout() -> void:
	if vitals == null:
		return
	var view := get_viewport().get_visible_rect().size
	vitals.position = Vector2(18.0, view.y - 214.0)
	if vitals.size.y < 10.0:
		# Before the first layout pass the panel has no height yet; the anchor does it.
		vitals.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		vitals.anchor_top = 1.0
		vitals.anchor_bottom = 1.0
		# Above the thumbstick. The stick occupies the bottom-left 148 px square, and a
		# health bar sitting on top of it is a health bar nobody reads and a stick nobody
		# can find.
		vitals.offset_left = 18.0
		vitals.offset_top = -214.0
		vitals.offset_bottom = -186.0
		vitals.offset_right = 264.0
		banner_holder.offset_top = view.y * 0.12
	if compass and compass.has_method("place"):
		# The compass centres between the minimap and the objective panel, not on the
		# screen, or it runs under the minimap at narrow widths.
		compass.place(view)
	if minimap and minimap.has_method("place"):
		minimap.place(view)


func _process(_dt: float) -> void:
	if _deferred_pause:
		_deferred_pause = false
		get_tree().paused = true
	# Layout only when the viewport actually changed shape. `_layout()` sets anchors and
	# offsets on a dozen controls; setting the same anchor every frame still marks the
	# control dirty, and the minimap's `queue_redraw` then redraws a canvas full of lines
	# sixty times a second for a map that has not moved. On the software rasteriser that
	# was most of the frame budget.
	var view := get_viewport().get_visible_rect().size
	if view != _last_view:
		_last_view = view
		_layout()
	_update_marker()
	_update_hud()
	if compass and player and compass.has_method("set_heading"):
		# Compass heading = the camera's yaw, so north on the ribbon is north in the world.
		compass.set_heading(player.camera_yaw)
		if not objective_name.is_empty():
			compass.set_objective_bearing(_bearing_from_player())


func _update_hud() -> void:
	if player == null:
		return
	if squad_label and "loadout" in player and player.loadout != null:
		var w: Dictionary = player.loadout.weapon()
		if not w.is_empty():
			weapon_label.text = String(w.get("name", "")).to_upper()
	if minimap and minimap.has_method("track"):
		minimap.track(player.global_position, player.camera_yaw)


## Screen position of the objective, or an arrow at the screen edge when it is outside
## the view. Getting this wrong is worse than no marker: a marker that sits still while
## the world turns teaches the player to ignore it.
func _update_marker() -> void:
	if marker == null or player == null or objective_name.is_empty():
		if marker:
			marker.visible = false
		return
	var cam: Camera3D = player.camera
	if cam == null:
		marker.visible = false
		return
	var view := get_viewport().get_visible_rect().size
	var distance: float = player.global_position.distance_to(objective_position)
	var to: Vector3 = objective_position - player.global_position
	# Flatten: a ground objective's marker should sit on the horizon line, not track a
	# stump three metres up.
	var flat: Vector3 = Vector3(to.x, 0.0, to.z)
	var ahead: float = flat.dot(Vector3(sin(player.camera_yaw), 0.0, cos(player.camera_yaw)))
	var behind := Vector3(sin(player.camera_yaw), 0.0, cos(player.camera_yaw))
	var on_screen: bool = cam.is_position_in_frustum(objective_position + Vector3.UP * 1.2)
	var point: Vector2 = cam.unproject_position(objective_position + Vector3.UP * 1.2)
	# The camera looks along +yaw's -Z, so "ahead" is the negative of `behind`.
	var heading_dot := ahead
	var centre: Vector2 = view * 0.5
	marker.visible = true
	var margin: float = 64.0
	if on_screen and heading_dot < 0.0:
		point.x = clampf(point.x, margin, view.x - margin)
		point.y = clampf(point.y, margin, view.y - margin)
		marker.position = point - Vector2(12.0, 0.0)
	else:
		# Off screen: park it on the edge of a ring around the centre, on the bearing.
		var dir: Vector3 = flat.normalized()
		if dir.length() < 0.01:
			dir = behind
		var flat_angle: float = atan2(dir.x, dir.z) - player.camera_yaw
		var edge := Vector2(sin(flat_angle), -cos(flat_angle))
		var radius: float = minf(view.x, view.y) * 0.34
		marker.position = centre + edge * radius - Vector2(12.0, 8.0)
	var label := marker.get_node_or_null("Distance") as Label
	if label:
		label.text = "%d m" % int(round(distance))


func _bearing_from_player() -> float:
	if player == null:
		return 0.0
	var to := objective_position - player.global_position
	return atan2(to.x, to.z)


func _on_health_changed(health: float, maximum: float) -> void:
	if health_bar == null:
		return
	health_bar.max_value = maximum
	health_bar.value = health


func _refresh_weapon() -> void:
	if player == null or ammo_label == null:
		return
	if "loadout" in player and player.loadout != null:
		var w: Dictionary = player.loadout.weapon()
		if not w.is_empty():
			weapon_label.text = String(w.get("name", "")).to_upper()
	if "loadout" in player and player.loadout != null:
		var rounds: float = player.loadout.rounds_left()
		if not is_finite(rounds):
			ammo_label.text = "--"
		else:
			ammo_label.text = "%d / %d" % [int(rounds), int(player.loadout.reserve_left())]


## Between waves: a real choice card, not a banner. Two tiles you can hit with a thumb,
## built from the wave definition so the label and the note come from the game rather than
## from the layout. This is the screen the playtest kept finding non-functional buttons on:
## `show_offer` was called from street_scene.gd and did not exist anywhere, so every wave
## cleared ended in a silent error and no choice at all.
var _offer_panel: Control = null
var _offer_buttons: Array = []

func show_offer(options: Array, pressure: Node = null) -> void:
	clear_offer()
	if options.is_empty():
		return
	var shade := ColorRect.new()
	shade.name = "OfferShade"
	shade.color = Color(0.03, 0.05, 0.07, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)
	_offer_panel = shade

	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER)
	column.anchor_left = 0.5
	column.anchor_right = 0.5
	column.anchor_top = 0.5
	column.anchor_bottom = 0.5
	column.offset_left = -330.0
	column.offset_right = 330.0
	column.offset_top = -150.0
	column.offset_bottom = 150.0
	column.add_theme_constant_override("separation", 14)
	shade.add_child(column)

	var title := Label.new()
	title.text = "STREET CLEAR"
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color("F0EDE5"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var hint := Label.new()
	hint.text = "choose before the block wakes up"
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color("8EBAB6"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(hint)

	for option in options:
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(0.0, 78.0)
		tile.add_theme_font_size_override("font_size", 21)
		tile.text = "%s\n%s" % [String(option.get("label", "continue")), String(option.get("note", ""))]
		tile.add_theme_color_override("font_color", Color("F0EDE5"))
		tile.add_theme_color_override("font_hover_color", Color("ffffff"))
		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.09, 0.13, 0.16, 0.96)
		normal.border_color = Color(0.56, 0.73, 0.71, 0.55)
		normal.set_border_width_all(1)
		normal.set_corner_radius_all(4)
		normal.content_margin_left = 18.0
		normal.content_margin_right = 18.0
		tile.add_theme_stylebox_override("normal", normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.bg_color = Color(0.15, 0.22, 0.26, 0.98)
		hover.border_color = Color(0.88, 0.72, 0.49, 0.9)
		tile.add_theme_stylebox_override("hover", hover)
		tile.add_theme_stylebox_override("pressed", hover)
		var pick: Dictionary = option
		tile.pressed.connect(func() -> void: _choose(pick, pressure))
		column.add_child(tile)
		_offer_buttons.append(tile)


func _choose(option: Dictionary, pressure: Node) -> void:
	clear_offer()
	var kind := String(option.get("kind", ""))
	if pressure == null:
		return
	if kind == "health":
		if pressure.has_method("patch_up"):
			pressure.patch_up()
		if pressure.has_method("continue_run"):
			pressure.continue_run()
	else:
		if pressure.has_method("continue_run"):
			pressure.continue_run()


func clear_offer() -> void:
	if _offer_panel != null and is_instance_valid(_offer_panel):
		_offer_panel.queue_free()
	_offer_panel = null
	_offer_buttons.clear()


func show_banner(title: String, note: String = "") -> void:
	if banner_holder == null:
		return
	banner.text = title
	banner_note.text = note
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	banner_holder.modulate.a = 1.0
	_banner_tween = create_tween()
	# Long enough to read on a phone at arm's length while walking, which is the whole
	# point of a checkpoint title.
	_banner_tween.tween_interval(4.0)
	_banner_tween.tween_property(banner_holder, "modulate:a", 0.0, 1.2)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE):
		_open_pause()


## Pause: the menu the game did not have. Everything stops, the world dims behind it,
## and resume puts the player back exactly where they were.
## The public way in, for the touch layer: a toggle, because the same button is the way out.
##
## It was `_open_pause()` alone, which returns immediately when a menu already exists - so on
## a phone the menu button opened the menu and then could never close it, and the only way
## back to the game was to quit it.
func open_menu() -> void:
	if _paused_menu != null:
		close_pause()
		return
	_open_pause()


func _open_pause() -> void:
	if _paused_menu != null:
		return
	_paused_menu = PauseMenu.new()
	# Into the HUD's own root Control. The HUD already draws its objective card, banner and
	# vitals from there, so this is the one surface known to be visible; the menu was a
	# CanvasLayer before and never appeared on screen at any layer.
	# Sibling of the HUD, not a child of its Control root: a CanvasLayer parented inside
	# another layer's Control tree does not get its own layer honoured.
	var host: Node = get_parent()
	add_child(_paused_menu)
	# The HUD root ignores the mouse so gameplay input passes through it; a menu inside an
	# ignore-filter parent still inherits the filter for input purposes, which would make
	# every item unclickable. Say explicitly that this subtree takes input.
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	# Pause on the *next* frame, not this one.
	#
	# Pausing in the same frame the menu is added means the tree is already paused when the
	# renderer walks it, and the menu never gets its first draw - it existed, sized, at the
	# top of the draw order, and was invisible. Deferring one frame lets it draw once; after
	# that it only has to keep drawing, which a `PROCESS_MODE_ALWAYS` node does.
	get_tree().paused = true


func close_pause() -> void:
	if _paused_menu == null:
		return
	_paused_menu.queue_free()
	_paused_menu = null
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
