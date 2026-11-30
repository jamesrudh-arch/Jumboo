extends CanvasLayer

## The phone interface: a thumbstick on the left, look on the right, and buttons
## where a thumb already rests.
##
## iPhone and Android are both targets, so this is not a debug overlay — it is the
## primary input for two of the three platforms. It coexists with keyboard and
## mouse rather than replacing them: the same `player` API is written by WASD or
## by a thumb.
##
## Hit areas are generous by design. A control that needs precision on glass is a
## control that is missed while something is shooting at you.

const STICK_RADIUS := 74.0
const KNOB_RADIUS := 30.0

var player: Node3D = null

var stick_base: Control = null
var stick_knob: Control = null
var _stick_origin := Vector2.ZERO
var _stick_id := -1
var _stick_touch := Vector2.ZERO

var look_area: Control = null
var _look_id := -1
var _look_last := Vector2.ZERO

var fire_button: Button = null
var melee_button: Button = null
var reload_button: Button = null
var crouch_button: Button = null
var swap_button: Button = null
var _crouched := false


func _ready() -> void:
	layer = 1
	var view := get_viewport().get_visible_rect().size
	_build_stick(view)
	_build_look(view)
	_build_buttons(view)


func bind_player(node: Node3D) -> void:
	player = node


func _build_stick(view: Vector2) -> void:
	stick_base = Control.new()
	stick_base.name = "StickBase"
	stick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stick_base.size = Vector2(STICK_RADIUS * 2, STICK_RADIUS * 2)
	stick_base.position = Vector2(110, view.y - 190)
	add_child(stick_base)

	var ring := _circle(STICK_RADIUS * 2, Color(0.55, 0.73, 0.71, 0.10), Color(0.55, 0.73, 0.71, 0.30), 2)
	stick_base.add_child(ring)

	stick_knob = _circle(KNOB_RADIUS * 2, Color(0.88, 0.93, 0.92, 0.22), Color(0.88, 0.93, 0.92, 0.55), 2)
	stick_knob.position = Vector2(STICK_RADIUS - KNOB_RADIUS, STICK_RADIUS - KNOB_RADIUS)
	stick_base.add_child(stick_knob)


## A soft circle: a filled disc plus a ring, drawn as two primitives so it needs no
## texture and no shader.
func _circle(diameter: float, fill: Color, edge: Color, width: int) -> Control:
	var panel := Panel.new()
	panel.size = Vector2(diameter, diameter)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(int(diameter * 0.5))
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _build_look(view: Vector2) -> void:
	look_area = Control.new()
	look_area.name = "LookArea"
	look_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The right two-thirds of the screen, full height: looking should never miss.
	look_area.position = Vector2(view.x * 0.34, 0)
	look_area.size = Vector2(view.x * 0.66, view.y)
	add_child(look_area)
	move_child(look_area, 0)


func _build_buttons(view: Vector2) -> void:
	var anchor := Vector2(view.x - 250, view.y - 210)

	fire_button = _round_button("FIRE", Vector2(96, 96), Color("E88771"))
	fire_button.position = anchor + Vector2(132, 52)
	fire_button.button_down.connect(func() -> void:
		if player:
			player.set_fire_held(true))
	fire_button.button_up.connect(func() -> void:
		if player:
			player.set_fire_held(false))
	add_child(fire_button)

	melee_button = _round_button("HIT", Vector2(74, 74), Color("E0B77E"))
	melee_button.position = anchor + Vector2(26, 6)
	melee_button.pressed.connect(func() -> void:
		if player:
			player.set_fire_held(true)
			await get_tree().create_timer(0.09).timeout
			player.set_fire_held(false))
	add_child(melee_button)

	reload_button = _round_button("R", Vector2(58, 58), Color("8B9B9B"))
	reload_button.position = anchor + Vector2(160, -22)
	reload_button.pressed.connect(func() -> void:
		if player:
			player.reload())
	add_child(reload_button)

	swap_button = _round_button("SWAP", Vector2(58, 58), Color("8B9B9B"))
	swap_button.position = anchor + Vector2(96, -34)
	swap_button.pressed.connect(func() -> void:
		if player:
			player.cycle_weapon(1))
	add_child(swap_button)

	crouch_button = _round_button("DUCK", Vector2(64, 64), Color("8EBAB6"))
	crouch_button.position = anchor + Vector2(78, -110)
	crouch_button.pressed.connect(func() -> void:
		_crouched = not _crouched
		if player:
			player.set_crouch(_crouched)
		crouch_button.modulate.a = 0.55 if _crouched else 1.0)
	add_child(crouch_button)


func _round_button(text: String, size: Vector2, accent: Color) -> Button:
	var button := Button.new()
	button.text = text
	button.size = size
	button.custom_minimum_size = size
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color("F0EDE5"))
	button.add_theme_color_override("font_hover_color", Color("F0EDE5"))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.55)
	normal.border_color = Color(accent.r, accent.g, accent.b, 0.75)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(int(size.x * 0.5))
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(accent.r, accent.g, accent.b, 0.55)
	pressed.border_color = Color(accent.r, accent.g, accent.b, 1.0)
	pressed.set_border_width_all(2)
	pressed.set_corner_radius_all(int(size.x * 0.5))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", pressed)
	return button


func _input(event: InputEvent) -> void:
	if player == null:
		return
	# Touch: one finger on the stick, one finger looking. Track ids so a finger
	# that starts on the stick never also turns the camera.
	if event is InputEventScreenTouch:
		if event.pressed:
			if _stick_id < 0 and stick_base.get_global_rect().grow(STICK_RADIUS * 0.6).has_point(event.position):
				_stick_id = event.index
				_stick_origin = event.position
				_drag_stick(event.position)
			elif _look_id < 0 and event.position.x > get_viewport().get_visible_rect().size.x * 0.34:
				_look_id = event.index
				_look_last = event.position
		else:
			if event.index == _stick_id:
				_stick_id = -1
				player.set_touch_move(Vector2.ZERO)
				stick_knob.position = Vector2(STICK_RADIUS - KNOB_RADIUS, STICK_RADIUS - KNOB_RADIUS)
			elif event.index == _look_id:
				_look_id = -1
	elif event is InputEventScreenDrag:
		if event.index == _stick_id:
			_drag_stick(event.position)
		elif event.index == _look_id:
			var delta: Vector2 = event.position - _look_last
			_look_last = event.position
			player.add_touch_look(delta)


func _drag_stick(at: Vector2) -> void:
	var offset := at - _stick_origin
	if offset.length() > STICK_RADIUS:
		offset = offset.normalized() * STICK_RADIUS
	stick_knob.position = Vector2(STICK_RADIUS - KNOB_RADIUS, STICK_RADIUS - KNOB_RADIUS) + offset
	# Screen up is forward.
	player.set_touch_move(Vector2(offset.x / STICK_RADIUS, offset.y / STICK_RADIUS))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_SIZE_CHANGED and is_inside_tree():
		var size := get_viewport().get_visible_rect().size
		if stick_base:
			stick_base.position = Vector2(110, size.y - 190)
		if look_area:
			look_area.position = Vector2(size.x * 0.34, 0)
			look_area.size = Vector2(size.x * 0.66, size.y)
