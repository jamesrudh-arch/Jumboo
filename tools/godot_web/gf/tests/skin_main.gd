extends SceneTree
## Hosts skin_bench.gd as a real Node3D.
func _initialize() -> void:
	var n := Node3D.new()
	n.set_script(load("res://tests/skin_bench.gd"))
	get_root().add_child(n)
