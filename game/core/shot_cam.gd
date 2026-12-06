extends Node
## Screenshot camera. Places the player at a sequence of vantage points and captures the frame so
## the warehouse can actually be looked at, rather than described.

## Each entry: name, player position, camera yaw, camera pitch, camera distance
const PLAN := [
	["01_wake_bedroom", Vector3(6.0, 0.1, 7.0), Vector3(-7.0, 1.62, -2.0),
		Vector3(-8.6, 0.9, -7.0)],
	["02_bedroom_wide", Vector3(6.0, 0.1, 7.0), Vector3(-2.2, 1.70, -3.8),
		Vector3(-8.8, 0.8, -7.2)],
	["03_training_bay", Vector3(-8.0, 0.1, 6.0), Vector3(2.6, 1.66, 0.6), Vector3(8.4, 1.0, -5.2)],
	["04_workbench", Vector3(7.0, 0.1, 7.0), Vector3(-6.6, 1.68, 3.4), Vector3(-9.9, 0.9, 2.2)],
	["05_phone_table", Vector3(-8.0, 0.1, 6.0), Vector3(6.4, 1.66, -0.6), Vector3(8.7, 0.9, 1.5)],
	["06_storage_aisle", Vector3(-9.0, 0.1, -6.0), Vector3(-3.4, 1.70, 8.6), Vector3(0.6, 0.6, 2.8)],
	["07_shutter_closed", Vector3(-9.0, 0.1, -6.0), Vector3(0.0, 1.62, 4.2), Vector3(0.0, 1.3, 8.2)],
	["08_shutter_open", Vector3(-9.0, 0.1, -6.0), Vector3(0.0, 1.62, 4.4), Vector3(0.0, 1.2, 14.0)],
	["09_yard", Vector3(-9.0, 0.1, -6.0), Vector3(0.0, 1.66, 10.2), Vector3(0.0, 1.0, 20.0)],
	["10_room_wide", Vector3(-9.0, 0.1, -6.0), Vector3(2.0, 1.78, 9.8),
		Vector3(2.0, 1.05, -9.0)],
	["11_training_props", Vector3(-9.0, 0.1, -6.0), Vector3(4.2, 1.58, -1.8),
		Vector3(8.8, 1.05, -5.0)],
	["12_mirror", Vector3(-9.0, 0.1, -6.0), Vector3(-3.6, 1.55, -5.6),
		Vector3(-6.4, 1.15, -8.5)],
	["13_marcus_closeup", Vector3(-6.6, 0.1, -3.0), Vector3(-6.6, 1.42, -4.4),
		Vector3(-6.6, 1.35, -3.0)],
]

var main: Node3D
var _shots: Array = []
var _i := 0
var _t := 0.0
var _armed := false
var _cam: Camera3D = null

func _ready() -> void:
	main = get_parent()
	# A camera of its own, at a known height, aimed at a known point. The follow camera hangs
	# behind the player's shoulder and frames whatever happens to be in front of him, which is not
	# what a room survey needs.
	_cam = Camera3D.new()
	_cam.name = "SurveyCamera"
	_cam.fov = 68.0
	add_child(_cam)
	_cam.current = true
	set_process(true)


func _process(delta: float) -> void:
	if not _armed:
		_armed = true
		print("SHOT begin plan=%d" % PLAN.size())
		return
	_t += delta
	if _i >= PLAN.size():
		if _t > 1.0:
			print("SHOT done count=%d" % PLAN.size())
			set_process(false)
		return

	var entry = PLAN[_i]
	main.player.global_position = entry[1]
	main.camera_rig.yaw = deg_to_rad(entry[2])
	main.camera_rig.pitch = -4.0
	main.camera_rig.distance = 4.0
	_cam.global_position = entry[2]
	var target: Vector3 = entry[3]
	_cam.look_at(target, Vector3.UP)

	# Let the camera settle and the frame render
	if _t > 0.55:
		print("SHOT_AT %s" % entry[0])
		_i += 1
		_t = 0.0
