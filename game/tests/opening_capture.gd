extends SceneTree

var SavePaths: Node
## Captures one frame of the opening cinematic per process.
## AT = simulated seconds, SHOT_OUT = destination. One frame per process because the SubViewport freezes
## after its first render.
var _f := 0
var _vp: SubViewport
var _seq: Node
func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	_seq = load("res://scenes/cinematics/opening.tscn").instantiate()
	_seq.manual_clock = true
	_vp.add_child(_seq)
func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		var at := float(OS.get_environment("AT"))
		var total := 0.0
		while total < at:
			_seq.advance(0.05)
			total += 0.05
		print("OCAP at=%.2f shot=%s room=%s yard=%s marcus=%s cue=%d" % [
			at, _seq.shot,
			_seq.get_node("Set").get_child_count() > 0,
			_seq.get_node("Set").get_child_count() > 1,
			_seq.get_node("Marcus").get_child_count(),
			_seq._cue_shown])
	elif _f == 4:
		_vp.get_texture().get_image().save_png(OS.get_environment("SHOT_OUT"))
		quit()
		return true
	return false
