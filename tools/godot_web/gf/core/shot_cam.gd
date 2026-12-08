extends Node
## Screenshot camera. Places the player at a sequence of vantage points and captures the frame so
## the warehouse can actually be looked at, rather than described.

## Each entry: name, player position, camera yaw, camera pitch, camera distance
const PLAN := [
	["01_wake_bedroom", Vector3(6.0, 0.1, 7.0), Vector3(-2.6, 1.64, -3.2),
		Vector3(-8.4, 0.95, -7.4)],
	["02_bedroom_wide", Vector3(6.0, 0.1, 7.0), Vector3(-2.2, 1.70, -3.8),
		Vector3(-8.8, 0.8, -7.2)],
	["03_training_bay", Vector3(-9.0, 0.1, 6.0), Vector3(4.4, 2.30, 1.6),
		Vector3(8.4, 1.10, -5.2)],
	["04_workbench", Vector3(7.0, 0.1, 7.0), Vector3(-6.6, 1.68, 3.4), Vector3(-9.9, 0.9, 2.2)],
	["05_phone_table", Vector3(-8.0, 0.1, 6.0), Vector3(6.4, 1.66, -0.6), Vector3(8.7, 0.9, 1.5)],
	["06_storage_aisle", Vector3(-9.0, 0.1, -6.0), Vector3(-3.4, 1.70, 8.6), Vector3(0.6, 0.6, 2.8)],
	["07_shutter_closed", Vector3(-9.0, 0.1, -6.0), Vector3(0.0, 1.62, 4.2), Vector3(0.0, 1.3, 8.2)],
	["08_shutter_open", Vector3(-9.0, 0.1, -6.0), Vector3(0.0, 2.05, 3.0), Vector3(0.0, 1.1, 14.0),
		"open_door"],
	["09_yard", Vector3(-9.0, 0.1, -6.0), Vector3(0.0, 1.66, 15.6), Vector3(0.0, 1.4, 6.0)],
	["09b_yard_wide", Vector3(-9.0, 0.1, -6.0), Vector3(1.6, 1.80, 19.4), Vector3(-1.0, 1.2, 8.6)],
	["14_rack_island", Vector3(-9.0, 0.1, -6.0), Vector3(3.2, 1.90, 6.6), Vector3(9.6, 0.9, 2.4)],
	["15_courtyard_gate", Vector3(-9.0, 0.1, -6.0), Vector3(0.6, 1.75, 13.0), Vector3(0.0, 1.1, 20.0)],
	["10_room_wide", Vector3(-9.0, 0.1, -6.0), Vector3(0.0, 2.95, 7.6),
		Vector3(0.0, 0.90, -9.0)],
	["11_training_props", Vector3(-9.0, 0.1, -6.0), Vector3(4.2, 1.58, -1.8),
		Vector3(8.8, 1.05, -5.0)],
	["12_mirror", Vector3(6.0, 0.1, 7.0), Vector3(-4.4, 1.60, -7.4),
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
var _tagged := false

## Fires a plan entry's action the first time that entry is reached.
func _act(entry: Array) -> void:
	if entry.size() < 5:
		return
	if entry[4] == "open_door" and main.get("level") != null:
		main.get("level").open_roller_door()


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
	_cam.current = true
	_cam.look_at(entry[3], Vector3.UP)
	if not _tagged:
		_act(entry)

	# The web harness reads the framebuffer back one presented frame late, so the tag has to be
	# printed only after the camera has already been on screen for a couple of frames, and the
	# camera must still be there for one more after that. Printing on the frame the camera moves
	# saved the *next* shot's view under this shot's name.
	if not _tagged and _t > 1.1:
		_tagged = true
		print("SHOT_AT %s" % entry[0])
	elif _tagged and _t > 1.8:
		_i += 1
		_t = 0.0
		_tagged = false
