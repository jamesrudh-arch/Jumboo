extends SceneTree
## Hosts sim_test.gd as a real Node3D so physics frames run.
func _initialize() -> void:
	var n := Node3D.new()
	n.set_script(load("res://tests/sim_test.gd"))
	get_root().add_child(n)
