extends SceneTree
## M01 acceptance suite: drives the mission the way a PLAYER does and asserts the outcomes.
##
## Written after finding that every existing suite passed while M01 was impossible to finish: NPC results
## were discarded, so talking to Mags never advanced anything. These checks go through the same route the
## HUD uses (`interact()` then route `key` to the mission controller) rather than calling mission functions,
## so the wiring itself is under test.
##
## State hygiene: the mission controller resumes from `user://m01_checkpoint.json`. Earlier ad-hoc runs left
## a COMPLETED checkpoint behind, which made a later run start at objective 4 and "pass" without doing
## anything. Every scenario here deletes that file first, and asserts the boot state is the authored start.
##
## Run: godot --headless --rendering-driver vulkan --path game --script tests/m01_playthrough_check.gd

const SCENE := "res://scenes/ashfield.tscn"
var CKPT := "user://m01_checkpoint.json"

var _fails := 0
var _checks := 0


func _check(cond: bool, what: String, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("M01 PASS %s" % what)
	else:
		_fails += 1
		print("M01 FAIL %s %s" % [what, detail])


func _initialize() -> void:
	_run()


func _clear_state() -> void:
	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))


func _spawn() -> Node:
	var ps: PackedScene = load(SCENE)
	var inst: Node = ps.instantiate()
	inst.get_node("Mission").checkpoint_path = CKPT
	root.add_child(inst)
	for c in inst.get_children():
		if c is CanvasLayer:
			c.visible = false
	return inst


## The exact player path: interact with the object, then route the mission key. Mirrors hud.gd._on_press.
func _press(inst: Node, node_name: String, player: Node3D) -> Dictionary:
	var n := inst.get_node_or_null(node_name) as Node3D
	if n == null:
		_check(false, "interactable %s exists" % node_name)
		return {}
	var res: Dictionary = n.interact(player)
	var key := String(res.get("key", ""))
	if not key.is_empty():
		for c in get_nodes_in_group("mission_controller"):
			if c.has_method("on_world_event"):
				c.on_world_event(key, res)
	return res


func _run() -> void:
	CKPT = "user://m01_playthrough_%s.json" % str(Time.get_ticks_usec())
	# Keep this acceptance suite away from a developer's normal campaign save.
	var campaign_store = root.get_node_or_null("CampaignState")
	if campaign_store:
		var suffix := str(Time.get_ticks_usec())
		campaign_store.save_path = "user://m01_acceptance_%s.json" % suffix
		campaign_store.temp_path = campaign_store.save_path + ".tmp"
		campaign_store.backup_path = campaign_store.save_path + ".bak"
		campaign_store.reset_fresh()
		campaign_store.save_game()
	# ---------------------------------------------------------------- scenario 1: full player path
	_clear_state()
	var inst := _spawn()
	for i in 40:
		await process_frame
	var mc := inst.get_node("Mission")
	var rt := inst.get_node("MissionRuntime")
	var player := inst.get_node("Player") as Node3D

	_check(int(mc.current_objective) == 0 and String(mc.phase) == "search_home",
		"fresh boot starts at objective 0 / search_home",
		"got objective=%d phase=%s" % [int(mc.current_objective), String(mc.phase)])
	_check(int(mc.state["footprints_total"]) == 3, "world reports 3 footprint traces",
		"got %d" % int(mc.state["footprints_total"]))

	# Objective 0: four search finds.
	for nm in ["Interact_Latch", "Interact_Drawers", "Interact_Phone", "Interact_Receipt"]:
		_press(inst, nm, player)
	_check(int(mc.current_objective) == 1, "searching four items completes objective 0",
		"objective=%d" % int(mc.current_objective))
	var again := _press(inst, "Interact_Latch", player)
	_check(again.get("ok", true) == false, "a used object cannot be farmed", str(again))

	# Objective 1: three DISTINCT prints, one pressed repeatedly.
	var p0 := _press(inst, "Trace_Print_0", player)
	_press(inst, "Trace_Print_0", player)
	_press(inst, "Trace_Print_0", player)
	_check(int(mc.state["footprints_traced"]) == 1,
		"pressing one print three times counts once",
		"traced=%d" % int(mc.state["footprints_traced"]))
	_check(int(mc.current_objective) == 1, "objective 1 not satisfied by one print")
	_press(inst, "Trace_Print_1", player)
	_press(inst, "Trace_Print_2", player)
	_check(int(mc.current_objective) == 2, "three distinct prints complete objective 1",
		"objective=%d" % int(mc.current_objective))

	# Objective 2: talking to Mags must open the decision (this is the defect this suite exists for).
	_press(inst, "NPC_Mags", player)
	_check(String(mc.phase) == "decision_mags", "talking to Mags reaches the decision",
		"phase=%s" % String(mc.phase))
	mc.choose_protect_mags()
	_check(String(rt.decisions.get(1, "")) == "protect_mags", "decision recorded",
		str(rt.decisions))
	_check(bool(mc.state["mags_protected"]), "protecting Mags sets its consequence")
	_check(int(mc.current_objective) == 3, "decision completes objective 2",
		"objective=%d" % int(mc.current_objective))
	_press(inst, "NPC_Calloway", player)

	# Objective 3: the flat.
	_press(inst, "FlatDoor", player)
	var obj: Array = rt.objectives.get(1, [])
	var all_done := obj.size() == 4
	for b in obj:
		all_done = all_done and bool(b)
	_check(all_done, "all four objectives complete", str(obj))
	_check(bool(rt.completed.get(1, false)), "mission recorded complete", str(rt.completed))
	_check(int(rt.tokens) >= 1, "first debt token awarded", "tokens=%d" % int(rt.tokens))
	if campaign_store:
		var campaign_mission: Dictionary = campaign_store.state.missions.get("M01_THE_EMPTY_ROOM", {})
		_check(campaign_mission.get("status", "") == "complete", "M01 is complete in the durable campaign state")
		_check(
			campaign_store.state.choices.get("M01_THE_EMPTY_ROOM:mags", {}).get("option_id", "")
			== "protect_mags",
			"Mags choice is carried into persistent campaign history"
		)
		_check(
			campaign_store.state.evidence.has("m01_latch")
			and campaign_store.state.evidence.has("m01_receipt"),
			"search interactions persist distinct evidence records"
		)
		_check(
			bool(campaign_store.state.world_flags.get("knows_collection_network", false)),

			"M01 consequence is carried into persistent campaign flags"
		)

	inst.queue_free()
	await process_frame
	await process_frame

	# ---------------------------------------------------------------- scenario 2: mid-mission checkpoint
	_clear_state()
	var inst2 := _spawn()
	for i in 40:
		await process_frame
	var mc2 := inst2.get_node("Mission")
	var rt2 := inst2.get_node("MissionRuntime")
	for k in ["found_latch", "found_drawers", "found_phone", "found_receipt"]:
		mc2.on_world_event(k)
	mc2.on_world_event("footprint", {"source_id": 11})
	mc2.on_world_event("footprint", {"source_id": 12})
	mc2.on_world_event("footprint", {"source_id": 13})
	_check(int(mc2.current_objective) == 2, "advanced to objective 2 before saving",
		"objective=%d" % int(mc2.current_objective))
	mc2.save_checkpoint()
	_check(FileAccess.file_exists(CKPT), "checkpoint file written")
	var want_obj := int(mc2.current_objective)
	var want_phase := String(mc2.phase)
	inst2.queue_free()
	await process_frame
	await process_frame
	var inst3 := _spawn()
	for i in 45:
		await process_frame
	var mc3 := inst3.get_node("Mission")
	var rt3 := inst3.get_node("MissionRuntime")
	_check(int(mc3.current_objective) == want_obj, "resumed at the saved objective",
		"got %d want %d" % [int(mc3.current_objective), want_obj])
	_check(String(mc3.phase) == want_phase, "resumed in the saved phase",
		"got %s want %s" % [String(mc3.phase), want_phase])
	_check(str(rt3.objectives.get(1, [])) == "[true, true, false, false]", "objective flags restored",
		str(rt3.objectives.get(1, [])))

	# Leave no completed checkpoint behind for the next run; the unique test path is
	# isolated from the player's persistent M01 checkpoint.
	_clear_state()
	inst3.queue_free()
	await process_frame
	print("M01 RESULT %s checks=%d failures=%d" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)
