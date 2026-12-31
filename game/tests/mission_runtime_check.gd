extends SceneTree

var SavePaths: Node
## Proves the mission runtime against the data actually parsed from V10.
##
## This is a behavioural test, not a data-shape test: it walks a full campaign through the real state
## machine and asserts that decisions are required, boss consequences persist, the hidden ending outranks
## the public ones, and a save round-trips. A runtime that only returned the right field names would pass
## a weaker test and fail this one.

const MissionRuntime = preload("res://scripts/mission_runtime.gd")

var _fails := 0


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		print("MRT PASS %s" % name)
	else:
		_fails += 1
		print("MRT FAIL %s %s" % [name, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var rt = MissionRuntime.new()
	root.add_child(rt)
	rt.ensure_loaded()
	_check(rt.missions.size() == 48, "loads_48_missions", str(rt.missions.size()))

	# --- objectives derive from the authored sequence and are non-trivial -------------------------
	var total := rt.total_objectives()
	_check(total >= 48 * 2, "every_mission_has_objectives", "total=%d" % total)
	var multi := 0
	for i in range(1, 49):
		if rt.objectives_for(i).size() >= 3:
			multi += 1
	_check(multi >= 40, "most_missions_have_three_plus_objectives", "count=%d" % multi)

	# --- a mission cannot complete without completing its objectives ------------------------------
	rt.begin(1)
	rt.record_decision(1, "protect_mags")
	_check(not rt.record_decision(1, "expose_mags")
		and String(rt.decisions.get(1, "")) == "protect_mags",
		"first_recorded_decision_cannot_be_overwritten", str(rt.decisions))
	var r0: Dictionary = rt.finish(1)
	_check(not bool(r0.get("ok", false)) and String(r0.get("why", "")) == "objectives_incomplete",
		"blocks_incomplete_objectives", str(r0))

	# --- nor without a recorded decision ---------------------------------------------------------
	var rt2 = MissionRuntime.new()
	root.add_child(rt2)
	rt2.begin(2)
	for idx in rt2.objectives_for(2).size():
		rt2.complete_objective(2, idx)
	var r1: Dictionary = rt2.finish(2)
	_check(not bool(r1.get("ok", false)) and String(r1.get("why", "")) == "decision_not_recorded",
		"requires_recorded_decision", str(r1))
	rt2.record_decision(2, "quiet_seizure")
	var r2: Dictionary = rt2.finish(2)
	_check(bool(r2.get("ok", false)), "completes_once_decision_recorded", str(r2))

	# --- boss victories write irreversible consequences -----------------------------------------
	var rt3 = MissionRuntime.new()
	root.add_child(rt3)
	for b in [8, 16, 24, 32, 40]:
		rt3.begin(b)
		for idx in rt3.objectives_for(b).size():
			rt3.complete_objective(b, idx)
		rt3.record_decision(b, "take_the_district")
		var rb: Dictionary = rt3.finish(b)
		_check(bool(rb.get("ok", false)) and bool(rb.get("boss", false)),
			"boss_%02d_writes_consequence" % b, str(rb))
		_check(bool(rt3.flags.get("boss_%02d" % b, false)), "boss_%02d_flag_persists" % b)

	# --- a non-boss mission must NOT write a boss consequence -----------------------------------
	var rt4 = MissionRuntime.new()
	root.add_child(rt4)
	rt4.begin(7)
	for idx in rt4.objectives_for(7).size():
		rt4.complete_objective(7, idx)
	rt4.record_decision(7, "x")
	var r7: Dictionary = rt4.finish(7)
	_check(bool(r7.get("ok", false)) and not bool(r7.get("boss", false)),
		"non_boss_has_no_boss_consequence", str(r7))

	# --- no ending before the campaign is finished ----------------------------------------------
	var rt5 = MissionRuntime.new()
	root.add_child(rt5)
	_check(rt5.evaluate_ending() == "", "no_ending_before_campaign_end")

	# --- the hidden ending outranks the public ones ---------------------------------------------
	var rt6 = _play_full_campaign(true)
	var e6: String = rt6.evaluate_ending()
	_check(e6 == "Debt Paid \u00b7 Hidden", "hidden_ending_when_all_interludes_and_flags", e6)

	# --- iron hand wins over clean hands when chosen --------------------------------------------
	var rt7 = _play_full_campaign(false)
	rt7.flags["iron_hand_chosen"] = true
	var e7: String = rt7.evaluate_ending()
	_check(e7 == "Iron Hand", "iron_hand_ending", e7)

	# --- default finish is Clean Hands -----------------------------------------------------------
	var rt8 = _play_full_campaign(false)
	_check(rt8.evaluate_ending() == "Clean Hands", "clean_hands_default", rt8.evaluate_ending())

	# --- save round-trips exactly ---------------------------------------------------------------
	var path: String = SavePaths.path("mrt_roundtrip.json")
	_check(rt6.save_to(path), "save_writes")
	var rt9 = MissionRuntime.new()
	root.add_child(rt9)
	_check(rt9.load_from(path), "save_reads")
	_check(rt9.completed.size() == rt6.completed.size(), "save_preserves_completed")
	_check(rt9.flags.size() == rt6.flags.size(), "save_preserves_flags")
	_check(rt9.decisions.size() == rt6.decisions.size(), "save_preserves_decisions")
	_check(rt9.evaluate_ending() == rt6.evaluate_ending(), "save_preserves_ending")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# --- a corrupt or wrong-version save is refused, not misread --------------------------------
	var bad := "user://mrt_bad.json"
	var f := FileAccess.open(bad, FileAccess.WRITE)
	f.store_string("{\"version\":999}")
	f = null
	var rt10 = MissionRuntime.new()
	root.add_child(rt10)
	_check(not rt10.load_from(bad), "refuses_future_save_version")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(bad))

	print("MRT RESULT " + ("PASS" if _fails == 0 else "FAIL") + " fails=%d" % _fails)
	quit(0 if _fails == 0 else 1)


func _play_full_campaign(hidden: bool):
	var rt = MissionRuntime.new()
	root.add_child(rt)
	rt.ensure_loaded()
	for i in range(1, 49):
		rt.begin(i)
		for idx in rt.objectives_for(i).size():
			rt.complete_objective(i, idx)
		rt.record_decision(i, "canon_choice")
		rt.finish(i)
	for id in ["I1", "I2", "I3", "I4", "I5", "I6"]:
		rt.complete_interlude(id)
	if hidden:
		rt.flags["envelope_kept"] = true
		rt.flags["route_map_kept"] = true
		rt.flags["message_preserved"] = true
	return rt
