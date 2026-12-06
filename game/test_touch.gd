extends Node
## Touch layer verification. Rather than photographing buttons, this drives the touch controls
## the way a thumb does — synthesised touch events at real screen coordinates — and reports what
## the control system produced, so "the joystick works" is a measurement.

const TouchControls = preload("res://ui/touch_controls.gd")
const InputRouter = preload("res://core/input_router.gd")

var _touch: Control
var _router: Node
var _f := 0
var _results: Array[String] = []

func _ready() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_router = InputRouter.new()
	add_child(_router)
	_touch = TouchControls.new()
	_touch.router = _router
	# The size has to be set AFTER the node is in the tree: a Control's rect is resolved when it
	# enters the tree, so a preset applied before add_child is discarded.
	layer.add_child(_touch)
	# Size by hand. Applying an anchor preset here resets offsets to their defaults on the next
	# layout pass and silently collapses the rect back to zero.
	_touch.position = Vector2.ZERO
	_touch.size = get_viewport().get_visible_rect().size
	print("TOUCH size=%s" % str(_touch.size))

func _process(_d: float) -> void:
	_f += 1
	var vp := get_viewport().get_visible_rect().size
	if _f == 3:
		print("TOUCH viewport=%s" % str(vp))
		_results.append("viewport " + str(vp))
	# Drive the left stick: press, then drag away from the press point.
	if _f == 5:
		_touch.simulate_touch(Vector2(vp.x * 0.14, vp.y * 0.78), true, 0)
	if _f == 8:
		_touch.simulate_touch(Vector2(vp.x * 0.14 + 62, vp.y * 0.78 - 24), true, 0)
	if _f == 12:
		print("TOUCH stick move=%s" % str(_router.move))
		_results.append("stick move=" + str(_router.move))
		_touch.simulate_touch(Vector2(vp.x * 0.14 + 62, vp.y * 0.78 - 24), false, 0)
	if _f == 16:
		print("TOUCH released move=%s" % str(_router.move))
		_results.append("released move=" + str(_router.move))
	# Right side: camera drag.
	if _f == 18:
		_touch.simulate_touch(Vector2(vp.x * 0.78, vp.y * 0.60), true, 1)
	if _f == 21:
		_touch.simulate_touch(Vector2(vp.x * 0.86, vp.y * 0.46), true, 1)
		print("TOUCH look=%s" % str(_router.look))
		_results.append("look=" + str(_router.look))
	if _f == 24:
		_touch.simulate_touch(Vector2(vp.x * 0.86, vp.y * 0.46), false, 1)
	# Action buttons.
	if _f == 26:
		_touch.simulate_touch(_touch.button_center("attack"), true, 2)
	if _f == 28:
		print("TOUCH attack=%s consumed=%s" % [str(_router.attack), str(_router.consume_pressed("attack"))])
		_results.append("attack=" + str(_router.attack))
	if _f == 30:
		_touch.simulate_touch(_touch.button_center("attack"), false, 2)
	if _f == 32:
		print("TOUCH attack_released=%s" % str(_router.attack))
		_results.append("attack_released=" + str(_router.attack))
		print("TOUCH sprint_center=%s" % str(_touch.button_center("sprint")))
		_touch.simulate_touch(_touch.button_center("sprint"), true, 3)
	if _f == 35:
		print("TOUCH sprint=%s hit=%s" % [str(_router.sprint), str(_touch.last_hit)])
		_results.append("sprint=" + str(_router.sprint))
		_results.append("sprint=" + str(_router.sprint))
		_touch.simulate_touch(_touch.button_center("sprint"), false, 3)
	if _f == 38:
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			print("TOUCHSHOT")
			print("SHOT_B64 " + Marshalls.raw_to_base64(img.save_png_to_buffer()))
	if _f == 42:
		print("TOUCHDONE %d checks" % _results.size())
		get_tree().quit()
