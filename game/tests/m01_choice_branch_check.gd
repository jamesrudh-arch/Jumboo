extends SceneTree

const SCENE := "res://scenes/ashfield.tscn"

var failures := 0


func _initialize() -> void:
	call_deferred("run_test")


func check(condition: bool, label: String) -> void:
	if condition:
		print("M01_CHOICE PASS: " + label)
	else:
		failures += 1
		push_error("M01_CHOICE FAIL: " + label)


func run_test() -> void:
	var suffix := str(Time.get_ticks_usec())
	var campaign = root.get_node_or_null("CampaignState")
	if campaign:
		campaign.save_path = "user://m01_choice_%s.json" % suffix
		campaign.temp_path = campaign.save_path + ".tmp"
		campaign.backup_path = campaign.save_path + ".bak"
		campaign.reset_fresh()
		campaign.save_game()

	var scene: Node = load(SCENE).instantiate()
	scene.get_node("Mission").checkpoint_path = "user://m01_choice_checkpoint_%s.json" % suffix
	root.add_child(scene)
	for _frame in 8:
		await process_frame
	var mission: Node = scene.get_node("Mission")
	var runtime: Node = scene.get_node("MissionRuntime")
	for key in ["found_latch", "found_drawers", "found_phone", "found_receipt"]:
		mission.on_world_event(key)
	for source_id in [21, 22, 23]:
		mission.on_world_event("footprint:%d" % source_id, {"source_id": source_id})
	mission.on_world_event("talk_mags")
	mission.choose_expose_mags()
	check(bool(mission.state.mags_exposed), "expose-Mags branch is playable")
	check(int(runtime.flags.get("local_heat", 0)) == 1, "exposing Mags raises local heat")
	check(
		campaign.state.choices.get("M01_THE_EMPTY_ROOM:mags", {}).get("option_id", "")
		== "expose_mags",
		"expose choice is persisted in campaign record"
	)
	check(
		int(campaign.state.world_flags.get("local_heat", 0)) == 1,
		"choice consequence persists to campaign world state"
	)
	mission.choose_protect_mags()
	check(not bool(mission.state.mags_protected), "committed expose choice cannot be reversed")
	mission.on_world_event("talk_calloway")
	mission.on_world_event("reach_flat")
	check(String(mission.phase) == "complete", "expose branch can still complete M01")
	check(
		campaign.state.campaign.completed_missions.has("M01_THE_EMPTY_ROOM"),
		"branch result advances campaign progression"
	)
	scene.queue_free()
	await process_frame
	print("M01_CHOICE RESULT failures=%d" % failures)
	quit(1 if failures else 0)
