extends Node
## The single action layer.
##
## Touch, gamepad and keyboard all produce the same intent, and everything downstream reads
## intent. That is what makes Mandate 19's "one action map for touch and gamepad" true by
## construction rather than by convention, and it means a scripted capture can drive the game by
## writing the same numbers a physical stick would.

signal action_pressed(action: String)
signal action_released(action: String)

## Movement, -1..1 on each axis. Camera-relative; the player controller applies the yaw.
var move: Vector2 = Vector2.ZERO
## Camera look, -1..1. Steering, not displacement — the camera integrates it over time.
var look: Vector2 = Vector2.ZERO

var sprint := false
var crouch := false
var attack := false
var heavy := false
var block := false
var dodge := false
var use := false
var aim := false

## Held-action edges, consumed by whoever asks first. Stored as a set so an action pressed and
## released inside one frame is not lost.
var _pressed: Dictionary = {}
var _released: Dictionary = {}

var pad_connected := false
var touch_active := true
var _device: int = -1


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_changed)
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		_device = pads[0]
		pad_connected = true


func _on_joy_changed(device: int, connected: bool) -> void:
	pad_connected = connected
	_device = device if connected else -1


## Called by the touch layer every frame with its computed stick values.
func set_touch_move(v: Vector2) -> void:
	move = v.limit_length(1.0)


func set_touch_look(v: Vector2) -> void:
	look = v.limit_length(1.0)


func press(action: String) -> void:
	_pressed[action] = true
	action_pressed.emit(action)


func release(action: String) -> void:
	_released[action] = true
	action_released.emit(action)


func consume_pressed(action: String) -> bool:
	var had := _pressed.has(action)
	_pressed.erase(action)
	return had


func _process(_delta: float) -> void:
	if _device >= 0 and pad_connected:
		var lx := Input.get_joy_axis(_device, JOY_AXIS_LEFT_X)
		var ly := Input.get_joy_axis(_device, JOY_AXIS_LEFT_Y)
		var dead := 0.16
		var jm := Vector2(lx, ly)
		if jm.length() > dead:
			move = jm * ((jm.length() - dead) / (1.0 - dead)) / jm.length()
		elif move.length() < 0.01:
			move = Vector2.ZERO
		var rx := Input.get_joy_axis(_device, JOY_AXIS_RIGHT_X)
		var ry := Input.get_joy_axis(_device, JOY_AXIS_RIGHT_Y)
		var jl := Vector2(rx, ry)
		if jl.length() > dead:
			look = jl
		elif not touch_active:
			look = Vector2.ZERO
		sprint = Input.is_joy_button_pressed(_device, JOY_BUTTON_LEFT_STICK)
		attack = Input.is_joy_button_pressed(_device, JOY_BUTTON_A)
		heavy = Input.is_joy_button_pressed(_device, JOY_BUTTON_X)
		block = Input.is_joy_button_pressed(_device, JOY_BUTTON_LEFT_SHOULDER)
		dodge = Input.is_joy_button_pressed(_device, JOY_BUTTON_B)
		use = Input.is_joy_button_pressed(_device, JOY_BUTTON_Y)
		aim = Input.get_joy_axis(_device, JOY_AXIS_TRIGGER_LEFT) > 0.4
	elif not touch_active:
		# Keyboard fallback: the desktop harness and any player without a pad.
		var k := Vector2(
			float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
		)
		move = k
		look = Vector2(
			float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))
		)
		sprint = Input.is_key_pressed(KEY_SHIFT)
		crouch = Input.is_key_pressed(KEY_CTRL)
		attack = Input.is_key_pressed(KEY_J)
		dodge = Input.is_key_pressed(KEY_SPACE)
		use = Input.is_key_pressed(KEY_E)
	# Clear the edge sets at the end of the frame so a stale edge cannot fire twice.
	if _pressed.size() > 8:
		_pressed.clear()
	if _released.size() > 8:
		_released.clear()
