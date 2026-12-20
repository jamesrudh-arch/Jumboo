extends AnimatableBody3D
## A real, imported Kenney delivery vehicle moving on the Ashfield road through authored collection stops.
## The path is deliberately finite: it arrives at the collection garage and exposes its ledger interaction.

signal stop_reached(stop_index: int)

@export var cruise_speed := 3.0
@export var stop_duration := 7.0

var route_active := false
var parked_at_garage := false
var _waypoints: Array[Vector3] = [
	Vector3(0.0, 0.0, 16.0), Vector3(0.0, 0.0, -10.0), Vector3(0.0, 0.0, -45.0)
]
var _waypoint_index := 0
var _pause_remaining := 0.0
var _last_stop := -1


func _ready() -> void:
	add_to_group("courier_vehicle")


func start_route(from_waypoint: int = 0) -> void:
	_waypoint_index = clampi(from_waypoint, 0, _waypoints.size() - 1)
	_pause_remaining = 0.0
	_last_stop = _waypoint_index - 1
	parked_at_garage = false
	route_active = true


func park_at_garage() -> void:
	route_active = false
	parked_at_garage = true
	position = Vector3(0.0, 0.1, -45.0)


func _physics_process(delta: float) -> void:
	if not route_active or parked_at_garage:
		return
	if _pause_remaining > 0.0:
		_pause_remaining = maxf(0.0, _pause_remaining - delta)
		return
	var destination: Vector3 = _waypoints[_waypoint_index]
	var offset := destination - position
	offset.y = 0.0
	if offset.length() <= 0.5:
		position = destination + Vector3.UP * 0.1
		if _waypoint_index < _waypoints.size() - 1:
			if _last_stop != _waypoint_index:
				_last_stop = _waypoint_index
				_pause_remaining = stop_duration
				# Waypoint 0 and 1 are the two collection stops; waypoint 2 is the garage.
				emit_signal("stop_reached", _waypoint_index)
			_waypoint_index += 1
		else:
			route_active = false
			parked_at_garage = true
			emit_signal("stop_reached", 2)
		return
	var direction := offset.normalized()
	if direction.length_squared() > 0.9:
		rotation.y = atan2(direction.x, direction.z)
	position = position + direction * cruise_speed * delta
