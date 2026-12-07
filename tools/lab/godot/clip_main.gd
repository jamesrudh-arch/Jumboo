extends SceneTree
## Hosts clipmap_test.gd as a real Node3D so frames process.
func _initialize() -> void:
	var n := Node3D.new()
	n.set_script(load("res://../tools/lab/godot/clipmap_test.gd"))
	get_root().add_child(n)
