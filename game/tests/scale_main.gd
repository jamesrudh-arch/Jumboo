extends SceneTree
func _initialize() -> void:
	var n := Node3D.new()
	n.set_script(load("res://tests/scale_bench.gd"))
	get_root().add_child(n)
