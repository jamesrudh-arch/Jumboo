extends SceneTree

var SavePaths: Node
## Verifies the alternate M02 public-confrontation consequence in an isolated campaign runtime.

var fails := 0
var scene: Node3D


func _c(ok: bool, label: String) -> void:
	if ok: print("M02PUBLIC PASS %s" % label)
	else:
		fails += 1
		print("M02PUBLIC FAIL %s" % label)


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var packed := load("res://scenes/m02_collection_route.tscn") as PackedScene
	scene = packed.instantiate() as Node3D
	root.add_child(scene)
	await process_frame
	await process_frame
	var mission: Node = scene.get_node("Mission")
	var player: CharacterBody3D = scene.get_node("Player")
	var van: Node3D = mission.get("_van")
	scene.get_node("RouteBoard").call("interact", player)
	var safety := 500
	while not bool(mission.get("_route_stopped")) and safety > 0:
		safety -= 1
		player.global_position = van.global_position + Vector3(0, .96, 8)
		mission.call("_process", .1)
		var active: Array = mission.get("_stop_active")
		var found: Array = mission.get("_stops_found")
		if active[0] and not found[0]:
			player.global_position = Vector3(-5.5, .96, -7.4)
			scene.get_node("StopOneEvidence").call("interact", player)
		if active[1] and not found[1]:
			player.global_position = Vector3(5.3, .96, -19.1)
			scene.get_node("StopTwoEvidence").call("interact", player)
	_c(safety > 0 and bool(mission.get("_done")[1]) and bool(mission.get("_done")[2]), "follow_and_both_stops_complete")
	var handle := scene.get_node("VanCargoHandle")
	handle.call("interact", player)
	var dialogue := scene.get_node("Dialogue")
	for _i in 12:
		if not dialogue.is_active() or dialogue.has_choices(): break
		dialogue.call("_advance")
	_c(dialogue.has_choices(), "public_branch_choice_presented")
	dialogue.call("_pick", "m02_public_confrontation")
	_c(String(mission.get("_decision")) == "public_confrontation", "public_choice_is_distinct_and_recorded")
	_c(bool(mission.get("_ledger_available")) and not bool(mission.get("_cargo_is_open"))
		and bool(mission.get("_hanlon").call("has_talked")),
		"public_intercept_uses_Hanlon_actor_not_the_quiet_door")
	var runtime: Node = scene.get_node("MissionRuntime")
	_c(bool(runtime.flags.get("m02_calloway_leverage", false)), "public_choice_creates_calloway_leverage_flag")
	scene.get_node("PaperLedger").call("interact", player)
	_c(bool(runtime.completed.get(2, false)), "public_route_can_complete_mission")
	print("M02PUBLIC RESULT %s failures=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)
