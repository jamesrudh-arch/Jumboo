extends SceneTree

var SavePaths: Node
## ONE capture per process (the SubViewport renders a frame then freezes).
##
## The clock is stepped on the FIRST PROCESS FRAME, not in _initialize: children added during
## SceneTree._initialize() have not had _ready() called yet, so stepping there applies the phase and then
## _ready's _reset_visuals() immediately hides everything again.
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
	_seq = load("res://scenes/title/title.tscn").instantiate()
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
		print("TSHOT at=", at, " phase=", _seq.phase_index,
		      " cast=", _seq.get_node("Cast").get_child_count(),
		      " lev=", _seq.get_node("LeverageWord").get_child_count(),
		      " studio=", _seq.get_node("StudioMark").get_child_count(),
		      " cinder=", _seq.get_node("CinderWord").get_child_count())
	elif _f == 4:
		_vp.get_texture().get_image().save_png(OS.get_environment("SHOT_OUT"))
		quit()
		return true
	return false
