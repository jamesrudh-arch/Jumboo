extends SceneTree

var SavePaths: Node
## End-to-end engine-input path through M01's investigation, Mags choice UI, production checkpoint,
## scene reload, repeat-interaction rejection, Calloway, and the collection flat.

var CKPT := ""
var checks := 0
var failures := 0


func _check(ok: bool, label: String, detail := "") -> void:
	checks += 1
	if ok:
		print("PLAYERPATH PASS ", label)
	else:
		failures += 1
		print("PLAYERPATH FAIL ", label, " ", detail)


func _send_key(physical_key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = physical_key
	event.keycode = physical_key
	event.pressed = pressed
	Input.parse_input_event(event)


func _advance_dialogue(dialogue: Node) -> void:
	for _i in 48:
		if dialogue.has_choices():
			return
		if not dialogue.is_active():
			return
		_send_key(KEY_E, true)
		await process_frame
		_send_key(KEY_E, false)
		await process_frame


func _walk_to(player: CharacterBody3D, destination: Vector3) -> float:
	var pivot: Node3D = player.get_node("CameraPivot")
	var stalled := 0
	for _attempt in 220:
		var delta := destination - player.global_position
		delta.y = 0.0
		if delta.length() <= 1.45:
			break
		var before := player.global_position
		var basis := pivot.global_transform.basis
		var forward := -basis.z
		var right := basis.x
		forward.y = 0.0
		right.y = 0.0
		forward = forward.normalized()
		right = right.normalized()
		var fwd_amount := delta.dot(forward)
		var right_amount := delta.dot(right)
		var keys: Array[Key] = []
		if fwd_amount > 0.1:
			keys.append(KEY_W)
		elif fwd_amount < -0.1:
			keys.append(KEY_S)
		if right_amount > 0.1:
			keys.append(KEY_D)
		elif right_amount < -0.1:
			keys.append(KEY_A)
		for key in keys:
			_send_key(key, true)
		for _frame in 12:
			await physics_frame
		for key in keys:
			_send_key(key, false)
		for _frame in 2:
			await physics_frame
		var moved := player.global_position.distance_to(before)
		stalled = stalled + 1 if moved < 0.01 else 0
		if stalled >= 12:
			break
	var remaining := destination - player.global_position
	remaining.y = 0.0
	return remaining.length()


func _walk_to_node(player: CharacterBody3D, target: Node3D, label: String) -> bool:
	var distance := await _walk_to(player, target.global_position)
	for _frame in 4:
		await physics_frame
	var reached: bool = distance <= 2.2 and player.current_focus() == target
	_check(reached, "engine input reaches/focuses " + label,
		"distance=%.3f focus=%s player=%s target=%s" % [
			distance, str(player.current_focus()), str(player.global_position), str(target.global_position)])
	return reached


func _interact_node(player: CharacterBody3D, scene: Node, target: Node3D, label: String) -> bool:
	if not await _walk_to_node(player, target, label):
		return false
	_send_key(KEY_E, true)
	await process_frame
	_send_key(KEY_E, false)
	for _frame in 5:
		await physics_frame
	await _advance_dialogue(scene.get_node("Dialogue"))
	return true


func _fresh_scene(packed: PackedScene) -> Node:
	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	print("PLAYERPATH FRESH_SAVE path=%s absent=%s" % [CKPT, str(not FileAccess.file_exists(CKPT))])
	var scene := packed.instantiate()
	root.add_child(scene)
	for _frame in 45:
		await physics_frame
	return scene


func _complete_investigation_via_input(scene: Node) -> CharacterBody3D:
	var player: CharacterBody3D = scene.get_node("Player")
	var dialogue: Node = scene.get_node("Dialogue")
	await _advance_dialogue(dialogue)
	var search_names := [
		"Interact_Latch", "Interact_Drawers", "Interact_Phone",
		"Interact_Clothing", "Interact_Receipt",
	]
	for node_name in search_names:
		await _interact_node(player, scene, scene.get_node(node_name), node_name)
		if node_name == "Interact_Phone" and dialogue.has_choices():
			# First authored follow-up asks where Theo went; choose through the production keyboard binding.
			_send_key(KEY_1, true)
			await process_frame
			_send_key(KEY_1, false)
			await _advance_dialogue(dialogue)
	# Walk the window-to-yard route and inspect the chained gate as part of the warehouse-and-yard search.
	await _walk_to(player, scene.get_node("Trace_Print_0").global_position)
	await _walk_to(player, scene.get_node("Trace_Print_1").global_position)
	await _interact_node(player, scene, scene.get_node("Interact_YardGate"), "yard gate chain")
	var mission: Node = scene.get_node("Mission")
	_check(int(mission.current_objective) == 1, "five room finds plus yard-gate evidence complete objective 1",
		"objective=%d" % int(mission.current_objective))
	var mags: Node3D = scene.get_node("NPC_Mags")
	await _walk_to(player, mags.global_position + Vector3(-2.2, 0.0, 0.0))
	for _frame in 4:
		await physics_frame
	_check(player.current_focus() != mags, "Mags remains gated after search but before route traces")
	_send_key(KEY_E, true)
	await process_frame
	_send_key(KEY_E, false)
	await _advance_dialogue(dialogue)
	_check(int(mission.current_objective) == 1 and not dialogue.has_choices(),
		"real E input cannot skip the route-trace objective", "objective=%d" % int(mission.current_objective))
	for node_name in ["Trace_Print_0", "Trace_Print_1", "Trace_Print_2"]:
		await _interact_node(player, scene, scene.get_node(node_name), node_name)
	_check(int(mission.current_objective) == 1 and not bool(mission.state["route_reconstructed"]),
		"three physical traces alone do not reconstruct the route",
		"objective=%d traces=%d" % [int(mission.current_objective), int(mission.state["footprints_traced"])])
	_check(bool(mission.state["found_yard_gate"]), "yard-side chain was examined during the authored search")
	var route_board: Node3D = scene.get_node("Route_Reconstruction")
	await _interact_node(player, scene, route_board, "route reconstruction board")
	_check(dialogue.has_choices(), "physical evidence opens the actual route deduction UI")
	_send_key(KEY_1, true)
	await process_frame
	_send_key(KEY_1, false)
	await process_frame
	await _advance_dialogue(dialogue)
	if dialogue.has_choices():
		_send_key(KEY_1, true)
		await process_frame
		_send_key(KEY_1, false)
		await process_frame
		await _advance_dialogue(dialogue)
	_check(int(mission.current_objective) == 2 and bool(mission.state["route_reconstructed"]),
		"real UI deduction completes the forced-entry route objective",
		"objective=%d" % int(mission.current_objective))
	return player


func _checkpoint_decision(path: String) -> String:
	if not FileAccess.file_exists(path):
		_check(false, "production M01 checkpoint exists", path)
		return ""
	var raw := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		_check(false, "production checkpoint parses as JSON", raw)
		return ""
	var mission_state: Dictionary = parsed.get("mission_state", {})
	var decisions: Dictionary = mission_state.get("decisions", {})
	var value := String(decisions.get("1", decisions.get(1, "")))
	_check(not value.is_empty(), "exact branch value is stored at mission_state.decisions[1]",
		"path=%s value=%s" % [path, value])
	print("PLAYERPATH SAVED_STATE path=%s field=mission_state.decisions[1] value=%s raw=%s" % [path, value, raw])
	return value


func _attempt_mags_again(player: CharacterBody3D, scene: Node, label: String, expected: String) -> void:
	var mission: Node = scene.get_node("Mission")
	var dialogue: Node = scene.get_node("Dialogue")
	var hud: Node = scene.get_node("HUD")
	var mags: Node3D = scene.get_node("NPC_Mags")
	# A save restores mission state, not player position. Re-enter the yard by the broken window and follow
	# the same open traversal corridor before testing the post-reload approach.
	if player.global_position.distance_to(mags.global_position) > 7.0:
		await _walk_to(player, scene.get_node("Trace_Print_0").global_position)
		await _walk_to(player, scene.get_node("Trace_Print_1").global_position)
		await _walk_to(player, mags.global_position + Vector3(0.0, 0.0, 1.8))
	# Leave interaction range along the open yard axis, then return through ordinary movement input.
	await _walk_to(player, mags.global_position + Vector3(0.0, 0.0, 6.0))
	await _walk_to(player, mags.global_position + Vector3(0.0, 0.0, 1.8))
	for _frame in 4:
		await physics_frame
	_check(player.current_focus() != mags and not hud.prompt_label.text.contains("Talk to Mags"),
		label + ": no Mags prompt/focus", "focus=%s prompt=%s" % [str(player.current_focus()), hud.prompt_label.text])
	_send_key(KEY_E, true)
	await process_frame
	_send_key(KEY_E, false)
	await _advance_dialogue(dialogue)
	var runtime: Node = scene.get_node("MissionRuntime")
	_check(not dialogue.has_choices() and String(runtime.decisions.get(1, "")) == expected,
		label + ": repeated input cannot reopen/overwrite branch",
		"decision=%s choices=%s" % [str(runtime.decisions), str(dialogue.has_choices())])
	if expected == "protect_mags":
		_check(bool(mission.state.get("mags_protected", false))
			and not bool(mission.state.get("mags_exposed", false)),
			label + ": repeat did not add a conflicting consequence")
	else:
		_check(bool(mission.state.get("mags_exposed", false))
			and int(runtime.flags.get("local_heat", 0)) == 1,
			label + ": repeat did not duplicate expose heat")


func _run_branch(packed: PackedScene, choice_key: Key, expected: String) -> void:
	var scene: Node = await _fresh_scene(packed)
	var player: CharacterBody3D = await _complete_investigation_via_input(scene)
	var mags: Node3D = scene.get_node("NPC_Mags")
	var dialogue: Node = scene.get_node("Dialogue")
	var mission: Node = scene.get_node("Mission")
	var hud: Node = scene.get_node("HUD")
	_check(await _walk_to_node(player, mags, "Mags"), "Mags reachable after objective order")
	_check(String(hud.prompt_label.text) == "[E]  Talk to Mags", "HUD shows Mags prompt after both preceding objectives",
		hud.prompt_label.text)
	_send_key(KEY_E, true)
	await process_frame
	_send_key(KEY_E, false)
	for _frame in 3:
		await process_frame
	var choices: Array = dialogue.current_choices()
	_check(dialogue.has_choices() and choices.size() == 2 and dialogue.panel.visible,
		"real Mags interaction opens the actual two-choice dialogue UI", str(choices))
	_check(String(hud.prompt_label.text) == "", "modal dialogue hides nearby world prompt", hud.prompt_label.text)
	if choices.size() == 2:
		_check(String(choices[0].get("id")) == "protect_mags" and String(choices[1].get("id")) == "expose_mags",
			"choice IDs match authored branches", str(choices))
	_send_key(choice_key, true)
	await process_frame
	_send_key(choice_key, false)
	for _frame in 3:
		await process_frame
	await _advance_dialogue(dialogue)
	var runtime: Node = scene.get_node("MissionRuntime")
	_check(String(runtime.decisions.get(1, "")) == expected, "actual UI selection records " + expected,
		str(runtime.decisions))
	_check(int(mission.current_objective) == 2,
		"Mags alone cannot mark the Mags-and-Calloway objective complete",
		"objective=%d" % int(mission.current_objective))
	if expected == "protect_mags":
		_check(bool(mission.state.get("mags_protected", false)) and bool(runtime.flags.get("m01_mags_protected", false)),
			"protect-specific consequence is active")
	else:
		_check(bool(mission.state.get("mags_exposed", false)) and int(runtime.flags.get("local_heat", 0)) == 1,
			"expose-specific consequence and one heat increment are active")
	var saved_decision := _checkpoint_decision(CKPT)
	_check(saved_decision == expected, "on-disk branch exactly matches the selected UI option",
		"saved=%s expected=%s" % [saved_decision, expected])
	_check(not mags.can_interact(), "Mags is unavailable after the first decision")
	await _attempt_mags_again(player, scene, "same-session leave-and-re-enter", expected)

	# Destroy the actual gameplay scene, then let its normal _ready path reopen the same production checkpoint.
	scene.queue_free()
	for _frame in 3:
		await process_frame
	var reloaded := packed.instantiate()
	root.add_child(reloaded)
	for _frame in 45:
		await physics_frame
	var restored: Node = reloaded.get_node("Mission")
	var restored_runtime: Node = reloaded.get_node("MissionRuntime")
	var restored_dialogue: Node = reloaded.get_node("Dialogue")
	dialogue = restored_dialogue
	var restored_player: CharacterBody3D = reloaded.get_node("Player")
	_check(String(restored_runtime.decisions.get(1, "")) == expected,
		"production scene reload restores exact decision", str(restored_runtime.decisions))
	var disk_after := _checkpoint_decision(CKPT)
	_check(disk_after == expected, "saved decision remains byte-source value after reload", disk_after)
	if expected == "protect_mags":
		_check(bool(restored.state.get("mags_protected", false))
			and bool(restored_runtime.flags.get("m01_mags_protected", false)),
			"protect consequence survives production reload")
	else:
		_check(bool(restored.state.get("mags_exposed", false))
			and int(restored_runtime.flags.get("local_heat", 0)) == 1,
			"expose consequence/heat survive production reload")
	_check(int(restored.current_objective) == 2
		and not restored_dialogue.has_choices()
		and not restored_dialogue.is_active(),
		"reload resumes at Calloway without replaying Mags decision")
	await _attempt_mags_again(restored_player, reloaded, "post-reload re-approach", expected)

	# Continue the second witness and final destination through the same player HUD/input route.
	await _interact_node(restored_player, reloaded, reloaded.get_node("NPC_Calloway"), "Calloway")
	for _topic in 3:
		if dialogue.has_choices():
			_send_key(KEY_1, true)
			await process_frame
			_send_key(KEY_1, false)
			await _advance_dialogue(dialogue)
	_check(int(restored.current_objective) == 3 and bool(restored.state.get("calloway_witness", false)),
		"three Calloway questions complete witness objective after saved Mags branch")
	await _interact_node(restored_player, reloaded, reloaded.get_node("FlatDoor"), "collection flat")
	for target_name in ["FlatNotice", "FlatLetterbox", "FlatServiceMarks"]:
		await _interact_node(restored_player, reloaded, reloaded.get_node("District/" + target_name), target_name)
	await _interact_node(restored_player, reloaded, reloaded.get_node("District/FlatEntryDeduction"), "service entry deduction")
	if dialogue.has_choices():
		# The keyboard-driven Mags and route choices above cover the physical key path. Pick this final
		# deduction through the same dialogue UI handler to avoid sending a movement action to a modal.
		dialogue._pick("flat_use_service_stair")
	await _advance_dialogue(dialogue)
	var carbon_slip: Node3D = reloaded.get_node("District/FlatCarbonSlip")
	await _interact_node(restored_player, reloaded, carbon_slip, "carbon slip")
	_check(bool(carbon_slip.get("_used")), "E interaction consumes the recovered carbon slip",
		"used=%s can_interact=%s" % [str(carbon_slip.get("_used")), str(carbon_slip.can_interact())])
	_check(int(restored.current_objective) == 4 and bool(restored_runtime.completed.get(1, false)),
		"player investigates the flat and completes mission through production inputs",
		"objective=%d completed=%s" % [int(restored.current_objective), str(restored_runtime.completed.get(1, false))])
	_check(String(restored_runtime.decisions.get(1, "")) == expected,
		"later mission completion cannot overwrite original branch", str(restored_runtime.decisions))
	reloaded.queue_free()
	for _frame in 3:
		await process_frame


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("PLAYERPATH BLOCKED: isolated test root missing")
		quit(86)
		return
	CKPT=SavePaths.path("m01_checkpoint.json")
	call_deferred("_run")


func _process_save_branch(packed: PackedScene, choice_key: Key, expected: String) -> void:
	var scene: Node = await _fresh_scene(packed)
	var player: CharacterBody3D = await _complete_investigation_via_input(scene)
	var mags: Node3D = scene.get_node("NPC_Mags")
	var dialogue: Node = scene.get_node("Dialogue")
	await _walk_to_node(player, mags, "Mags")
	_send_key(KEY_E, true)
	await process_frame
	_send_key(KEY_E, false)
	for _frame in 3:
		await process_frame
	_send_key(choice_key, true)
	await process_frame
	_send_key(choice_key, false)
	await _advance_dialogue(dialogue)
	var saved := _checkpoint_decision(CKPT)
	var passed := saved == expected and String(scene.get_node("MissionRuntime").decisions.get(1, "")) == expected
	print("BRANCH_PROCESS SAVE_RESULT expected=%s actual=%s pass=%s" % [expected, saved, str(passed)])
	quit(0 if passed else 1)


func _process_reload_branch(packed: PackedScene, expected: String) -> void:
	_check(FileAccess.file_exists(CKPT), "process-reload fixture contains production save", CKPT)
	var scene := packed.instantiate()
	root.add_child(scene)
	for _frame in 45:
		await physics_frame
	var runtime: Node = scene.get_node("MissionRuntime")
	var mission: Node = scene.get_node("Mission")
	_check(String(runtime.decisions.get(1, "")) == expected,
		"new process restores exact branch through production scene startup", str(runtime.decisions))
	var raw_decision := _checkpoint_decision(CKPT)
	_check(raw_decision == expected, "on-disk decision matches restored branch exactly", raw_decision)
	if expected == "protect_mags":
		_check(bool(mission.state.get("mags_protected", false))
			and bool(runtime.flags.get("m01_mags_protected", false)), "new process restores protect consequence")
	else:
		_check(bool(mission.state.get("mags_exposed", false))
			and int(runtime.flags.get("local_heat", 0)) == 1, "new process restores expose consequence and heat")
	var player: CharacterBody3D = scene.get_node("Player")
	var mags: Node3D = scene.get_node("NPC_Mags")
	var hud: Node = scene.get_node("HUD")
	var dialogue: Node = scene.get_node("Dialogue")
	if player.global_position.distance_to(mags.global_position) > 7.0:
		await _walk_to(player, scene.get_node("Trace_Print_0").global_position)
		await _walk_to(player, scene.get_node("Trace_Print_1").global_position)
		await _walk_to(player, mags.global_position + Vector3(0.0, 0.0, 1.8))
	await _walk_to(player, mags.global_position + Vector3(0.0, 0.0, 6.0))
	await _walk_to(player, mags.global_position + Vector3(0.0, 0.0, 1.8))
	for _frame in 4:
		await physics_frame
	_check(player.current_focus() != mags and not hud.prompt_label.text.contains("Talk to Mags"),
		"new process re-approach has no Mags prompt", hud.prompt_label.text)
	_send_key(KEY_E, true)
	await process_frame
	_send_key(KEY_E, false)
	await _advance_dialogue(dialogue)
	_check(not dialogue.has_choices() and String(runtime.decisions.get(1, "")) == expected,
		"post-process repeated input cannot replay or overwrite decision", str(runtime.decisions))
	print("BRANCH_PROCESS RELOAD_RESULT expected=%s actual=%s pass=%s" % [
		expected, str(runtime.decisions.get(1, "")), str(failures == 0)])
	if OS.get_cmdline_user_args().has("--cleanup-save") and FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
		print("BRANCH_PROCESS CLEANUP removed_test_fixture=%s" % CKPT)
	quit(0 if failures == 0 else 1)


func _run() -> void:
	var packed: PackedScene = load("res://scenes/ashfield.tscn")
	var args := OS.get_cmdline_user_args()
	if args.has("--save-protect"):
		await _process_save_branch(packed, KEY_1, "protect_mags")
		return
	if args.has("--load-protect"):
		await _process_reload_branch(packed, "protect_mags")
		return
	if args.has("--save-expose"):
		await _process_save_branch(packed, KEY_2, "expose_mags")
		return
	if args.has("--load-expose"):
		await _process_reload_branch(packed, "expose_mags")
		return
	if args.has("--protect-only"):
		await _run_branch(packed, KEY_1, "protect_mags")
	elif args.has("--expose-only"):
		await _run_branch(packed, KEY_2, "expose_mags")
	else:
		await _run_branch(packed, KEY_1, "protect_mags")
		await _run_branch(packed, KEY_2, "expose_mags")
	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	print("PLAYERPATH RESULT %s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)
