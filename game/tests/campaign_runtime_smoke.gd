extends SceneTree

const CampaignStateScript = preload("res://campaign/campaign_state.gd")
const MissionRuntimeScript = preload("res://campaign/mission_runtime.gd")
const MissionDefinitionScript = preload("res://campaign/mission_definition.gd")
const InteractionTargetScript = preload("res://campaign/interaction_target.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run_test")


func check(condition: bool, label: String) -> void:
	if condition:
		print("CAMPAIGN_RUNTIME PASS: " + label)
	else:
		failures += 1
		push_error("CAMPAIGN_RUNTIME FAIL: " + label)


func run_test() -> void:
	var suffix := str(Time.get_ticks_usec())
	var store = CampaignStateScript.new()
	store.save_path = "user://framework_smoke_%s.json" % suffix
	store.temp_path = store.save_path + ".tmp"
	store.backup_path = store.save_path + ".bak"
	root.add_child(store)
	store.reset_fresh()
	var runtime = MissionRuntimeScript.new()
	runtime.campaign_state = store
	root.add_child(runtime)
	var interaction_target = InteractionTargetScript.new()
	interaction_target.interaction_id = "test_interaction"
	interaction_target.one_shot = true
	var interaction_events: Array[String] = []
	interaction_target.interacted.connect(
		func(_actor: Node, interaction_id: String) -> void:
			interaction_events.append(interaction_id)
	)
	check(interaction_target.interact(null), "world target accepts a valid contextual interaction")
	interaction_target.consume()
	check(
		interaction_events == ["test_interaction"] and not interaction_target.can_interact(null),
		"one-shot target emits once and then disables itself"
	)

	var base_definition := {
		"id": "TEST_FRAMEWORK_BASE",
		"prerequisites": [],
		"objectives":
		[{"id": "base_complete", "event": "confirm", "target": "start", "required": true}],
	}
	check(runtime.start(base_definition), "mission can start without prerequisites")
	var competing_runtime = MissionRuntimeScript.new()
	competing_runtime.campaign_state = store
	root.add_child(competing_runtime)
	check(
		not competing_runtime.start({"id": "TEST_COMPETING_MISSION", "objectives": []}),
		"one active mission prevents a disconnected competing mission from taking ownership"
	)
	check(not runtime.complete(), "required objective gates completion")
	check(
		not store.complete_mission("TEST_FRAMEWORK_BASE"),
		"state service independently enforces required objectives"
	)
	check(
		runtime.report_event("confirm", "wrong_target").is_empty(),
		"unmatched interaction cannot advance objective"
	)
	check(
		runtime.report_event("confirm", "start").has("base_complete"),
		"typed target event advances objective"
	)
	check(runtime.complete(), "completed objective transitions mission")

	var definition = MissionDefinitionScript.new()
	definition.mission_id = "TEST_FRAMEWORK_DEPENDENT"
	definition.prerequisite_ids.assign(["TEST_FRAMEWORK_BASE"])
	definition.objectives.assign([
		{"id": "inspect", "event": "inspect", "target": "object_01", "required": true},
		{"id": "record", "event": "collect_evidence", "target": "evidence_01", "required": true},
		{"id": "choose", "event": "decision", "target": "choice_01", "required": true},
		{"id": "optional", "event": "talk", "target": "optional_contact", "required": false},
	])
	definition.choices = {"approach": ["option_a", "option_b"]}
	check(
		runtime.start_definition(definition), "resource-authored mission unlocks after prerequisite"
	)
	check(
		not runtime.report_event("inspect", "unrelated").size(),
		"objectives filter unrelated scene events"
	)
	check(
		runtime.report_event("inspect", "object_01").has("inspect"),
		"investigation interaction completes objective"
	)
	check(
		runtime.set_checkpoint("after_inspection"),
		"checkpoint snapshots objective state and persists"
	)
	var checkpoint_copy = CampaignStateScript.new()
	checkpoint_copy.save_path = store.save_path
	checkpoint_copy.temp_path = store.temp_path
	checkpoint_copy.backup_path = store.backup_path
	root.add_child(checkpoint_copy)
	var checkpoint_mission: Dictionary = checkpoint_copy.state.get("missions", {}).get(
		"TEST_FRAMEWORK_DEPENDENT", {}
	)
	check(
		checkpoint_mission.get("objectives", {}).get("inspect", {}).get("complete", false),
		"active mission objective is durable across a separate state owner"
	)
	check(
		not store.transfer_knowledge("transfer_01", "recipient_01", ["evidence_01"], ["fact_01"]),
		"knowledge transfer is blocked until its evidence exists"
	)
	check(
		not store.knows_fact("unexposed_recipient", "fact_01"),
		"knowledge does not propagate implicitly"
	)
	var evidence_interaction := {
		"evidence_id": "evidence_01",
		"evidence_record":
		{"source": "test_source", "integrity": "original", "reliability": "unverified"},
	}
	check(
		runtime.report_interaction(
			"evidence_target", "collect_evidence", "evidence_01", evidence_interaction
		),
		"integrated evidence interaction records provenance and advances objective"
	)
	check(
		store.transfer_knowledge("transfer_01", "recipient_01", ["evidence_01"], ["fact_01"]),
		"knowledge moves only through an explicit evidence-sharing event"
	)
	check(store.knows_fact("recipient_01", "fact_01"), "named recipient learns transferred fact")
	check(
		not runtime.commit_choice("approach", "invented_option"),
		"undefined decision option is rejected"
	)
	check(
		runtime.commit_choice("approach", "option_a", {"world_test_flag": true}),
		"declared choice records consequence"
	)
	check(not runtime.commit_choice("approach", "option_b"), "decision commit cannot be duplicated")
	check(runtime.fail_and_recover("test recovery"), "failure restores latest checkpoint")
	check(
		runtime.is_objective_complete("inspect") and not runtime.is_objective_complete("record"),
		"recovery preserves checkpoint and rolls back later objective"
	)
	check(
		(
			not store.state.evidence.has("evidence_01")
			and not store.knows_fact("recipient_01", "fact_01")
			and not store.state.choices.has("TEST_FRAMEWORK_DEPENDENT:approach")
		),
		"checkpoint recovery rolls back later evidence, knowledge and choice"
	)
	check(
		runtime.report_interaction(
			"evidence_target", "collect_evidence", "evidence_01", evidence_interaction
		),
		"recovered mission can retry the evidence interaction"
	)
	check(
		store.transfer_knowledge("transfer_01", "recipient_01", ["evidence_01"], ["fact_01"]),
		"replayed checkpoint can repeat the rolled-back transfer exactly once"
	)
	check(
		runtime.commit_choice("approach", "option_a", {"world_test_flag": true}),
		"recovered decision can be committed after its earlier commit was rolled back"
	)
	check(
		runtime.report_event("decision", "choice_01").has("choose"),
		"decision event completes its objective"
	)
	check(runtime.complete(), "all required objectives complete without optional objective")
	check(
		store.state.campaign.completed_missions.has("TEST_FRAMEWORK_DEPENDENT"),
		"mission progression recorded for next event"
	)
	check(store.save_game(), "validated versioned snapshot saves")

	var restored = CampaignStateScript.new()
	restored.save_path = store.save_path
	restored.temp_path = store.temp_path
	restored.backup_path = store.backup_path
	root.add_child(restored)
	check(restored.load_game(), "saved campaign reloads in a separate state owner")
	check(
		(
			restored.state.choices.get("TEST_FRAMEWORK_DEPENDENT:approach", {}).get("option_id", "")
			== "option_a"
		),
		"choice consequence survives reload"
	)
	check(restored.knows_fact("recipient_01", "fact_01"), "evidence knowledge survives reload")
	check(not (restored.load_snapshot_text('{"version":999}')), "unsupported schema is rejected")
	check(
		restored.state.version == CampaignStateScript.SAVE_VERSION,
		"unsupported snapshot leaves current valid state intact"
	)
	var unsupported = CampaignStateScript.new()
	unsupported.save_path = "user://unsupported_smoke_%s.json" % suffix
	unsupported.temp_path = unsupported.save_path + ".tmp"
	unsupported.backup_path = unsupported.save_path + ".bak"
	var unsupported_file := FileAccess.open(unsupported.save_path, FileAccess.WRITE)
	unsupported_file.store_string(JSON.stringify({"version": 999}))
	unsupported_file.close()
	root.add_child(unsupported)
	check(
		(
			unsupported.state.version == CampaignStateScript.SAVE_VERSION
			and unsupported.state.missions.is_empty()
		),
		"unsupported on-disk version starts clean instead of importing unknown fields"
	)

	var backup_path := "user://backup_smoke_%s.json" % suffix
	var backup_temp_path := backup_path + ".tmp"
	var backup_backup_path := backup_path + ".bak"
	var valid_backup = FileAccess.open(backup_backup_path, FileAccess.WRITE)
	valid_backup.store_string(JSON.stringify(restored.state))
	valid_backup.close()
	var corrupt_primary = FileAccess.open(backup_path, FileAccess.WRITE)
	corrupt_primary.store_string("{not-json")
	corrupt_primary.close()
	var backup_recovery = CampaignStateScript.new()
	backup_recovery.save_path = backup_path
	backup_recovery.temp_path = backup_temp_path
	backup_recovery.backup_path = backup_backup_path
	root.add_child(backup_recovery)
	check(
		backup_recovery.state.choices.get("TEST_FRAMEWORK_DEPENDENT:approach", {}).get("option_id", "")
		== "option_a",
		"corrupt primary save recovers the last valid backup"
	)

	var unsupported_primary_path := "user://version_backup_smoke_%s.json" % suffix
	var unsupported_backup = FileAccess.open(unsupported_primary_path + ".bak", FileAccess.WRITE)
	unsupported_backup.store_string(JSON.stringify(restored.state))
	unsupported_backup.close()
	var unsupported_primary_file := FileAccess.open(unsupported_primary_path, FileAccess.WRITE)
	unsupported_primary_file.store_string(JSON.stringify({"version": 999}))
	unsupported_primary_file.close()
	var version_recovery = CampaignStateScript.new()
	version_recovery.save_path = unsupported_primary_path
	version_recovery.temp_path = unsupported_primary_path + ".tmp"
	version_recovery.backup_path = unsupported_primary_path + ".bak"
	root.add_child(version_recovery)
	check(
		version_recovery.state.choices.get("TEST_FRAMEWORK_DEPENDENT:approach", {}).get("option_id", "")
		== "option_a",
		"unsupported primary schema falls back to a valid backup"
	)

	var invalid_backup_path := "user://invalid_backup_smoke_%s.json" % suffix
	var invalid_primary = FileAccess.open(invalid_backup_path, FileAccess.WRITE)
	invalid_primary.store_string("invalid-json")
	invalid_primary.close()
	var invalid_backup = FileAccess.open(invalid_backup_path + ".bak", FileAccess.WRITE)
	invalid_backup.store_string(JSON.stringify({"version": CampaignStateScript.SAVE_VERSION}))
	invalid_backup.close()
	var invalid_recovery = CampaignStateScript.new()
	invalid_recovery.save_path = invalid_backup_path
	invalid_recovery.temp_path = invalid_backup_path + ".tmp"
	invalid_recovery.backup_path = invalid_backup_path + ".bak"
	root.add_child(invalid_recovery)
	check(
		invalid_recovery.state.version == CampaignStateScript.SAVE_VERSION
		and invalid_recovery.state.missions.is_empty()
		and invalid_recovery.state.campaign.active_mission == "",
		"invalid primary and backup safely fall back to a fresh campaign"
	)

	for node in [
		invalid_recovery,
		version_recovery,
		backup_recovery,
		unsupported,
		restored,
		checkpoint_copy,
		competing_runtime,
		runtime,
		store,
	]:
		if is_instance_valid(node):
			node.free()
	interaction_target.free()
	await process_frame
	print("CAMPAIGN_RUNTIME RESULT failures=%d" % failures)
	quit(1 if failures else 0)
