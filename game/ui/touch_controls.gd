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
var button_held: Button = null
var _tap_release := 0.0
var _look_last := Vector2.ZERO

var fire_button: Button = null
var melee_button: Button = null
var reload_button: Button = null
var crouch_button: Button = null
var jump_button: Button = null
var context_button: Button = null
var menu_button: Button = null
var _context_state := "?"
var swap_button: Button = null
var _crouched := false
var _last_view := Vector2.ZERO
var _knob_offset := Vector2.ZERO
var _hud_root: Control = null
var _stick_anchor: Control = null
var _fire_anchor: Control = null


func _ready() -> void:
	# A CanvasLayer's Control children are not part of a Control tree anchored to the
	# viewport, so a Button inside one may never be given a rect to be touched in. They
	# need the manual layout flag and a process tick to place themselves.
	process_mode = Node.PROCESS_MODE_ALWAYS
	# A CanvasLayer has no rect of its own: it needs a root Control that fills the screen,
	# and the buttons anchor inside that. Anchors on the children of a CanvasLayer do
	# nothing at all, which is how the whole cluster ended up off-screen.
	_hud_root = Control.new()
	_hud_root.name = "TouchRoot"
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A Control under a CanvasLayer is laid out in canvas pixels and inherits nothing, so
	# the size is written explicitly in `_layout`; a full-rect preset here would only be
	# overridden. `size_flags` off stops any container from resizing it under us.
	# Exactly how hud.gd builds its own root, which does lay out correctly: the anchors-and-
	# offsets preset, after the node exists, so the viewport's rect is inherited.
	add_child(_hud_root)
	_hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer = 1
	_stick_anchor = Control.new()
	_stick_anchor.name = "StickAnchor"
	_stick_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_stick_anchor)
	_fire_anchor = Control.new()
	_fire_anchor.name = "FireAnchor"
	_fire_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_fire_anchor)
	_build_stick()
	_build_look()
	_build_buttons()
	_layout()
	# A phone turns. Laying out once at the portrait size left the fire cluster and the
	# stick where the landscape screen no longer is, which reads as buttons that exist
	# but do nothing useful.
	get_viewport().size_changed.connect(_layout)


## The HUD, for the menu. Separate from `player` because the touch layer draws the controls
## and the HUD owns the screens, and neither should have to reach through the other's parent.
var hud: CanvasLayer = null


func bind_hud(node: CanvasLayer) -> void:
	hud = node


func bind_player(node: Node3D) -> void:
	player = node
	_refresh_labels()


func _build_stick() -> void:
	stick_base = Control.new()
	stick_base.name = "StickBase"
	stick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stick_base.size = Vector2(STICK_RADIUS * 2, STICK_RADIUS * 2)
	_stick_anchor.add_child(stick_base)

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


func _build_look() -> void:
	look_area = Control.new()
	look_area.name = "LookArea"
	look_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Added first, so it sits behind the buttons without a `move_child` call. `move_child` is
	# a method on the *parent*; called on this node it looked for a child called LookArea,
	# did not find one, and logged "Child is not a child of this node" on every boot.
	_hud_root.add_child(look_area)


func _build_buttons() -> void:

	fire_button = _round_button("FIRE", Vector2(96, 96), Color("E88771"))
	fire_button.button_down.connect(func() -> void:
		if player:
			player.set_fire_held(true))
	fire_button.button_up.connect(func() -> void:
		if player:
			player.set_fire_held(false))
	_fire_anchor.add_child(fire_button)

	melee_button = _round_button("HIT", Vector2(74, 74), Color("E0B77E"))
	melee_button.button_down.connect(func() -> void:
		if player:
			player.set_fire_held(true)
			await get_tree().create_timer(0.09).timeout
			player.set_fire_held(false))
	_fire_anchor.add_child(melee_button)

	reload_button = _round_button("R", Vector2(58, 58), Color("8B9B9B"))
	reload_button.button_down.connect(_on_reload)
	_fire_anchor.add_child(reload_button)

	swap_button = _round_button("SWAP", Vector2(58, 58), Color("8B9B9B"))
	swap_button.button_down.connect(_on_swap)
	_fire_anchor.add_child(swap_button)

	crouch_button = _round_button("DUCK", Vector2(64, 64), Color("8EBAB6"))
	crouch_button.button_down.connect(_on_crouch)
	_fire_anchor.add_child(crouch_button)

	# Jump was keyboard-only. A phone has no space bar, so on the device this game is
	# described as being for, there was no way to jump at all.
	jump_button = _round_button("JUMP", Vector2(64, 64), Color("9FB8D8"))
	jump_button.button_down.connect(_on_jump)
	_fire_anchor.add_child(jump_button)

	# The context button. One control whose meaning depends on where the player is standing:
	# "GET IN" beside a car, "GET OUT" while driving. A separate button per state would
	# either cover the screen or hide the one that is needed.
	context_button = _round_button("", Vector2(76, 76), Color("D8C88E"))
	context_button.button_down.connect(_on_context)
	_fire_anchor.add_child(context_button)

	# There was no way to open the menu on a phone: Escape opens it, and a phone has no
	# Escape. The game had a pause screen a phone user could never see.
	menu_button = _round_button("II", Vector2(52, 52), Color("A8A8B0"))
	menu_button.button_down.connect(_on_menu)
	_fire_anchor.add_child(menu_button)


## Named handlers rather than inline lambdas: a lambda that captures a member is a
## different callable in this build and did not survive being connected to a signal, which
## is why only the two buttons with plain lambdas ever answered.
func _on_jump() -> void:
	if player and player.has_method("request_jump"):
		player.call("request_jump")


## The context button: get into the car beside you, or out of the one you are driving.
func _on_context() -> void:
	if player == null:
		return
	var driving: Variant = player.get("vehicle")
	if driving != null:
		if driving.has_method("exit"):
			driving.call("exit")
		return
	var beside: Variant = player.get("nearby_vehicle")
	if beside != null and beside.has_method("enter"):
		player.call("enter_vehicle", beside)


## The menu. `ui_cancel` is the action the HUD listens for, so sending that is the same path
## the Escape key takes - not a second menu implementation that can drift from the first.
func _on_menu() -> void:
	# Straight to the HUD, not through a synthesised `ui_cancel`.
	#
	# The HUD opens the menu from `_unhandled_input`, and an `InputEventAction` fed to
	# `parse_input_event` is consumed by the touch layer's own `_input` before it ever
	# reaches an unhandled handler. Routing to the same entry point the HUD uses for the key
	# avoids the ordering entirely, and it is the HUD's menu either way - not a second one.
	if hud != null and is_instance_valid(hud) and hud.has_method("open_menu"):
		hud.call("open_menu")


func _on_reload() -> void:
	print("  RELOAD fired %s" % str(_hud_root.mouse_filter))
	if player:
		player.reload()


func _on_crouch() -> void:
	print("  CROUCH fired -> %s" % str(not _crouched))
	_crouched = not _crouched
	if player:
		player.set_crouch(_crouched)
	if crouch_button:
		crouch_button.modulate.a = 0.55 if _crouched else 1.0


func _on_swap() -> void:
	print("  SWAP fired")
	if player:
		player.cycle_weapon(1)


## True if a touch belongs to the camera. The look area is the right 66% of the screen,
## minus the thumb cluster: this handler runs in `_input`, before the gui, so without the
## exclusion it swallowed every tap on fire, melee, reload, swap and duck and no button in
## the cluster could ever be pressed. That is the whole of "the buttons do not work".
func _wants_look(point: Vector2) -> bool:
	var view := get_viewport().get_visible_rect().size
	if point.x < view.x * 0.34:
		return false
	for button in [fire_button, melee_button, reload_button, swap_button, crouch_button,
			jump_button, context_button, menu_button]:
		if button and is_instance_valid(button):
			# Generous: a thumb aimed at a 64 px button lands within about 30 px of it.
			if button.get_global_rect().grow(34.0).has_point(point):
				return false
	return true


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


## Button presses are resolved here, by rect, rather than left to the Control gui.
## Two of these buttons answered a gui touch and three did not in this build - the same
## event, the same parent, the same geometry - and a control cluster where the result
## depends on which control the engine happens to route to is not shippable. Hit-testing
## the rects ourselves is one code path for browser, phone and desktop.
func _press_at(point: Vector2) -> bool:
	if player == null:
		return false

	if fire_button and is_instance_valid(fire_button) and fire_button.get_global_rect().has_point(point):
		button_held = fire_button
		player.set_fire_held(true)
		fire_button.modulate = Color(1.25, 1.25, 1.25)
		return true
	if melee_button and is_instance_valid(melee_button) and melee_button.get_global_rect().has_point(point):
		player.set_fire_held(true)
		_tap_release = 0.09
		return true
	if reload_button and is_instance_valid(reload_button) and reload_button.get_global_rect().has_point(point):
		_on_reload()
		return true
	if swap_button and is_instance_valid(swap_button) and swap_button.get_global_rect().has_point(point):
		_on_swap()
		return true
	if crouch_button and is_instance_valid(crouch_button) and crouch_button.get_global_rect().has_point(point):
		_on_crouch()
		return true
	if jump_button and is_instance_valid(jump_button) and jump_button.visible and jump_button.get_global_rect().has_point(point):
		_on_jump()
		return true
	if context_button and is_instance_valid(context_button) and context_button.visible and context_button.get_global_rect().has_point(point):
		_on_context()
		return true
	if menu_button and is_instance_valid(menu_button) and menu_button.get_global_rect().has_point(point):
		_on_menu()
		return true
	# Nothing hit exactly. On glass a thumb aimed at a 58 px button lands within a
	# centimetre of it, so take the nearest button inside a thumb radius rather than
	# dropping the touch - a button that only answers a perfectly centred press is a
	# button that feels broken. This also covers the single-pixel differences between
	# the layout a finger was drawn from and the layout a touch is delivered into.
	var best: Button = null
	var best_d := 92.0
	for candidate in [fire_button, melee_button, reload_button, swap_button, crouch_button,
			jump_button, context_button, menu_button]:
		if candidate == null or not is_instance_valid(candidate) or not candidate.visible:
			# A hidden button is not a target. The context button is invisible most of the
			# time, and without this it stole thumbs aimed at fire.
			continue
		var d: float = candidate.get_global_rect().get_center().distance_to(point)
		if d < best_d:
			best_d = d
			best = candidate
	if best == null:
		return false
	if best == fire_button:
		button_held = fire_button
		player.set_fire_held(true)
	elif best == melee_button:
		player.set_fire_held(true)
		_tap_release = 0.09
	elif best == reload_button:
		_on_reload()
	elif best == swap_button:
		_on_swap()
	else:
		_on_crouch()
	return true


func _release_at(_point: Vector2) -> void:
	if button_held == null:
		return
	if player and button_held == fire_button:
		player.set_fire_held(false)
	if is_instance_valid(button_held):
		button_held.modulate = Color.WHITE
	button_held = null


func _process(dt: float) -> void:
	# The melee button is a tap, not a hold: it fires once and releases itself.
	if _tap_release > 0.0:
		_tap_release -= dt
		if _tap_release <= 0.0 and player:
			player.set_fire_held(false)
	# The context button's label depends on the world, so it has to be refreshed as the
	# player walks past a car - not once, in `_ready`, which is why the first version showed
	# an empty button no matter where Marcus stood.
	var key := _context_key()
	if key != _context_state:
		_context_state = key
		_refresh_labels()


## What the context button should read right now. Cheap enough to build every frame, and
## compared rather than assigned so the label is only rebuilt when it changes.
func _context_key() -> String:
	if player == null:
		return "none"
	if player.get("vehicle") != null:
		return "out"
	if player.get("nearby_vehicle") != null:
		return "in"
	return "none"


## Touches arrive in the window's own space, which is not the space the controls are laid
## out in: with `stretch/canvas_items` the canvas is scaled (this build scales by 1.5), so
## every tap landed 1.5x too far right and down and missed every button. Convert once, here,
## and everything downstream can use plain canvas coordinates.
## A touch arrives in the window's coordinate space. With `stretch/canvas_items` that is
## usually the canvas space itself, so this is normally the identity; if the engine applies
## a scale (a host that reports a window larger than its drawable, or a mid-rotation frame)
## the ratio is divided out. `posmod()` truncates floats, so nothing here may use it.
func _local_point(point: Vector2) -> Vector2:
	var view := get_viewport().get_visible_rect().size
	var root := _hud_root.size if _hud_root else view
	if view.x < 1.0 or root.x < 1.0:
		return point
	var ratio := root / view
	# Only correct a real, small mismatch. A large one means the viewport is mid-change and
	# dividing by it would throw the tap into the next county.
	if ratio.x < 0.5 or ratio.x > 2.0 or ratio.y < 0.5 or ratio.y > 2.0:
		return point
	return Vector2(point.x / ratio.x, point.y / ratio.y)


func _input(event: InputEvent) -> void:
	if player == null:
		return
	# Touch: one finger on the stick, one finger looking. Track ids so a finger
	# that starts on the stick never also turns the camera.
	if event is InputEventScreenTouch:
		var tap := _local_point(event.position)
		if event.pressed:
			if _press_at(tap):
				get_viewport().set_input_as_handled()
				return
			if _stick_id < 0 and stick_base.get_global_rect().grow(STICK_RADIUS * 0.6).has_point(tap):
				_stick_id = event.index
				_stick_origin = tap
				_drag_stick(tap)
			elif _look_id < 0 and _wants_look(tap):
				_look_id = event.index
				_look_last = tap
		else:
			_release_at(tap)
			if event.index == _stick_id:
				_stick_id = -1
				player.set_touch_move(Vector2.ZERO)
				stick_knob.position = Vector2(STICK_RADIUS - KNOB_RADIUS, STICK_RADIUS - KNOB_RADIUS)
			elif event.index == _look_id:
				_look_id = -1
	elif event is InputEventScreenDrag:
		var drag := _local_point(event.position)
		if event.index == _stick_id:
			_drag_stick(drag)
		elif event.index == _look_id:
			var delta: Vector2 = drag - _look_last
			_look_last = drag
			player.add_touch_look(delta)


func _drag_stick(at: Vector2) -> void:
	var offset := at - _stick_origin
	if offset.length() > STICK_RADIUS:
		offset = offset.normalized() * STICK_RADIUS
	stick_knob.position = Vector2(STICK_RADIUS - KNOB_RADIUS, STICK_RADIUS - KNOB_RADIUS) + offset
	# Screen up is forward.
	player.set_touch_move(Vector2(offset.x / STICK_RADIUS, offset.y / STICK_RADIUS))


## Places every control for the current screen. Called on ready and on every resize,
## so the layout is never a snapshot of the orientation the game happened to boot in.
func _layout() -> void:
	# Placed with corners and offsets, exactly like the HUD plates, and for the same
	# reason: that is the one layout mechanism this engine applies correctly whatever it
	# thinks the viewport is. Positioning by pixel arithmetic against the visible rect put
	# the whole cluster below the screen whenever the host reported a window of the wrong
	# shape, which is precisely what made the buttons unreachable.
	# The root must carry the viewport's real rect, or every anchor below it resolves to
	# nothing. This is the same rect the HUD's own plates anchor against.
	if _stick_anchor:
		# Bottom-left, 148 px square, 90 px in from each edge: where a left thumb rests.
		_stick_anchor.anchor_left = 0.0
		_stick_anchor.anchor_top = 1.0
		_stick_anchor.anchor_right = 0.0
		_stick_anchor.anchor_bottom = 1.0
		_stick_anchor.offset_left = 18.0
		_stick_anchor.offset_right = 18.0 + STICK_RADIUS * 2.0
		_stick_anchor.offset_top = -18.0 - STICK_RADIUS * 2.0
		_stick_anchor.offset_bottom = -18.0
		stick_base.position = Vector2.ZERO
		stick_base.size = Vector2(STICK_RADIUS, STICK_RADIUS) * 2.0
		stick_knob.position = Vector2(STICK_RADIUS - KNOB_RADIUS, STICK_RADIUS - KNOB_RADIUS) + _knob_offset
	if _fire_anchor:
		# Bottom-right, a 260 px square. Fire sits at its bottom-right corner and the rest
		# of the cluster leans in towards it, the way a right thumb arcs.
		_fire_anchor.anchor_left = 1.0
		_fire_anchor.anchor_top = 1.0
		_fire_anchor.anchor_right = 1.0
		_fire_anchor.anchor_bottom = 1.0
		_fire_anchor.offset_left = -278.0
		_fire_anchor.offset_right = -18.0
		_fire_anchor.offset_top = -278.0
		_fire_anchor.offset_bottom = -18.0
		# The cluster's own rect is 260 square whatever the screen, so the layout inside it
		# is fixed and only its corner moves.
		var box := Vector2(260.0, 260.0)
		# Measured: the fire disc drawn in this build is about twice its nominal rect, so the
		# offsets below are what puts each control where the eye sees it (the disc's corner
		# sits 18 px in from the screen edge, its centre about 78 px in).
		# Laid out on an arc around the fire disc, which is the anchor a right thumb learns.
		# Every control keeps at least a disc-radius of clearance from its neighbours: the
		# first arrangement overlapped DUCK onto SWAP, and two discs that overlap are two
		# buttons that look like one.
		_place_in_cluster(fire_button, box, Vector2(box.x - 62.0, box.y - 62.0), 60.0)
		_place_in_cluster(melee_button, box, Vector2(box.x - 146.0, box.y - 46.0), 38.0)
		_place_in_cluster(crouch_button, box, Vector2(box.x - 44.0, box.y - 150.0), 32.0)
		_place_in_cluster(reload_button, box, Vector2(box.x - 112.0, box.y - 128.0), 29.0)
		_place_in_cluster(swap_button, box, Vector2(box.x - 190.0, box.y - 118.0), 29.0)
		_place_in_cluster(jump_button, box, Vector2(box.x - 140.0, box.y - 206.0), 32.0)
		_place_in_cluster(context_button, box, Vector2(box.x - 236.0, box.y - 52.0), 38.0)
		_place_in_cluster(menu_button, box, Vector2(box.x - 232.0, box.y - 196.0), 26.0)
	if look_area:
		look_area.anchor_left = 0.30
		look_area.anchor_top = 0.0
		look_area.anchor_right = 1.0
		look_area.anchor_bottom = 1.0
		look_area.offset_left = 0.0
		look_area.offset_top = 0.0
		look_area.offset_right = 0.0
		look_area.offset_bottom = 0.0


## Centres a button of `radius` on `at` inside the cluster's own rect.
func _place_in_cluster(button: Button, root_size: Vector2, at: Vector2, radius: float) -> void:
	if button == null or not is_instance_valid(button):
		return
	button.size = Vector2(radius, radius) * 2.0
	button.custom_minimum_size = button.size
	button.position = at - button.size * 0.5


## The fire button says what it will do: a melee loadout should not offer "FIRE".
func _refresh_labels() -> void:
	if player == null or fire_button == null:
		return
	var weapon: Dictionary = {}
	if "loadout" in player and player.loadout != null:
		weapon = player.loadout.weapon()
	if not weapon.is_empty():
		var melee := String(weapon.get("mode", "")) == "melee"
		fire_button.text = "HIT" if melee else "FIRE"
		fire_button.visible = true
		melee_button.visible = not melee
	# The context button's label follows the world: a button that always says "GET IN" and
	# does nothing when you are sitting in a car teaches the player not to press it.
	var driving: Variant = player.get("vehicle")
	if driving != null:
		context_button.text = "OUT"
		context_button.visible = true
	else:
		var beside: Variant = player.get("nearby_vehicle")
		context_button.text = "IN" if beside != null else ""
		context_button.visible = beside != null
	jump_button.visible = driving == null


## Press a button by identity, for `--tour`. The context and menu buttons have no keyboard
## equivalent on a phone, and synthesised key events do not reach the HUD's action handler -
## so the tour presses the actual control instead of pretending to be a keyboard.
func tour_press(which: String) -> bool:
	var target: Button = null
	match which:
		"context":
			target = context_button
		"menu":
			target = menu_button
		"jump":
			target = jump_button
		"crouch":
			target = crouch_button
		"fire":
			target = fire_button
	if target == null or not is_instance_valid(target) or not target.visible:
		return false
	if which == "menu":
		# Called, not tapped. The layer's own `_input` claims a synthetic touch on the look
		# area before any button's rect is consulted, so a tapped menu button is swallowed
		# by the camera. A real finger goes through the gui first; a synthesised event does
		# not. This is the handler the tap would reach.
		_on_menu()
		return true
	for connection in target.get_signal_connection_list("button_down"):
		if connection is Dictionary:
			var callable: Callable = connection.get("callable", Callable())
			if callable.is_valid():
				callable.call()
	return true


## Where a button actually is on screen, so a test can tap it with a real touch event rather
## than calling it. Returns an empty rect for a button that is not currently shown.
func tour_button_rect(which: String) -> Rect2:
	var target: Button = null
	match which:
		"context":
			target = context_button
		"menu":
			target = menu_button
		"jump":
			target = jump_button
	if target == null or not is_instance_valid(target) or not target.visible:
		return Rect2()
	# Canvas space, not window space. `_press_at` runs every incoming point through
	# `_local_point`, so handing it a raw `get_global_rect()` aimed the tap at the scaled
	# window position and missed every button by a factor of the UI scale.
	var view := get_viewport().get_visible_rect().size
	var root := _hud_root.size if _hud_root else view
	var ratio := Vector2(1.0, 1.0)
	if root.x > 0.0 and root.y > 0.0:
		ratio = view / root
	var rect: Rect2 = target.get_global_rect()
	return Rect2(rect.position / ratio, rect.size / ratio)
