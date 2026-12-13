extends SceneTree
var _f := 0
var _seq
func _initialize() -> void:
	_seq = load("res://scenes/cinematics/opening.tscn").instantiate()
	_seq.manual_clock = true
	root.add_child(_seq)
func _process(_d: float) -> bool:
	_f += 1
	if _f == 4:
		var c = _seq.get("_city")
		print("DBG city=", c, " shot=", _seq.shot, " vis=", c.visible if c else "n/a")
		_seq.advance(0.1)
		print("DBG after advance shot=", _seq.shot, " vis=", c.visible if c else "n/a")
		var we = _seq.get_node_or_null("WorldEnvironment")
		print("DBG env=", we.environment.background_color if we and we.environment else "none")
		quit()
		return true
	return false
