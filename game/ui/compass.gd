extends Control

## The compass ribbon: a strip across the top of the screen showing where north is,
## where the objective is, and which way the camera faces.
##
## The reason this exists is simple: a third-person game on a phone has no mouse-look
## horizon. Without a compass the player cannot say which way they are going, and a
## city with no bearings is a set of streets that all look the same.

const HEIGHT := 40.0
const TICK_COUNT := 24
const DEGREES_VISIBLE := 150.0

var _heading := 0.0
var _objective_bearing := NAN
var _last_draw := -1.0


func place(view: Vector2) -> void:
	# Between the minimap (168 px wide, top-left) and the objective panel (top-right),
	# so the three never overlap at any width.
	var left := 18.0 + MinimapWidth + 16.0
	var right := view.x - 348.0
	var width: float = clampf(right - left, 260.0, 760.0)
	size = Vector2(width, HEIGHT)
	position = Vector2(left + maxf(0.0, (right - left - width) * 0.5), 18.0)


const MinimapWidth := 168.0


## Heading in radians, the same yaw the camera uses. Zero faces +Z.
func set_heading(yaw: float) -> void:
	_heading = yaw
	queue_redraw()


func set_objective_bearing(bearing: float) -> void:
	_objective_bearing = bearing
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	# Backing plate, so the tick marks survive a bright sky.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.055, 0.088, 0.114, 0.62))
	draw_line(Vector2(0.0, h - 0.5), Vector2(w, h - 0.5), Color(0.55, 0.73, 0.71, 0.35), 1.0)

	var font := ThemeDB.fallback_font
	var px_per_degree := w / DEGREES_VISIBLE
	# The world's north (+Z) is the reference; the camera's yaw is measured from it.
	var heading_deg := rad_to_deg(-_heading)
	for i in TICK_COUNT:
		var mark_deg := float(i) * 15.0
		var rel := wrapf(mark_deg - heading_deg, -180.0, 180.0)
		if absf(rel) > DEGREES_VISIBLE * 0.5:
			continue
		var x := w * 0.5 + rel * px_per_degree
		var major := i % 4 == 0
		var tick_h := 12.0 if major else 6.0
		draw_line(Vector2(x, h - 8.0 - tick_h), Vector2(x, h - 8.0), Color(0.94, 0.93, 0.90, 0.7 if major else 0.35), 1.0)
		if major:
			var label := _cardinal(i)
			draw_string(font, Vector2(x - 8.0, 16.0), label, HORIZONTAL_ALIGNMENT_CENTER, 16.0, 12,
				Color(0.94, 0.93, 0.90, 0.9))

	# Objective bearing, clamped to the ribbon edge so it is always readable as a
	# direction even when the objective is behind the player.
	if not is_nan(_objective_bearing):
		var obj_deg := rad_to_deg(-_objective_bearing)
		var rel := wrapf(obj_deg - heading_deg, -180.0, 180.0)
		rel = clampf(rel, -DEGREES_VISIBLE * 0.5, DEGREES_VISIBLE * 0.5)
		var x := w * 0.5 + rel * px_per_degree
		var points := PackedVector2Array([
			Vector2(x, h - 2.0), Vector2(x - 6.0, h - 12.0), Vector2(x + 6.0, h - 12.0),
		])
		draw_colored_polygon(points, Color("E0B77E"))

	# Centre mark: where the camera is actually pointing.
	draw_rect(Rect2(Vector2(w * 0.5 - 1.0, 2.0), Vector2(2.0, h - 4.0)), Color(0.94, 0.93, 0.90, 0.45))


## The compass' own labels. 0 degrees is +Z, which this city's maps call north.
func _cardinal(index: int) -> String:
	# Every 15 degrees, so the eight compass points are two ticks apart.
	match index % 24:
		0: return "N"
		4: return "NE"
		8: return "E"
		12: return "SE"
		16: return "S"
		20: return "SW"
	return ""
