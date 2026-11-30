extends RefCounted

## Steering for bodies that are not the player. Pure functions on positions.
##
## Ported from `game_web/src/navigation.js`. Everything here takes plain data and
## returns plain data, so a whole crowd can be stepped and asserted on without a
## scene tree.

const STEER := {
	"lookahead": 1.2,
	"personal_space": 0.8,
	"separation_force": 1.4,
}


## Shortest signed angle between two headings, radians.
static func angle_delta(a: float, b: float) -> float:
	var d := a - b
	while d > PI:
		d -= TAU
	while d < -PI:
		d += TAU
	return d


## Rotate a heading away from whatever is directly in front of it.
##
## `boxes` are axis-aligned obstacles as `{x, z, hw, hd}` (half-width, half-depth).
## A body that only ever walks at its target gets stuck on the first crate; this
## looks a short distance ahead and slides around.
static func avoid(ax: float, az: float, tx: float, tz: float, boxes: Array,
		radius: float = 0.4, lookahead: float = STEER["lookahead"]) -> Vector2:
	var to := Vector2(tx - ax, tz - az)
	if to.length_squared() < 0.0001:
		return Vector2.ZERO
	var dir := to.normalized()
	var probe := Vector2(ax, az) + dir * lookahead
	for box in boxes:
		var hw := float(box.get("hw", 0.5)) + radius
		var hd := float(box.get("hd", 0.5)) + radius
		var cx := float(box["x"])
		var cz := float(box["z"])
		if absf(probe.x - cx) < hw and absf(probe.y - cz) < hd:
			# Compute which face is cheapest to go around and step that way.
			var left := (probe.x - cx) + hw
			var right := hw - (probe.x - cx)
			var near := (probe.y - cz) + hd
			var far := hd - (probe.y - cz)
			var pick := minf(minf(left, right), minf(near, far))
			var slide := Vector2.ZERO
			if pick == left:
				slide = Vector2(-1.0, 0.0)
			elif pick == right:
				slide = Vector2(1.0, 0.0)
			elif pick == near:
				slide = Vector2(0.0, -1.0)
			else:
				slide = Vector2(0.0, 1.0)
			return (dir + slide * 1.2).normalized()
	return dir


static func path_blocked(ax: float, az: float, bx: float, bz: float, boxes: Array,
		radius: float = 0.4) -> bool:
	var steps := 12
	for i in steps:
		var t := float(i) / float(steps)
		var px := lerpf(ax, bx, t)
		var pz := lerpf(az, bz, t)
		for box in boxes:
			if absf(px - float(box["x"])) < float(box.get("hw", 0.5)) + radius \
					and absf(pz - float(box["z"])) < float(box.get("hd", 0.5)) + radius:
				return true
	return false


static func can_see(ax: float, az: float, bx: float, bz: float, boxes: Array,
		radius: float = 0.4) -> bool:
	return not path_blocked(ax, az, bx, bz, boxes, radius)


## Push a body away from its neighbours so a pack does not become one body with
## five hitboxes.
static func separate(self_pos: Vector2, neighbours: Array,
		personal_space: float = STEER["personal_space"]) -> Vector2:
	var push := Vector2.ZERO
	for other in neighbours:
		var o: Vector2 = other
		var d := self_pos - o
		var len := d.length()
		if len > 0.0001 and len < personal_space:
			push += d.normalized() * (personal_space - len)
	return push * STEER["separation_force"]


## Where each enemy in a group should stand so they surround rather than queue.
static func flank_offset(slot: int, count: int, radius: float = 3.2) -> Vector2:
	if count <= 1:
		return Vector2.ZERO
	var angle := (float(slot) / float(count)) * TAU
	return Vector2(sin(angle), cos(angle)) * radius


## Resolve overlapping bodies in place. Two relaxation passes is enough for the
## body counts the street produces and cheap enough to run every frame.
static func resolve_overlaps(bodies: Array, min_distance: float = 0.72,
		iterations: int = 2) -> void:
	for _i in iterations:
		for a in bodies.size():
			for b in range(a + 1, bodies.size()):
				var pa: Vector3 = bodies[a]
				var pb: Vector3 = bodies[b]
				var d := pa - pb
				d.y = 0.0
				var len := d.length()
				if len > 0.0001 and len < min_distance:
					var push := d.normalized() * (min_distance - len) * 0.5
					bodies[a] = pa + push
					bodies[b] = pb - push
