extends SceneTree

var SavePaths: Node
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
## Run through: python3 tools/testing/run_isolated_godot_test.py --godot <Godot> --project game --script res://tests/m01_playthrough_check.gd

const SCENE := "res://scenes/ashfield.tscn"
var CKPT := ""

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
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("M01 BLOCKED: isolated test root missing")
		quit(86)
		return
	CKPT=SavePaths.path("m01_checkpoint.json")
	_run()


func _clear_state() -> void:
	if SavePaths != null:
		SavePaths.delete_file(CKPT)


func _send_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _advance_dialogue(inst: Node) -> void:
	var dialogue: Node = inst.get_node("Dialogue")
	for _step in 24:
		if not dialogue.is_active() or dialogue.has_choices():
			return
		_send_key(KEY_E, true)
		await process_frame
		_send_key(KEY_E, false)
		await process_frame


func _spawn() -> Node:
	var ps: PackedScene = load(SCENE)
	var inst: Node = ps.instantiate()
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

	# Objective 0: warehouse findings; inspecting Theo's phone plays the unknown call.
	for nm in ["Interact_Latch", "Interact_Drawers", "Interact_Phone", "Interact_Receipt", "Interact_Clothing"]:
		_press(inst, nm, player)
	_check(bool(mc.state["unknown_call_heard"]), "finding the phone plays the unknown call and confirms Theo is alive")
	mc.on_dialogue_choice("phone_ask_route")
	_check(bool(mc.state["phone_followup_answered"]), "phone follow-up is answered before the warehouse search can close")
	_press(inst, "Interact_YardGate", player)
	_check(bool(mc.state["found_yard_gate"]), "searching the yard includes examining the chained gate")
	_check(int(mc.current_objective) == 1, "five warehouse finds plus yard gate complete objective 0",
		"objective=%d" % int(mc.current_objective))
	var again := _press(inst, "Interact_Latch", player)
	_check(again.get("ok", true) == false, "a used object cannot be farmed", str(again))

	# Objective 1: three DISTINCT prints, followed by a physical route deduction.
	_press(inst, "Trace_Print_0", player)
	_press(inst, "Trace_Print_0", player)
	_press(inst, "Trace_Print_0", player)
	_check(int(mc.state["footprints_traced"]) == 1,
		"pressing one print three times counts once",
		"traced=%d" % int(mc.state["footprints_traced"]))
	_check(int(mc.current_objective) == 1, "objective 1 not satisfied by one print")
	_press(inst, "Trace_Print_1", player)
	_press(inst, "Trace_Print_2", player)
	_check(int(mc.current_objective) == 1, "three distinct prints alone do not complete objective 1")
	_check(bool(mc.state["found_yard_gate"]), "yard gate evidence is retained through route reconstruction")
	_check(mc.can_interact_world_event("reconstruct_route", 1, "Route_Reconstruction"),
		"all physical route evidence unlocks reconstruction")
	var route := _press(inst, "Route_Reconstruction", player)
	_check(route.get("ok", false), "prints and gate-chain evidence unlock route reconstruction")
	mc.on_dialogue_choice("route_origin_window")
	mc.on_dialogue_choice("route_exit_gate")
	_check(int(mc.current_objective) == 2, "correct physical route reconstruction completes objective 1",
		"objective=%d" % int(mc.current_objective))

	# Objective 2: talking to Mags must open the decision (this is the defect this suite exists for).
	_press(inst, "NPC_Mags", player)
	_check(String(mc.phase) == "decision_mags", "talking to Mags reaches the decision",
		"phase=%s" % String(mc.phase))
	mc.choose_protect_mags()
	_check(String(rt.decisions.get(1, "")) == "protect_mags", "decision recorded",
		str(rt.decisions))
	_check(bool(mc.state["mags_protected"]), "protecting Mags sets its consequence")
	_check(int(mc.current_objective) == 2, "Mags decision alone does not complete the two-witness objective",
		"objective=%d" % int(mc.current_objective))
	_press(inst, "NPC_Calloway", player)
	mc.on_dialogue_choice("calloway_ask_route")
	mc.on_dialogue_choice("calloway_ask_address")
	mc.on_dialogue_choice("calloway_ask_ledger")
	_check(int(mc.current_objective) == 3 and bool(mc.state["calloway_witness"]),
		"questioning Calloway completes objective 2 in order",
		"objective=%d witness=%s" % [int(mc.current_objective), str(mc.state["calloway_witness"])])

	# Objective 3: reach the address, inspect distinct paper and entry clues, deduce the access route,
	# then recover the carbon copy that connects Theo to the collection network.
	_press(inst, "FlatDoor", player)
	for node_name in ["FlatNotice", "FlatLetterbox", "FlatServiceMarks"]:
		_press(inst, "District/" + node_name, player)
	_check(not bool(mc.state["flat_entry_reconstructed"]), "flat clues alone do not bypass the entry deduction")
	_press(inst, "District/FlatEntryDeduction", player)
	mc.on_dialogue_choice("flat_use_service_stair")
	_check(bool(mc.state["flat_entry_reconstructed"]), "correct service-stair deduction recorded")
	_press(inst, "District/FlatCarbonSlip", player)
	var obj: Array = rt.objectives.get(1, [])
	var all_done := obj.size() == 4
	for b in obj:
		all_done = all_done and bool(b)
	_check(all_done, "all four objectives complete", str(obj))
	_check(bool(rt.completed.get(1, false)), "mission recorded complete", str(rt.completed))
	_check(int(rt.tokens) >= 1, "first debt token awarded", "tokens=%d" % int(rt.tokens))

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
	for k in ["found_latch", "found_drawers", "found_phone", "found_receipt", "found_clothing"]:
		mc2.on_world_event(k)
	mc2.on_dialogue_choice("phone_ask_route")
	mc2.on_world_event("inspect_gate_chain")
	mc2.on_world_event("footprint", {"source_id": 11})
	mc2.on_world_event("footprint", {"source_id": 12})
	mc2.on_world_event("footprint", {"source_id": 13})
	mc2.on_dialogue_choice("route_origin_window")
	mc2.on_dialogue_choice("route_exit_gate")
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

	# Leave no completed checkpoint behind for the next run.
	_clear_state()
	print("M01 RESULT %s checks=%d failures=%d" % ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	quit(1 if _fails > 0 else 0)
