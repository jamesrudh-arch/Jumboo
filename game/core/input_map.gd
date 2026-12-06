extends RefCounted
## Action map, registered at boot.
##
## There is no Godot editor in this environment, so actions cannot be authored in project.godot by
## hand-clicking. They are declared here instead, in one place, with both gamepad and keyboard
## bindings so the build is playable on the iPhone/Xogot target and testable on desktop.
##
## The mapping matches the established LEVERAGE control scheme:
##   A interact · X punch · Y heavy · B dodge · RT sprint · LT run · sticks move/look

const DEADZONE := 0.22


static func install() -> void:
	# ---- movement ----
	_add("move_forward", [_axis(JOY_AXIS_LEFT_Y, -1.0), _key(KEY_W)])
	_add("move_back", [_axis(JOY_AXIS_LEFT_Y, 1.0), _key(KEY_S)])
	_add("move_left", [_axis(JOY_AXIS_LEFT_X, -1.0), _key(KEY_A)])
	_add("move_right", [_axis(JOY_AXIS_LEFT_X, 1.0), _key(KEY_D)])

	# ---- camera ----
	_add("look_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0), _key(KEY_UP)])
	_add("look_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0), _key(KEY_DOWN)])
	_add("look_left", [_axis(JOY_AXIS_RIGHT_X, -1.0), _key(KEY_LEFT)])
	_add("look_right", [_axis(JOY_AXIS_RIGHT_X, 1.0), _key(KEY_RIGHT)])

	# ---- locomotion modifiers ----
	_add("sprint", [_btn(JOY_BUTTON_RIGHT_SHOULDER), _key(KEY_SHIFT)])
	_add("run", [_btn(JOY_BUTTON_LEFT_SHOULDER), _key(KEY_CTRL)])

	# ---- combat ----
	_add("punch", [_btn(JOY_BUTTON_X), _key(KEY_F)])
	_add("heavy", [_btn(JOY_BUTTON_Y), _key(KEY_G)])
	_add("kick", [_btn(JOY_BUTTON_LEFT_STICK), _key(KEY_H)])
	_add("dodge", [_btn(JOY_BUTTON_B), _key(KEY_SPACE)])

	# ---- interaction ----
	_add("interact", [_btn(JOY_BUTTON_A), _key(KEY_E)])
	_add("inspect", [_btn(JOY_BUTTON_DPAD_UP), _key(KEY_R)])
	_add("pause", [_btn(JOY_BUTTON_START), _key(KEY_ESCAPE)])

	# Make the engine report gamepads that connect after boot (aspect: Xogot attach/detach)
	Input.joy_connection_changed.connect(func(_d, _c): pass)

	print("INPUT actions installed")


static func _add(action: StringName, events: Array) -> void:
	if InputMap.has_action(action):
		InputMap.erase_action(action)
	InputMap.add_action(action, DEADZONE)
	for e in events:
		if e != null:
			InputMap.action_add_event(action, e)


static func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.physical_keycode = code
	return k


static func _btn(button: int) -> InputEventJoypadButton:
	var b := InputEventJoypadButton.new()
	b.button_index = button
	return b


## Half-axis input: gives smooth analogue movement rather than on/off, which matters on a phone
## where a virtual stick would otherwise feel like a d-pad.
static func _axis(axis: int, dir: float) -> InputEventJoypadMotion:
	var m := InputEventJoypadMotion.new()
	m.axis = axis
	m.axis_value = dir
	return m
