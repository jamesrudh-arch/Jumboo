extends SceneTree
## Boots the city test scene and runs it.
func _initialize() -> void:
	var scene := Node3D.new()
	scene.set_script(load("res://world/city_test.gd"))
	get_root().add_child(scene)
