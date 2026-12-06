extends Control
## The touch control layer.
##
## Built as a Control so it composes with real anchors and the safe-area insets iPhone needs.
## Every control is drawn, not themed from Godot's defaults — the visual identity is this game's,
## and a stock button would break it on the first screen the player sees.
##
## It does not read Input directly. It computes intent and hands it to InputRouter, which is the
## same object a gamepad writes into, so touch and pad are one action map rather than two code
## paths that must be kept in sync by hand.

const InputRouter = preload("res://core/input_router.gd")

## The stick floats: it spawns where the thumb lands inside its zone and tracks from there. A
## fixed stick forces the player to look down to find it, which is the single most common
## complaint about mobile shooters.
@export var dynamic_stick := true
@export var stick_zone_frac := 0.44
@export var stick_radius := 74.0
@export var button_radius := 34.0
@export var safe_margin := 18.0

var router: Node

var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _stick_active := false
var _stick_touch := -1
var _look_touch := -1
var _look_last := Vector2.ZERO

var _buttons: Dictionary = {}      # name -> {center, radius, held}
var _touches: Dictionary = {}      # touch index -> Vector2
var _layout_size := Vector2(-1, -1)
var last_hit := ""

# Palette: the game's, not the engine's.
const INK := Color(0.93, 0.91, 0.86, 0.92)
const PLATE := Color(0.07, 0.08, 0.10, 0.42)
const PLATE_EDGE := Color(0.93, 0.91, 0.86, 0.30)
const ACCENT := Color(0.86, 0.33, 0.16, 0.95)
const ACTIVE := Color(0.86, 0.33, 0.16, 0.55)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(true)


func _layout() -> void:
	# A Control added straight to a CanvasLayer gets no rectangle of its own unless it is told
	# to fill the screen. With size (0,0) every zone test compared against zero and the stick
	# never engaged, which looked like a broken joystick rather than a broken layout.
	if size.x < 1.0 or size.y < 1.0:
		var vp := get_viewport_rect().size
		if vp.x > 1.0:
			size = vp
			position = Vector2.ZERO
	if _buttons.size() > 0 and absf(_layout_size.x - size.x) < 0.5:
		return
	_layout_size = size
	var s := size
	var m := safe_margin

	# Right-hand cluster, laid out radially around the primary attack button so no two hitboxes
	# overlap. The first version placed buttons on a coarse grid and sprint and heavy landed on
	# top of each other: a thumb on sprint fired heavy instead, which is the kind of defect that
	# is invisible in a screenshot and unplayable in the hand.
	var primary_r := button_radius * 1.20
	var c := Vector2(s.x - m - primary_r - 6.0, s.y - m - primary_r - 6.0)
	var orbit := primary_r + button_radius + 12.0
	var diag := orbit * 0.7071
	_buttons = {
		"attack": {"center": c, "radius": primary_r, "held": false},
		"heavy": {"center": c + Vector2(-diag, -diag * 0.62), "radius": button_radius, "held": false},
		"block": {"center": c + Vector2(-diag * 0.55, -diag), "radius": button_radius * 0.94, "held": false},
		"sprint": {"center": c + Vector2(-orbit, -primary_r * 0.15), "radius": button_radius * 0.92, "held": false},
		"dodge": {"center": c + Vector2(diag * 0.30, -diag * 1.15), "radius": button_radius * 0.86, "held": false},
		"use": {"center": c + Vector2(-diag * 1.35, diag * 0.35), "radius": button_radius * 0.78, "held": false},
	}
	# Clamp every control inside the viewport, because a truncated safe area on a notched phone
	# must never push a button half off the screen.
	for name in _buttons:
		var b: Dictionary = _buttons[name]
		var cc: Vector2 = b["center"]
		var rr: float = b["radius"]
		cc.x = clampf(cc.x, rr + 4.0, s.x - rr - 4.0)
		cc.y = clampf(cc.y, rr + 4.0, s.y - rr - 4.0)
		b["center"] = cc


func button_center(name: String) -> Vector2:
	if not _buttons.has(name):
		_layout()
	return _buttons[name]["center"]


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_touch(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_handle_touch(event.index, event.position, true)
	elif event is InputEventMouseButton and event.pressed:
		# Desktop and the harness: a mouse click behaves as one finger.
		_handle_touch(0, event.position, true)
	elif event is InputEventMouseMotion and _stick_touch == 0:
		_handle_touch(0, event.position, true)


## Also callable directly, which is how the touch test drives the layer without a real finger.
func simulate_touch(at: Vector2, pressed: bool, index: int = 0) -> void:
	_handle_touch(index, at, pressed)


func _handle_touch(index: int, at: Vector2, pressed: bool) -> void:
	_layout()
	if pressed:
		_touches[index] = at
		# A finger keeps the role it took when it landed. Re-testing every press meant a drag
		# was re-evaluated against the buttons each event, and a finger that started on the stick
		# could be stolen by a button it drifted over — or keep early-returning before the stick
		# was ever updated, which is why the stick reported zero movement while pressed.
		if index == _stick_touch:
			_update_stick(at)
			return
		if index != _look_touch:
			# New finger: claim a button if it landed on one, otherwise take a zone.
			var hit := _button_at(at)
			last_hit = hit
			if not hit.is_empty():
				var b: Dictionary = _buttons[hit]
				b["held"] = true
				b["touch"] = index
				if router != null:
					router.press(hit)
				_set_button_state(hit, true)
				queue_redraw()
				return
			if at.x < size.x * stick_zone_frac:
				_stick_touch = index
				_stick_active = true
				_stick_origin = at
				_stick_pos = at
				if router != null:
					router.set_touch_move(Vector2.ZERO)
				queue_redraw()
				return
			_look_touch = index
			_look_last = at
			return
		# Look finger dragging.
		var d := at - _look_last
		_look_last = at
		if router != null:
			router.set_touch_look(d / 90.0)
		return

	# Release.
	if index == _stick_touch:
		_stick_active = false
		_stick_touch = -1
		if router != null:
			router.set_touch_move(Vector2.ZERO)
		queue_redraw()
	if index == _look_touch:
		_look_touch = -1
		if router != null:
			router.set_touch_look(Vector2.ZERO)
	for name in _buttons:
		var b: Dictionary = _buttons[name]
		# Only the finger that pressed a button may release it.
		if b["held"] and int(b.get("touch", -1)) == index:
			b["held"] = false
			b.erase("touch")
			if router != null:
				router.release(name)
			_set_button_state(name, false)
			queue_redraw()
	_touches.erase(index)


func _update_stick(at: Vector2) -> void:
	var v := at - _stick_origin
	if v.length() > stick_radius:
		v = v.normalized() * stick_radius
	_stick_pos = _stick_origin + v
	if router != null:
		router.set_touch_move(v / stick_radius)
	queue_redraw()


func _button_at(at: Vector2) -> String:
	# Closest wins. Returning the first match made button order decide ambiguous touches.
	var best := ""
	var best_d := INF
	for name in _buttons:
		var b: Dictionary = _buttons[name]
		var d := at.distance_to(b["center"])
		if d <= b["radius"] * 1.05 and d < best_d:
			best_d = d
			best = name
	return best


func _set_button_state(name: String, held: bool) -> void:
	match name:
		"attack":
			if router != null:
				router.attack = held
		"sprint":
			if router != null:
				router.sprint = held
		"block":
			if router != null:
				router.block = held
		"heavy":
			if router != null:
				router.heavy = held
		"dodge":
			if router != null:
				router.dodge = held
		"use":
			if router != null:
				router.use = held


func _process(_d: float) -> void:
	pass


func _draw() -> void:
	var font := ThemeDB.fallback_font
	# Stick: base ring plus the thumb disc. Drawn only while held, so the screen stays clean.
	if _stick_active:
		draw_circle(_stick_origin, stick_radius, PLATE)
		draw_arc(_stick_origin, stick_radius, 0.0, TAU, 40, PLATE_EDGE, 2.0, true)
		draw_circle(_stick_pos, stick_radius * 0.42, INK)

	# Action buttons: labelled, with a filled state when held.
	for name in _buttons:
		var b: Dictionary = _buttons[name]
		var c: Vector2 = b["center"]
		var r: float = b["radius"]
		draw_circle(c, r, ACTIVE if b["held"] else PLATE)
		draw_arc(c, r, 0.0, TAU, 32, PLATE_EDGE, 2.0, true)
		var letter := ""
		match name:
			"attack": letter = "•"
			"heavy": letter = "••"
			"block": letter = "▣"
			"dodge": letter = "↯"
			"sprint": letter = "»"
			"use": letter = "E"
		var fs := int(r * 0.72)
		var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w * 0.5, fs * 0.35), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
