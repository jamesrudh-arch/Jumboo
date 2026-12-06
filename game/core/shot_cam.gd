extends Node
## Screenshot camera. Places the player at a sequence of vantage points and captures the frame so
## the warehouse can actually be looked at, rather than described.

## Each entry: name, player position, camera yaw, camera pitch, camera distance
const PLAN := [
	["01_wake_bedroom", Vector3(-7.0, 0.1, -4.2), 200.0, -6.0, 3.2],
	["02_bed_and_mirror", Vector3(-7.6, 0.1, -3.4), 250.0, -8.0, 3.6],
	["03_training_bay", Vector3(6.6, 0.1, -3.0), 150.0, -6.0, 4.2],
	["04_workbench", Vector3(-7.6, 0.1, 2.6), 275.0, -10.0, 3.8],
	["05_phone_table", Vector3(7.0, 0.1, 1.6), 70.0, -8.0, 3.4],
	["06_shutter_closed", Vector3(0, 0.1, 3.0), 180.0, -4.0, 4.6],
	["07_shutter_open", Vector3(0, 0.1, 4.6), 180.0, -4.0, 5.0],
	["08_yard", Vector3(0, 0.1, 14.0), 200.0, -6.0, 6.0],
	["09_room_wide", Vector3(-2.0, 0.1, 3.0), 160.0, -4.0, 9.5],
	["10_marcus_closeup", Vector3(-6.6, 0.1, -3.0), 190.0, -3.0, 2.2],
]

var main: Node3D
var _shots: Array = []
var _i := 0
var _t := 0.0
var _armed := false

func _ready() -> void:
	main = get_parent()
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
	main.camera_rig.pitch = entry[3]
	main.camera_rig.distance = entry[4]

	# Let the camera settle and the frame render
	if _t > 0.55:
		print("SHOT_AT %s" % entry[0])
		_i += 1
		_t = 0.0
