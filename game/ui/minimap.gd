extends Control

## The minimap: a top-down slice of the district drawn from the same city plan the
## street is built from, so it cannot disagree with the world.
##
## No image assets are used: the roads come from `city_plan.gd`'s grid, the buildings
## from its district rectangles, and the blips from the live entity list. That keeps the
## map honest - a hand-drawn map goes stale the first time a road moves.

const PLAN = preload("res://city/city_plan.gd")

const SIZE := 168.0
const METRES_ACROSS := 190.0

var _player := Vector3.ZERO
var _yaw := 0.0
var _objective := Vector3.INF
var _blips: Array = []
var _roads: Array = []
var _blocks: Array = []
var _built := false


func _ready() -> void:
	# A bare Control does not redraw itself: without this its `_draw` runs once at zero
	# size and the minimap is an empty plate forever, which is exactly how it shipped.
	set_process(true)


func _process(_dt: float) -> void:
	queue_redraw()


func place(view: Vector2) -> void:
	size = Vector2(SIZE, SIZE)
	# Top-left: the objective panel owns the top-right corner and the two must not
	# stack, which is what happened when both were anchored right.
	position = Vector2(18.0, 18.0)


func set_objective(at: Vector3) -> void:
	_objective = at


## Bodies to draw as hostile blips. Each entry is {"at": Vector3, "hostile": bool}.
func set_blips(entries: Array) -> void:
	_blips = entries
	queue_redraw()


func track(player_position: Vector3, yaw: float) -> void:
	_player = player_position
	_yaw = yaw
	if _built:
		queue_redraw()


func _ensure_geometry() -> void:
	if _built:
		return
	_built = true
	# Roads: the plan's own centre-lines, which is the same list the street builder
	# paves, so the map cannot drift from the world.
	for seg in PLAN.roads():
		_roads.append({
			"start": seg.get("start", Vector2.ZERO),
			"end": seg.get("end", Vector2.ZERO),
			"width": float(seg.get("width", 12.0)),
		})
	for key in PLAN.DISTRICTS:
		var d: Dictionary = PLAN.DISTRICTS[key]
		_blocks.append({
			"centre": d["centre"],
			"extent": d["extent"],
			"solid": float(d.get("skyline", 0.3)),
		})


func _world_to_map(point: Vector2) -> Vector2:
	# `size` is the live rect, which is zero until the first layout pass; dividing by
	# SIZE was drawing the whole map into a corner. Use the actual control size.
	var span: float = size.x if size.x > 1.0 else SIZE
	var half: float = span * 0.5
	var scale: float = span / METRES_ACROSS
	return Vector2(half + (point.x - _player.x) * scale, half + (point.y - _player.z) * scale)


func _draw() -> void:
	_ensure_geometry()
	# The control's size is only authoritative once it has been laid out; before that
	# `_draw` can run with a zero rect and draw a zero-size plate.
	if size.x < 8.0:
		size = Vector2(SIZE, SIZE)
	var plate := Rect2(Vector2.ZERO, size)
	draw_rect(plate, Color(0.055, 0.082, 0.102, 0.94))
	draw_rect(plate, Color(0.55, 0.73, 0.71, 0.30), false, 1.0)

	# Clip the map to its own square by drawing only what falls inside.
	var inner := plate.grow(-1.0)
	var scale: float = size.x / METRES_ACROSS

	for block in _blocks:
		var centre: Vector2 = block["centre"]
		var extent: Vector2 = block["extent"]
		var tl := _world_to_map(centre - extent * 0.5)
		var r := Rect2(tl, extent * scale)
		if not inner.intersects(r):
			continue
		draw_rect(r, Color(0.20, 0.25, 0.29, 0.85))
		draw_rect(r, Color(0.55, 0.73, 0.71, 0.28), false, 1.0)

	for road in _roads:
		var a := _world_to_map(road["start"])
		var b := _world_to_map(road["end"])
		var w: float = maxf(1.5, float(road["width"]) * scale)
		draw_line(a, b, Color(0.52, 0.58, 0.60, 1.0), w)
		draw_line(a, b, Color(0.78, 0.82, 0.80, 0.55), maxf(0.8, w - 3.0))

	# Hostiles, then the objective, then the player on top: the player is never hidden.
	for entry in _blips:
		if not entry is Dictionary:
			continue
		var at: Vector3 = entry.get("at", Vector3.ZERO)
		var p := _world_to_map(Vector2(at.x, at.z))
		if not inner.has_point(p):
			continue
		var hostile := bool(entry.get("hostile", true))
		draw_circle(p, 2.4, Color("E88771") if hostile else Color("8EBAB6"))

	if _objective != Vector3.INF:
		var o := _world_to_map(Vector2(_objective.x, _objective.z))
		o = o.clamp(inner.position, inner.end)
		var points := PackedVector2Array([
			o + Vector2(0.0, -5.0), o + Vector2(5.0, 0.0), o + Vector2(0.0, 5.0), o + Vector2(-5.0, 0.0),
		])
		draw_colored_polygon(points, Color("E0B77E"))

	var centre := size * 0.5
	# A wedge, not a dot: the minimap must show facing, or it is a picture of a place
	# rather than a picture of where you are in it.
	var forward := Vector2(sin(_yaw), -cos(_yaw))
	var left := Vector2(-forward.y, forward.x)
	var nose := centre - forward * 7.0
	var wing_l := centre - left * 5.0 + forward * 4.0
	var wing_r := centre + left * 5.0 + forward * 4.0
	draw_colored_polygon(PackedVector2Array([nose, wing_l, wing_r]), Color("F0EDE5"))

	# North mark: fixed to the plate, because the map is north-up.
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(4.0, 13.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color(0.55, 0.73, 0.71, 0.85))
	draw_line(Vector2(4.0, 26.0), Vector2(4.0, 18.0), Color(0.55, 0.73, 0.71, 0.7), 1.0)
