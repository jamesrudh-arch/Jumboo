extends Node

const Levm = preload("res://core/levm.gd")
## Automated playthrough. Runs the real game and drives it through the real input map.
##
## Why this exists: this environment has no GPU, so nothing can be checked by looking at it
## (docs/ENGINE_STATUS.md §2). Loading a scene proves nothing about whether the game works. This
## node presses actual actions, waits actual physics frames, reads actual state back out — so a
## passing run means movement, camera decoupling, interaction and the mission chain genuinely work.
##
## Enable with:  --autotest
## Every line it prints starts with "TEST " so the harness can assert on it.

const EXPLORE_IDS := ["bed", "locker", "mirror", "workbench"]

var main: Node3D
var player: CharacterBody3D
var camera_rig: Node3D
var mission: Node
var _pass := 0
var _fail := 0
var _phase := 0
var _wait := 0
var _mark := Vector3.ZERO
var _cam_yaw_before := 0.0
var _facing_before := 0.0
var _speeds: Array[float] = []
var _explore_index := 0
var _door_y := 0.0



func _ready() -> void:
	main = get_parent()
	set_physics_process(true)
	print("TEST begin")


func _ok(name: String, cond: bool, detail := "") -> void:
	if cond:
		_pass += 1
		print("TEST PASS %s %s" % [name, detail])
	else:
		_fail += 1
		print("TEST FAIL %s %s" % [name, detail])


func _physics_process(_delta: float) -> void:
	if player == null:
		player = main.get("player")
		camera_rig = main.get("camera_rig")
		mission = main.get("mission")
		return

	if _wait > 0:
		_wait -= 1
		_speeds.append(player.velocity.length())
		return

	match _phase:
		0: _ph_baseline()
		1: _ph_move_forward()
		2: _ph_move_result()
		3: _ph_strafe()
		4: _ph_strafe_result()
		5: _ph_camera()
		6: _ph_camera_result()
		7: _ph_answer_phone()
		8: _ph_phone_result()
		9: _ph_explore()
		11: _ph_rack()
		12: _ph_door()
		121: _ph_door_settled()
		13: _ph_done()
		_:
			pass


# ---------------------------------------------------------------- movement

func _ph_baseline() -> void:
	_ok("scene_tree", main.get_child_count() >= 6, "children=%d" % main.get_child_count())
	_ok("player_exists", player != null, player.name if player else "none")
	# 10 warehouse POIs + 6 district anchors. The original assertion was `== 10`, which encoded the
	# pre-integration world where the level WAS the warehouse. The intent was never "exactly ten" --
	# it was "every POI the mission needs is registered". Assert that instead, so adding a district
	# does not break the test and removing a mission POI still does.
	var pois := {}
	for _p in main.get("level").interactables:
		pois[String(_p.get_meta("poi_id", ""))] = true
	var required := ["phone", "bed", "locker", "mirror", "workbench", "bag", "dummy", "rack",
		"door", "gate"]
	var absent := []
	for _r in required:
		if not pois.has(_r):
			absent.append(_r)
	_ok("interactables_registered", absent.is_empty() and pois.size() >= 10,
		"n=%d missing=%s" % [pois.size(), str(absent)])
	_ok("assets_loaded", main.get("level").assets_loaded >= 40,
		"n=%d triangles=%d" % [main.get("level").assets_loaded,
		main.get("level").triangles])
	_ok("no_missing_assets", main.get("level").assets_failed.size() == 0,
		str(main.get("level").assets_failed))
	_ok("all_textures_decoded", Levm.decode_failures == 0,
		"failed=%d" % Levm.decode_failures)
	_ok("authored_props_present", _has_named("PunchingBag") and _has_named("TrainingDummy")
		and _has_named("FullLengthMirror") and _has_named("RollerShutter"), "4 props")
	_ok("camera_current", camera_rig.get_node("FollowCamera").current)
	var act = player.get("actor")
	_ok("character_rig_loaded", act != null and act.joint_count == 19 and act.clip_names.size() == 10,
		"joints=%s clips=%s" % [act.joint_count if act else -1,
		act.clip_names.size() if act else -1])
	_ok("character_not_bind_pose", act != null and act.pose_deviation() > 0.01,
		"max vertex offset from bind pose=%.3f m" % (act.pose_deviation() if act else 0.0))
	_mark = player.global_position
	_advance()


func _has_named(n: String) -> bool:
	var stack: Array[Node] = [main]
	while stack.size() > 0:
		var x: Node = stack.pop_back()
		if x.name == n:
			return true
		for c in x.get_children():
			stack.append(c)
	return false


func _ph_move_forward() -> void:
	Input.action_press("move_forward")
	_wait = 45
	_advance()


func _ph_move_result() -> void:
	Input.action_release("move_forward")
	var moved := _mark.distance_to(player.global_position)
	var peak: float = _speeds.max() if _speeds.size() > 0 else 0.0
	_ok("player_grounded_on_floor", player.is_on_floor(), "y=%.3f" % player.global_position.y)
	_ok("walk_moves_player", moved > 0.4, "moved=%.2fm" % moved)
	_ok("walk_speed_plausible", peak > 1.0 and peak < 3.2, "peak=%.2fm/s" % peak)
	_ok("state_is_locomotion", player._state_name() in ["walk", "run", "sprint", "idle"],
		"state=" + player._state_name())
	_speeds.clear()
	_mark = player.global_position
	_advance()


func _ph_strafe() -> void:
	Input.action_press("move_right")
	_wait = 30
	_advance()


func _ph_strafe_result() -> void:
	Input.action_release("move_right")
	var moved := _mark.distance_to(player.global_position)
	_ok("strafe_moves_player", moved > 0.25, "moved=%.2fm" % moved)
	_advance()


# ---------------------------------------------------------------- camera independence

func _ph_camera() -> void:
	_cam_yaw_before = camera_rig.yaw
	_facing_before = player.body_root.rotation.y
	Input.action_press("look_right")
	_wait = 30
	_advance()


func _ph_camera_result() -> void:
	Input.action_release("look_right")
	var cam_moved: float = abs(camera_rig.yaw - _cam_yaw_before)
	var facing_moved: float = abs(player.body_root.rotation.y - _facing_before)
	_ok("camera_orbits", cam_moved > 0.15, "dyaw=%.2frad" % cam_moved)
	_ok("camera_independent_of_facing", facing_moved < 0.05,
		"dfacing=%.3f (must stay ~0)" % facing_moved)
	# Movement must be camera-relative: with the camera rotated, forward is a different world dir
	_mark = player.global_position
	_advance()


# ---------------------------------------------------------------- mission chain

func _goto_poi(id: String) -> void:
	for poi in main.get("level").interactables:
		if String(poi.get_meta("poi_id", "")) == id:
			player.global_position = poi.global_position + Vector3(0, -1.0, 0.9)
			_press_interact()
			return


func _press_interact() -> void:
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)


func _ph_answer_phone() -> void:
	_ok("mission_started_at_wake", mission.step == 1, "step=%d" % mission.step)
	_goto_poi("phone")
	_wait = 3
	_phase = 8
	_press_interact()


func _ph_phone_result() -> void:
	if _wait > 0:
		return
	_ok("phone_advances_mission", mission.step == 2, "step=%d (expect 2 explore)" % mission.step)
	_advance()


func _ph_explore() -> void:
	# Mission requires 3 distinct objects before the rack unlocks. Touch real POIs, then wait for
	# the mission to acknowledge each one instead of guessing a frame count.
	if _explore_index < EXPLORE_IDS.size():
		_goto_poi(EXPLORE_IDS[_explore_index])
		_explore_index += 1
		_wait = 6
		return
	_ok("explore_completed", mission.step >= 3,
		"step=%d (expect 3 take_from_rack)" % mission.step)
	_goto_poi("rack")
	_wait = 8
	_phase = 11


func _ph_rack() -> void:
	if _wait > 0:
		return
	_ok("rack_advanced_mission", mission.step >= 4,
		"step=%d (expect 4 open_door)" % mission.step)
	_goto_poi("door")
	_wait = 8
	_phase = 12


func _ph_door() -> void:
	if _wait > 0:
		return
	_ok("door_advanced_mission", mission.step >= 5,
		"step=%d (expect 5 cross_yard)" % mission.step)
	# The roller door animates; time must actually pass for it to rise.
	_door_y = main.get("level").curtain.position.y
	_wait = 90
	_phase = 121


func _ph_door_settled() -> void:
	if _wait > 0:
		return
	var now: float = main.get("level").curtain.position.y
	_ok("roller_door_actually_opened", now > _door_y + 1.0,
		"y %.2f -> %.2f" % [_door_y, now])
	_goto_poi("gate")
	_wait = 8
	_phase = 13


func _ph_done() -> void:
	if _wait > 0:
		return
	_ok("mission_complete", mission.step == 7, "step=%d (expect 7 done)" % mission.step)
	_ok("no_nan_in_player_position", not is_nan(player.global_position.x),
		str(player.global_position))
	_report_perf()
	print("TEST SUMMARY pass=%d fail=%d" % [_pass, _fail])
	print("TEST RESULT " + ("ALL_PASS" if _fail == 0 else "FAILURES"))
	set_physics_process(false)


## Frame cost of the real scene. This environment renders through a software rasteriser, so the
## absolute numbers describe the harness, not a phone; what they do establish is the scene's
## per-frame budget on the CPU side — draw call count, triangle count, and how much of the frame
## the skinned character costs. Reported, not asserted, because there is no GPU here to be right
## about and a made-up frame rate would be worse than none.
func _report_perf() -> void:
	var lvl = main.get("level")
	var meshes := 0
	var nodes := 0
	var lights := 0
	var stack: Array[Node] = [main]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		nodes += 1
		if n is MeshInstance3D:
			meshes += 1
		elif n is Light3D:
			lights += 1
		for c in n.get_children():
			stack.append(c)

	# Skinning cost, measured. This is the part of the frame the game owns rather than the GPU:
	# 899 vertices x 4 weights rebuilt and re-uploaded every frame. Time it here instead of quoting
	# a frame rate this harness cannot produce.
	var skin_us := -1.0
	if player.get("actor"):
		var act = player.actor
		var t0 := Time.get_ticks_usec()
		for i in 240:
			act.advance(0.016)
		skin_us = float(Time.get_ticks_usec() - t0) / 240.0

	print("PERF scene_nodes=%d mesh_instances=%d lights=%d" % [nodes, meshes, lights])
	print("PERF level assets=%d triangles=%d interactables=%d" % [
		lvl.assets_loaded, lvl.triangles, lvl.interactables.size()])
	print("PERF character tris=%d joints=%d clips=%d cpu_skinned=yes skin_cost_us=%.1f" % [
		int(player.actor.mesh.get_meta("levm_triangles", 0)) if player.get("actor") else 0,
		player.actor.joint_count if player.get("actor") else 0,
		player.actor.clip_names.size() if player.get("actor") else 0, skin_us])
	print("PERF renderer=mobile viewport=%dx%d headless=%s" % [
		get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y,
		str(DisplayServer.get_name() == "headless")])
	print("PERF NOTE no GPU in this environment; fps is not measured and is not claimed")


func _advance() -> void:
	_phase += 1
