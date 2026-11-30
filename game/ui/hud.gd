extends CanvasLayer

## The interface. Built in code so it has no scene to fall out of sync with.
##
## Design constraints from canon: readable at arm's length on a phone, speaker
## labels on dialogue, captions available with sound muted, and no modal tutorial
## wall. Everything is text on a dark plate, because a night street is already
## busy and the HUD must not compete with it.

const Arsenal = preload("res://combat/arsenal.gd")

var player: Node3D = null

var root: Control = null
var health_bar: ProgressBar = null
var health_label: Label = null
var weapon_label: Label = null
var ammo_label: Label = null
var banner: Label = null
var banner_note: Label = null
var crosshair: Control = null
var offer_panel: PanelContainer = null
var offer_list: VBoxContainer = null
var _pressure: Node = null
var _banner_tween: Tween = null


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
	_build_offer_panel()


func bind_player(node: Node3D) -> void:
	player = node
	if player.has_signal("health_changed"):
		player.health_changed.connect(_on_health_changed)
	if player.has_signal("weapon_changed"):
		player.weapon_changed.connect(func(_w: Dictionary) -> void: _refresh_weapon())
	_on_health_changed(player.health, player.max_health)
	_refresh_weapon()


func _build_vitals() -> void:
	var plate := PanelContainer.new()
	plate.set_anchors_preset(Control.PRESET_TOP_LEFT)
	plate.position = Vector2(18, 18)
	plate.add_theme_stylebox_override("panel", _plate_style())
	root.add_child(plate)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	plate.add_child(column)

	health_label = Label.new()
	health_label.text = "MARCUS"
	health_label.add_theme_font_size_override("font_size", 13)
	health_label.add_theme_color_override("font_color", Color("8EBAB6"))
	column.add_child(health_label)

	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(190, 10)
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("E0B77E")
	fill.set_corner_radius_all(2)
	var back := StyleBoxFlat.new()
	back.bg_color = Color("10171D")
	back.set_corner_radius_all(2)
	health_bar.add_theme_stylebox_override("fill", fill)
	health_bar.add_theme_stylebox_override("background", back)
	column.add_child(health_bar)


func _build_weapon_readout() -> void:
	var plate := PanelContainer.new()
	plate.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	plate.set_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	plate.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	plate.position = Vector2(-18, -18)
	plate.add_theme_stylebox_override("panel", _plate_style())
	root.add_child(plate)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_END
	plate.add_child(column)

	weapon_label = Label.new()
	weapon_label.text = "FISTS"
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	weapon_label.add_theme_font_size_override("font_size", 16)
	weapon_label.add_theme_color_override("font_color", Color("F0EDE5"))
	column.add_child(weapon_label)

	ammo_label = Label.new()
	ammo_label.text = ""
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_label.add_theme_font_size_override("font_size", 26)
	ammo_label.add_theme_color_override("font_color", Color("E0B77E"))
	column.add_child(ammo_label)


func _build_banner() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_CENTER_TOP)
	column.set_offsets_preset(Control.PRESET_CENTER_TOP)
	column.position = Vector2(0, 90)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(column)

	banner = Label.new()
	banner.text = ""
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 22)
	banner.add_theme_color_override("font_color", Color("F0EDE5"))
	banner.modulate.a = 0.0
	column.add_child(banner)

	banner_note = Label.new()
	banner_note.text = ""
	banner_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_note.add_theme_font_size_override("font_size", 13)
	banner_note.add_theme_color_override("font_color", Color("8B9B9B"))
	banner_note.modulate.a = 0.0
	column.add_child(banner_note)


func _build_crosshair() -> void:
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(crosshair)
	for offset in [Vector2(-9, 0), Vector2(9, 0), Vector2(0, -9), Vector2(0, 9)]:
		var tick := ColorRect.new()
		tick.color = Color("F0EDE5")
		tick.size = Vector2(2, 2) if offset.x != 0 else Vector2(2, 2)
		tick.position = offset - Vector2(1, 1)
		tick.color.a = 0.75
		crosshair.add_child(tick)


func _build_offer_panel() -> void:
	offer_panel = PanelContainer.new()
	offer_panel.set_anchors_preset(Control.PRESET_CENTER)
	offer_panel.set_offsets_preset(Control.PRESET_CENTER)
	offer_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	offer_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	offer_panel.add_theme_stylebox_override("panel", _plate_style())
	offer_panel.visible = false
	root.add_child(offer_panel)

	offer_list = VBoxContainer.new()
	offer_list.add_theme_constant_override("separation", 8)
	offer_panel.add_child(offer_list)


func _plate_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.09, 0.11, 0.82)
	style.border_color = Color(0.55, 0.73, 0.71, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _on_health_changed(health: float, maximum: float) -> void:
	if health_bar:
		health_bar.max_value = maximum
		health_bar.value = health
	if health_label:
		health_label.text = "MARCUS  %d" % int(round(health))


func _refresh_weapon() -> void:
	if player == null or player.loadout == null:
		return
	var weapon: Dictionary = player.loadout.weapon()
	weapon_label.text = String(weapon["name"]).to_upper()
	var ammo: float = player.loadout.rounds_left()
	if is_inf(ammo):
		ammo_label.text = ""
	else:
		ammo_label.text = "%d / %d" % [int(ammo), int(player.loadout.reserve_left())]
	if crosshair:
		crosshair.visible = String(weapon["mode"]) != "melee"
	# The readout is polled too, because a fire consumes a round without raising a
	# signal and the ammo count must not lag the trigger.
	set_process(true)


func _process(_dt: float) -> void:
	if player == null or player.loadout == null:
		return
	var ammo: float = player.loadout.rounds_left()
	if not is_inf(ammo):
		var text := "%d / %d" % [int(ammo), int(player.loadout.reserve_left())]
		if ammo_label.text != text:
			ammo_label.text = text
	if player.feel and crosshair:
		var spread: float = player.feel.offset.length() * 10.0
		crosshair.scale = Vector2.ONE * (1.0 + spread)


func show_banner(title: String, note: String = "") -> void:
	banner.text = title
	banner_note.text = note
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(banner, "modulate:a", 1.0, 0.35)
	_banner_tween.tween_property(banner_note, "modulate:a", 1.0, 0.5)
	_banner_tween.chain().tween_interval(2.4)
	_banner_tween.chain().set_parallel(true)
	_banner_tween.tween_property(banner, "modulate:a", 0.0, 0.9)
	_banner_tween.tween_property(banner_note, "modulate:a", 0.0, 0.9)


## The between-wave offer. Press the number keys, or tap a row.
func show_offer(options: Array, pressure: Node) -> void:
	_pressure = pressure
	for child in offer_list.get_children():
		child.queue_free()
	var heading := Label.new()
	heading.text = "THE STREET HOLDS ITS BREATH"
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", Color("8EBAB6"))
	offer_list.add_child(heading)

	for i in options.size():
		var option: Dictionary = options[i]
		var row := Button.new()
		row.text = "%d   %s  ·  %s" % [i + 1, option["label"], option.get("note", "")]
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size = Vector2(340, 44)
		row.add_theme_font_size_override("font_size", 15)
		row.pressed.connect(_choose.bind(option))
		offer_list.add_child(row)

	var hint := Label.new()
	hint.text = "1–%d, or tap" % options.size()
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color("8B9B9B"))
	offer_list.add_child(hint)
	offer_panel.visible = true


func _choose(option: Dictionary) -> void:
	if player:
		match String(option["kind"]):
			"health":
				player.heal(25.0)
			"ammo":
				player.resolver.reload()
			"weapon":
				player.loadout.raise_tier(99)
	offer_panel.visible = false
	if _pressure and _pressure.has_method("continue_run"):
		_pressure.continue_run()


func _unhandled_input(event: InputEvent) -> void:
	if not offer_panel.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_choose({"kind": "wave"})
			KEY_2:
				_choose({"kind": "health"})
			KEY_3:
				_choose({"kind": "ammo"})
