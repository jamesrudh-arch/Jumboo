extends SceneTree
## Hosts skin_gpu_test.gd as a real Node3D.
func _initialize() -> void:
	var n := Node3D.new()
	n.set_script(load("res://tests/skin_gpu_test.gd"))
	get_root().add_child(n)
