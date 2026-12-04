extends Node3D

## Doors that open for Marcus and close behind him.
##
## The doorway is already a real hole in the collision (see facade.gd), so this is
## presentation: each entrance's two leaves handle-locked shut, and slide open towards
## their hinges when someone is close enough. A door that stays shut while Marcus walks
## through it is worse than no door, and a door that just vanishes is worse still.
##
## Doors are collected once at build time and checked against the player each frame with a
## squared-distance test, so the whole city costs one comparison per door per frame.

const REACH := 5.2
const OPEN_ANGLE := 1.45

var player: Node3D = null
var _doors: Array = []


func bind_player(node: Node3D) -> void:
	player = node


## Registers every pair of DoorLeaf nodes that share a building, keyed by the entrance.
func collect() -> void:
	_doors.clear()
	var stack: Array = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and node.name == "DoorLeaf":
			# Hinge is the jamb the leaf was built against; the leaf's own position is that
			# jamb, so rotation happens about its origin, not its centre.
			_doors.append({
				"leaf": node,
				"home": node.rotation.y,
				"open": false,
				"swing": 0.0,
			})
		for child in node.get_children():
			stack.append(child)
	for door in _doors:
		var leaf: MeshInstance3D = door["leaf"]
		# The leaf carries the direction it swings, set when it was built, because that
		# depends on which jamb it hangs from.
		door["side"] = float(leaf.get_meta("hinge", -1.0))


func _process(dt: float) -> void:
	if player == null:
		return
	var at := player.global_position
	var near := 99.0
	for door in _doors:
		var leaf: MeshInstance3D = door["leaf"]
		if not is_instance_valid(leaf):
			continue
		var d := leaf.global_position.distance_squared_to(at)
		if d < near:
			near = d
	var reach_sq := REACH * REACH
	for door in _doors:
		var leaf: MeshInstance3D = door["leaf"]
		if not is_instance_valid(leaf):
			continue
		var d := leaf.global_position.distance_squared_to(at)
		var want := d < reach_sq
		var swing: float = door["swing"]
		var step := dt * 3.2
		if want:
			swing = minf(1.0, swing + step)
		else:
			swing = maxf(0.0, swing - step)
		door["swing"] = swing
		# The two leaves of one entrance must swing opposite ways; the jamb they hang from
		# is on opposite sides of the opening.
		var hinge_sign: float = door["side"]
		leaf.rotation.y = float(door["home"]) + hinge_sign * OPEN_ANGLE * swing
