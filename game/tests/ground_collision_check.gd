extends SceneTree

var SavePaths: Node
## Regression guard for a real defect found on 2026-11-27.
##
## Every scene in this project shipped a StaticBody3D named "Ground" whose CollisionShape3D had no shape
## assigned. The floor therefore had no collision, the player fell through the world on spawn and the game
## was unplayable - yet all the existing data/logic test suites passed, because none of them stepped the
## physics. This test spawns each scene, settles the player, and asserts he is actually standing on the floor.
##
## Run: godot --headless --rendering-driver vulkan --path game --script tests/ground_collision_check.gd

const SCENES := [
	"res://scenes/ashfield.tscn",
	"res://scenes/mission.tscn",
	"res://scenes/district_tour.tscn",
]
const SETTLE_FRAMES := 90
const FALL_LIMIT := -0.05  # metres below origin the player may not sink

var _fails := 0
var _idx := 0
var _frames := 0
var _inst: Node = null
var _min_y := INF


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_load_next()


func _load_next() -> void:
	if _inst != null:
		_inst.queue_free()
		_inst = null
	if _idx >= SCENES.size():
		print("GROUND RESULT %s failures=%d" % ["PASS" if _fails == 0 else "FAIL", _fails])
		quit(1 if _fails > 0 else 0)
		return
	var ps: PackedScene = load(SCENES[_idx])
	if ps == null:
		print("GROUND FAIL %s could not load" % SCENES[_idx])
		_fails += 1
		_idx += 1
		_load_next()
		return
	_inst = ps.instantiate()
	root.add_child(_inst)
	_frames = 0
	_min_y = INF
	# The shape assertion happens in _process after a frame has passed, NOT here. world_ground.gd builds the
	# shape in its _ready, and Node lifecycle callbacks run on the first frame after add_child(), not
	# synchronously. Asserting at this point reported "Ground/Shape has no shape assigned" on ashfield only
	# - whichever scene happened to be added second had already had a frame - while the player was in fact
	# standing on a solid floor. That was a false failure caused by test timing, not a game defect.


func _process(_d: float) -> bool:
	if _inst == null:
		return false
	if _frames == 1:
		# Lifecycle callbacks have run by now, so world_ground.gd has had its chance to build the shape.
		var shape := _inst.get_node_or_null("Ground/Shape") as CollisionShape3D
		if shape == null:
			print("GROUND FAIL %s has no Ground/Shape node" % SCENES[_idx])
			_fails += 1
		elif shape.shape == null:
			print("GROUND FAIL %s Ground/Shape has no shape assigned" % SCENES[_idx])
			_fails += 1
		else:
			print("GROUND PASS %s shape=%s" % [SCENES[_idx], shape.shape.get_class()])
	var p := _inst.get_node_or_null("Player") as CharacterBody3D
	if p != null:
		_min_y = min(_min_y, p.global_position.y)
	_frames += 1
	if _frames >= SETTLE_FRAMES:
		if p == null:
			print("GROUND FAIL %s no Player node" % SCENES[_idx])
			_fails += 1
		else:
			var on_floor := p.is_on_floor()
			print("GROUND %s %s settled_y=%.3f on_floor=%s min_y=%.3f" % [
				"PASS" if (on_floor and _min_y > FALL_LIMIT) else "FAIL",
				SCENES[_idx], p.global_position.y, on_floor, _min_y])
			if not (on_floor and _min_y > FALL_LIMIT):
				_fails += 1
		_idx += 1
		_load_next()
		return false
	return false
