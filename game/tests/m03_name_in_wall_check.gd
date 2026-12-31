extends SceneTree

var SavePaths: Node
## Drives the real M03 Ashfield scene/controller through both authored branches and preserves user save files.

var CAMPAIGN_PATH := ""
var CHECKPOINT_PATH := ""
var failures := 0
var campaign_original := ""
var campaign_existed := false
var checkpoint_original := ""
var checkpoint_existed := false


func _check(ok: bool, label: String, detail := "") -> void:
	if ok:
		print("M03 PASS %s" % label)
	else:
		failures += 1
		print("M03 FAIL %s %s" % [label, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("M03 BLOCKED: isolated test root missing")
		quit(86)
		return
	CAMPAIGN_PATH=SavePaths.path("campaign_save.json")
	CHECKPOINT_PATH=SavePaths.path("m03_checkpoint.json")
	campaign_existed = FileAccess.file_exists(CAMPAIGN_PATH)
	if campaign_existed: campaign_original = FileAccess.get_file_as_string(CAMPAIGN_PATH)
	checkpoint_existed = FileAccess.file_exists(CHECKPOINT_PATH)
	if checkpoint_existed: checkpoint_original = FileAccess.get_file_as_string(CHECKPOINT_PATH)
	var runtime_script = load("res://scripts/mission_runtime.gd")
	var locked_state = runtime_script.new()
	locked_state.ensure_loaded()
	var locked_file := FileAccess.open(CAMPAIGN_PATH,FileAccess.WRITE)
	locked_file.store_string(JSON.stringify(locked_state.save_state()));locked_file.close();locked_state.free()
	var locked_scene := (load("res://scenes/m03_name_in_the_wall.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(locked_scene)
	await process_frame;await process_frame;await process_frame
	var locked_mission:Node=locked_scene.get_node("Mission")
	_check(bool(locked_mission.get("_blocked")) and locked_scene.get_node_or_null("M03AshfieldTenement")==null,
		"M03_is_gated_until_real_M02_campaign_completion")
	locked_scene.queue_free();await process_frame
	var seed = runtime_script.new()
	seed.ensure_loaded()
	seed.begin(2)
	for i in seed.objectives_for(2).size(): seed.complete_objective(2, i)
	seed.record_decision(2, "quiet_seizure")
	var result: Dictionary = seed.finish(2)
	_check(bool(result.get("ok",false)), "seeded_campaign_has_completed_M02")
	var seed_file := FileAccess.open(CAMPAIGN_PATH, FileAccess.WRITE)
	seed_file.store_string(JSON.stringify(seed.save_state()))
	seed_file.close()
	seed.free()
	SavePaths.delete_file(CHECKPOINT_PATH)
	await _exercise_branch("m03_pay_rent")
	SavePaths.delete_file(CHECKPOINT_PATH)
	# Re-seed M02 so the second full-scene run starts with independent branch state.
	var branch_seed = runtime_script.new()
	branch_seed.ensure_loaded(); branch_seed.begin(2)
	for i in branch_seed.objectives_for(2).size(): branch_seed.complete_objective(2,i)
	branch_seed.record_decision(2,"quiet_seizure"); branch_seed.finish(2)
	var reset_file := FileAccess.open(CAMPAIGN_PATH,FileAccess.WRITE)
	reset_file.store_string(JSON.stringify(branch_seed.save_state()));reset_file.close();branch_seed.free()
	await _exercise_branch("m03_take_photo")
	_restore_file(CAMPAIGN_PATH,campaign_existed,campaign_original)
	_restore_file(CHECKPOINT_PATH,checkpoint_existed,checkpoint_original)
	print("M03 RESULT %s failures=%d" % ["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)


func _exercise_branch(option: String) -> void:
	var packed := load("res://scenes/m03_name_in_the_wall.tscn") as PackedScene
	var scene := packed.instantiate() as Node3D
	root.add_child(scene)
	await process_frame
	await process_frame
	await process_frame
	var mission: Node = scene.get_node("Mission")
	var player: CharacterBody3D = scene.get_node("Player")
	var runtime: Node = scene.get_node("MissionRuntime")
	var dialogue: Node = scene.get_node("Dialogue")
	_check(not bool(mission.get("_blocked")), "M03_is_campaign_unlocked_"+option)
	_check(String(mission.call("mission_title")) == "MISSION 03  ·  A NAME IN THE WALL", "bespoke_M03_scene_and_title")
	_check(scene.get_node_or_null("M03AshfieldTenement") != null, "Blender_tenement_integrated_into_Ashfield")
	_check(scene.get_node_or_null("Mags") != null and scene.get_node_or_null("Tenant") != null, "Mags_and_tenant_present")
	_check(mission.call("objective_count") == 5, "five_dossier_objectives_registered")

	# Reject a forged provenance tuple before accepting the actual source event.
	var mark: Node = scene.get_node("ScratchedMark")
	var forged: Dictionary = mission.call("handle_target_event","ScratchedMark","UNREGISTERED_SOURCE","M03_EVT_01_MARK",player)
	_check(forged.get("why","")=="source_contract_mismatch" and mission.call("active_objective_index")==0,
		"event_contract_rejects_forged_source_without_advancing")
	player.global_position = mark.global_position + Vector3(0,.95,1.0)
	var mark_result: Dictionary = mark.call("interact",player)
	var duplicate: Dictionary = mission.call("handle_target_event","ScratchedMark","M03_SOURCE_MARK","M03_EVT_01_MARK",player)
	_check(bool(mark_result.get("ok",false)) and duplicate.get("why","") == "duplicate_event", "mark_evidence_is_provenance_checked_and_idempotent")
	_check(mission.call("active_objective_index")==1, "mark_unlocks_Theo_message_comparison")

	var mags: Node = scene.get_node("Mags")
	player.global_position = mags.global_position + Vector3(0,0,.9)
	_check(bool(mags.call("can_interact")), "Mags_offers_M03_contextual_dialogue")
	mags.call("interact",player)
	_check(bool(mission.get("_mags_spoken")), "Mags_dialogue_is_connected_to_M03")

	var messages: Node = scene.get_node("TheoMessages")
	player.global_position = messages.global_position + Vector3(0,.9,1.0)
	var message_result: Dictionary = messages.call("interact",player)
	_check(bool(message_result.get("ok",false)) and bool(runtime.flags.get("m03_mark_matches_theo_messages",false)), "Theo_message_match_persisted")

	var door: Node = scene.get_node("ServiceDoor")
	player.global_position = door.global_position + Vector3(0,0,1.0)
	var door_result: Dictionary = door.call("interact",player)
	_check(bool(door_result.get("ok",false)) and bool(mission.get("_door_open")), "real_service_door_opens")
	mission.call("_process",.01)
	_check(not bool(mission.call("objective_is_done",2)), "service_stair_is_not_completed_by_door_press")
	player.global_position = Vector3(.12,.96,-4.5)
	mission.call("_process",.01)
	_check(bool(mission.call("objective_is_done",2)), "service_stair_requires_player_position_inside")

	var cavity: Node = scene.get_node("WallCavity")
	player.global_position = cavity.global_position + Vector3(.05,-.35,.8)
	var cavity_result: Dictionary = cavity.call("interact",player)
	_check(bool(cavity_result.get("ok",false)) and bool(mission.get("_cavity_found")), "cavity_reveals_stub_and_cut_photograph")
	_check(bool(runtime.flags.get("m03_debt_stub_recovered",false)) and bool(runtime.flags.get("m03_blue_ledger_first_reference",false)), "Dunne_account_and_first_Blue_Ledger_reference_persist")
	_check(float(mission.get("_alert_remaining")) > 0.0, "watcher_return_window_starts_after_cavity")

	# Force the actual authored retry handler; it restores a valid checkpoint and retains prior evidence/choice.
	mission.call("_retry_from_watchers")
	_check(int(mission.get("_retry_count"))==1 and bool(mission.get("_evidence").has("M03_EVT_04_CAVITY")), "watcher_failure_restores_checkpoint_and_keeps_evidence")
	var tenant: Node = scene.get_node("Tenant")
	player.global_position = tenant.global_position + Vector3(0,0,.9)
	_check(bool(tenant.call("can_interact")), "tenant_choice_is_reachable_after_cavity")
	tenant.call("interact",player)
	for _i in 20:
		if bool(dialogue.call("has_choices")): break
		if bool(dialogue.call("is_active")): dialogue.call("_advance")
	_check(bool(dialogue.call("has_choices")), "tenant_presents_authored_social_choice")
	dialogue.call("_pick",option)
	_check(String(runtime.decisions.get(3,""))==option, "branch_choice_is_saved_in_campaign_runtime_"+option)
	if option == "m03_pay_rent":
		_check(bool(runtime.flags.get("m03_rent_paid",false)) and bool(runtime.flags.get("m03_tenant_safe_witness",false)) and bool(runtime.flags.get("m03_photo_consent",false)), "rent_payment_and_safe_witness_flags_recorded_amount_deduction_not_implemented")
		_check(not bool(runtime.flags.get("m03_tenant_distrust",false)) and not bool(runtime.flags.get("m03_photo_without_consent",false)), "rent_branch_excludes_distrust_flags")
	else:
		_check(bool(runtime.flags.get("m03_tenant_distrust",false)) and bool(runtime.flags.get("m03_photo_without_consent",false)), "unconsented_photo_sets_future_distrust")
		_check(not bool(runtime.flags.get("m03_rent_paid",false)) and not bool(runtime.flags.get("m03_tenant_safe_witness",false)), "photo_branch_excludes_paid_witness_flags")

	var roof: Node = scene.get_node("RoofExit")
	player.global_position = roof.global_position + Vector3(.2,-.1,.6)
	var exit_result: Dictionary = roof.call("interact",player)
	_check(bool(exit_result.get("ok",false)) and bool(runtime.completed.get(3,false)), "physical_roof_exit_finishes_campaign_mission_3")
	_check(bool(runtime.save_to(CAMPAIGN_PATH)), "campaign_snapshot_written_after_M03")
	var reload = load("res://scripts/mission_runtime.gd").new()
	reload.ensure_loaded()
	_check(bool(reload.load_from(CAMPAIGN_PATH)) and bool(reload.completed.get(3,false)), "M03_completion_survives_runtime_reload")
	reload.free()
	scene.queue_free()
	await process_frame


func _restore_file(path: String, existed: bool, contents: String) -> void:
	if existed:
		var file := FileAccess.open(path,FileAccess.WRITE)
		if file:
			file.store_string(contents);file.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
