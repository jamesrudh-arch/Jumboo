extends Node3D
## LEVERAGE — Cinder City. Entry point.
##
## Assembles the running game from its parts: input map, warehouse, Marcus, camera, HUD, mission.
## Nothing here duplicates work that a subsystem already owns.
##
## This replaces the old boot smoke test. That file only built a lit box to prove the renderer came
## up; it has no gameplay in it and is not used.

const InputActions = preload("res://core/input_map.gd")
const World = preload("res://world/world.gd")
const Player = preload("res://actors/player.gd")
const CameraRig = preload("res://actors/camera_rig.gd")
const Hud = preload("res://ui/hud.gd")
const Mission01 = preload("res://missions/mission_01.gd")
const SelfTest = preload("res://core/selftest.gd")
const ShotCam = preload("res://core/shot_cam.gd")

var level: Node3D
var player: CharacterBody3D
var camera_rig: Node3D
var hud: CanvasLayer
var mission: Node
var _frames := 0


func _ready() -> void:
	print("BOOT engine=" + Engine.get_version_info().get("string", "?"))
	print("BOOT renderer=" + str(ProjectSettings.get_setting("rendering/renderer/rendering_method")))
	print("BOOT viewport=" + str(get_viewport().get_visible_rect().size))

	InputActions.install()
	_build_environment()
	_build_level()
	_build_player()
	_build_camera()
	_build_hud()
	_build_mission()

	if "--shotcam" in OS.get_cmdline_args():
		var sc := ShotCam.new()
		sc.name = "ShotCam"
		add_child(sc)

	# Automated playthrough, enabled by --autotest. Never runs in a normal boot.
	if "--autotest" in OS.get_cmdline_user_args() or "--autotest" in OS.get_cmdline_args():
		var st := SelfTest.new()
		st.name = "SelfTest"
		add_child(st)

	if level.has_method("stats"):
		var ws: Dictionary = level.stats
		print("BOOT world nodes=%d omni=%d tris=%d districts=%d"
			% [ws["nodes"], ws["omni"], ws["tris"], level.city.DISTRICTS.size()])
	print("BOOT scene_ready children=%d" % get_child_count())
	# Deferred so the first physics frame has already placed everything before the mission starts.
	mission.begin.call_deferred()
	_stamp()


func _build_environment() -> void:
	var env := WorldEnvironment.new()
	env.name = "Environment"
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.085, 0.10, 0.145)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.30, 0.32, 0.38)
	e.ambient_light_energy = 0.42
	# Mobile renderer: keep effects that cost nothing and skip the ones that do.
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = false
	e.ssao_enabled = false
	env.environment = e
	add_child(env)


## The integrated world: six canon districts, the warehouse, and pedestrians, composed by
## world/world.gd. `level` points at the world shell so mission_01's `level.interactables` and
## `level.open_roller_door()` keep working unchanged -- the shell forwards both to the warehouse.
func _build_level() -> void:
	level = World.new()
	level.name = "World"
	add_child(level)


func _build_player() -> void:
	player = Player.new()
	player.name = "Marcus"
	# Wake position: beside the bed, facing the room.
	# The world owns the spawn point so it stays correct if the warehouse site ever moves.
	player.position = level.spawn_point()
	add_child(player)


func _build_camera() -> void:
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	camera_rig.target = player
	add_child(camera_rig)
	player.camera = camera_rig.get_node("FollowCamera")


func _build_hud() -> void:
	hud = Hud.new()
	hud.name = "HUD"
	add_child(hud)


func _build_mission() -> void:
	mission = Mission01.new()
	mission.name = "Mission01"
	mission.player = player
	mission.level = level
	mission.hud = hud
	add_child(mission)
	mission.connect("mission_complete", _on_mission_complete)
	player.interacted.connect(_on_player_interacted)


func _on_player_interacted(id: String) -> void:
	print("INTERACT " + id)


func _on_mission_complete() -> void:
	print("STORY mission01=complete")


# ---------------------------------------------------------------- test instrumentation

## The harness cannot see pixels, so the game reports its own state. This is how movement, camera
## and mission progress are verified: real values read out of the running engine, not by hope.
func _stamp() -> void:
	print("BOOT frames=0 ok")


func _physics_process(_delta: float) -> void:
	_frames += 1

	# Camera must be independent of facing: report both so the test can prove they differ.
	if player and camera_rig:
		var facing := rad_to_deg(player.body_root.rotation.y)
		var cam_yaw := rad_to_deg(camera_rig.yaw)
		if _frames % 30 == 0:
			hud.set_state_text(
				"state=%s pos=(%.1f, %.1f, %.1f) cam_yaw=%.0f facing=%.0f step=%d"
				% [player._state_name(), player.position.x, player.position.y,
				player.position.z, cam_yaw, facing, mission.step])

	if _frames == 60:
		print("BOOT frames=60")
	if _frames == 180:
		print("BOOT frames=180 scene_ok=true")
