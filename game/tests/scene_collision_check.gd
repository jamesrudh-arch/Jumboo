extends SceneTree

var SavePaths: Node
## Regression guard: every CollisionShape3D in every shipped scene must carry a real shape.
##
## This exists because all three scenes shipped a StaticBody3D named "Ground" whose CollisionShape3D had
## no shape assigned. The files parsed, the scenes opened and nothing errored - but the floor had no
## collision, so the player fell through the world on spawn. A file-existence or "scene loads" check
## passed while the game was unplayable.
##
## The check is frame-driven on purpose. Node lifecycle callbacks (_enter_tree/_ready) fire on the first
## frame after add_child(), not synchronously, so asserting immediately would report a false failure.

const SCENES := [
	"res://scenes/ashfield.tscn",
	"res://scenes/mission.tscn",
	"res://scenes/district_tour.tscn",
]

var _fails := 0
var _frame := 0
var _instances: Array = []


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		print("COL PASS %s" % name)
	else:
		_fails += 1
		print("COL FAIL %s %s" % [name, detail])


func _walk(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_walk(c))
	return out


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	for path in SCENES:
		var ps: PackedScene = load(path)
		_check(ps != null, "scene_loads:" + path.get_file(), path)
		if ps == null:
			continue
		var inst: Node = ps.instantiate()
		root.add_child(inst)
		_instances.append([path, inst])


func _process(_d: float) -> bool:
	_frame += 1
	if _frame < 2:
		return false
	var missing := 0
	var total := 0
	var grounds := 0
	var ground_ok := 0
	for entry in _instances:
		var path: String = entry[0]
		var inst: Node = entry[1]
		for n in _walk(inst):
			if n is CollisionShape3D:
				total += 1
				var cs := n as CollisionShape3D
				if cs.shape == null:
					missing += 1
					print("  MISSING SHAPE: %s -> %s/%s" % [path.get_file(), cs.get_parent().name, cs.name])
		var g: CollisionShape3D = inst.get_node_or_null("Ground/Shape")
		if g != null:
			grounds += 1
			if g.shape != null:
				ground_ok += 1
	_check(total > 0, "collision_shapes_found", "total=%d" % total)
	_check(missing == 0, "no_collisionshape_without_shape", "missing=%d of %d" % [missing, total])
	_check(grounds == SCENES.size(), "every_scene_has_ground", "found=%d" % grounds)
	_check(ground_ok == SCENES.size(), "every_ground_has_collision", "with_shape=%d" % ground_ok)
	print("COL RESULT %s fails=%d" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
	return true
