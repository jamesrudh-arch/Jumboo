extends SceneTree
## Host for anim_bench.gd: a SceneTree cannot hold a Node3D scene, so the benchmark is instantiated
## and parented here, exactly as skin_gpu_main.gd does.

func _initialize() -> void:
	var n := Node3D.new()
	n.set_script(load("res://tests/anim_bench.gd"))
	get_root().add_child(n)
