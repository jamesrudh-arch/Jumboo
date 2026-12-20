extends SceneTree
## Completes the actual M01 objects, follows main.gd's persisted M01->M02 transition, then plays M02's
## evidence route, moving-vehicle tail, two stops, ledger choice, and campaign completion.

var failures := 0
var checks := 0
var vehicle_stops: Array[int] = []
const MOVE_ACTIONS := ["move_forward", "move_back", "move_left", "move_right", "run"]


func _initialize() -> void:
	call_deferred("_run")


func _inside(control: Control, size: Vector2i, scale: Vector2) -> bool:
	var logical_rect := control.get_global_rect()
	var rect := Rect2(logical_rect.position * scale, logical_rect.size * scale)
	return (
		rect.position.x >= -1.0
		and rect.position.y >= -1.0
		and rect.end.x <= size.x + 1.0
		and rect.end.y <= size.y + 1.0
	)


func _release_movement() -> void:
	for action in MOVE_ACTIONS:
		Input.action_release(action)


func _steer_toward(player: CharacterBody3D, destination: Vector3, run: bool = true) -> void:
	var direction := destination - player.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.25:
		_release_movement()
		return
	direction = direction.normalized()
	var pivot: Node3D = player.get_node("CameraPivot")
	var right := pivot.global_transform.basis.x
	var forward := -pivot.global_transform.basis.z
	right.y = 0.0
	forward.y = 0.0
	right = right.normalized()
	forward = forward.normalized()
	var horizontal := right.dot(direction)
	var forward_amount := forward.dot(direction)
	Input.action_release("move_forward")
	Input.action_release("move_back")
	Input.action_release("move_left")
	Input.action_release("move_right")
	if forward_amount > 0.15:
		Input.action_press("move_forward")
	elif forward_amount < -0.15:
		Input.action_press("move_back")
	if horizontal > 0.15:
		Input.action_press("move_right")
	elif horizontal < -0.15:
		Input.action_press("move_left")
	if run:
		Input.action_press("run")
	else:
		Input.action_release("run")


func _walk_to_interactable(player: CharacterBody3D, target: Node3D, max_frames: int = 480) -> bool:
	for _i in max_frames:
		var offset := target.global_position - player.global_position
		offset.y = 0.0
		if offset.length() <= 1.3:
			_release_movement()
			await physics_frame
			if player.current_focus() == target:
				return true
		else:
			_steer_toward(player, target.global_position)
			await physics_frame
	_release_movement()
	return false


func _interact_with_focused(
	player: CharacterBody3D, target: Node3D, expected_prompt: String = ""
) -> bool:
	if player.current_focus() != target:
		return false
	if not expected_prompt.is_empty():
		var prompt: Label = player.get_node("../HUD/Root/PromptPanel/Prompt")
		if prompt.text != "[E]  " + expected_prompt:
			return false
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	player.get_viewport().push_input(event)
	await process_frame
	return bool(target.get("_used"))


func _record_vehicle_stop(index: int) -> void:
	vehicle_stops.append(index)


func _check(ok: bool, label: String) -> void:
	checks += 1
	if ok:
		print("M02 TRANSITION PASS %s" % label)
	else:
		failures += 1
		push_error("M02 TRANSITION FAIL %s" % label)


func _run() -> void:
	var suffix := str(Time.get_ticks_usec())
	var campaign = root.get_node("CampaignState")
	campaign.save_path = "user://m02_transition_%s.json" % suffix
	campaign.temp_path = campaign.save_path + ".tmp"
	campaign.backup_path = campaign.save_path + ".bak"
	campaign.reset_fresh()
	campaign.save_game()
	var main = load("res://main.tscn").instantiate()
	main.studio_duration = 0.01
	main.title_duration = 0.01
	main.establishing_duration = 0.0
	main.gameplay_checkpoint_override = "user://m02_transition_m01_%s.json" % suffix
	root.add_child(main)
	var ashfield: Node = null
	for _i in 7200:
		await process_frame
		ashfield = main.get_node_or_null("Ashfield")
		if ashfield:
			break
	_check(ashfield != null, "opening enters actual M01 scene")
	if ashfield == null:
		_finish()
		return
	for _i in 4:
		await process_frame
	var player: CharacterBody3D = ashfield.get_node("Player")
	var hud: Node = ashfield.get_node("HUD")
	var mission: Node = ashfield.get_node("Mission")
	# Use actual scene interactables and their event handlers; no test-only mission/objective substitutes.
	for target in get_nodes_in_group("interactable"):
		if (
			str(target.get("evidence_id"))
			in ["m01_latch", "m01_drawers", "m01_phone", "m01_receipt"]
		):
			target.interact(player)
	for target in get_nodes_in_group("interactable"):
		if str(target.get("world_event")) == "footprint":
			target.interact(player)
	var mags = ashfield.get_node("NPC_Mags")
	hud._route_interaction(mags.interact(player))
	var m01_dialogue_ui: Node = ashfield.get_node_or_null("Dialogue")
	for _i in 180:
		if m01_dialogue_ui == null or m01_dialogue_ui.has_choices():
			break
		if m01_dialogue_ui.is_active():
			var continue_dialogue := InputEventAction.new()
			continue_dialogue.action = "interact"
			continue_dialogue.pressed = true
			m01_dialogue_ui.get_viewport().push_input(continue_dialogue)
		await process_frame
	var expose_choice_ready: bool = m01_dialogue_ui != null and m01_dialogue_ui.has_choices()
	_check(expose_choice_ready, "actual Mags interaction presents the authored decision UI")
	if expose_choice_ready:
		var mags_options: Array = m01_dialogue_ui.current_choices()
		_check(
			mags_options.size() == 2 and mags_options[1].get("id", "") == "expose_mags",
			"the expose-Mags branch is selected from its actual dialogue option"
		)
		if mags_options.size() == 2 and mags_options[1].get("id", "") == "expose_mags":
			var expose_button: Button = m01_dialogue_ui.choice_box.get_child(1)
			expose_button.pressed.emit()
			await process_frame
	else:
		_check(false, "expose-Mags choice cannot be selected without its gameplay UI")
	var calloway = ashfield.get_node("NPC_Calloway")
	hud._route_interaction(calloway.interact(player))
	var flat = ashfield.get_node("FlatDoor")
	flat.interact(player)
	_check(
		campaign.state.campaign.completed_missions.has("M01_THE_EMPTY_ROOM"),
		"M01 completion persists before transition"
	)
	var mags_choice: Dictionary = campaign.state.choices.get("M01_THE_EMPTY_ROOM:mags", {})
	_check(
		mags_choice.get("option_id", "") == "expose_mags",
		"M01 expose-Mags decision persists into the M02 transition"
	)
	var m01_runtime: Node = ashfield.get_node("MissionRuntime")
	_check(
		(
			int(m01_runtime.flags.get("local_heat", 0)) == 1
			and int(campaign.state.world_flags.get("local_heat", 0)) == 1
		),
		"the selected expose branch raises and persists its actual M01 heat consequence"
	)
	_check(campaign.state.evidence.has("m01_receipt"), "M01 delivery evidence remains available")

	var m02_root: Node = null
	for _i in 300:
		await process_frame
		m02_root = main.get_node_or_null("AshfieldM02")
		if m02_root:
			break
	_check(m02_root != null, "M01 completion transitions to playable M02")
	if m02_root == null:
		_finish()
		return
	for _i in 6:
		await process_frame
	var world: Node = m02_root.get_node("World")
	var m02: Node = world.get_node("Mission")
	var van: Node3D = world.get_node("Courier")
	player = world.get_node("Player")
	hud = world.get_node("HUD")
	var active_missions := get_nodes_in_group("mission_controller")
	_check(
		active_missions.size() == 1 and active_missions[0] == m02,
		"M01 mission controller is removed before M02 scene groups activate"
	)
	_check(hud.player == player, "M02 HUD binds to the active M02 player, not a freed M01 player")
	_check(m02.phase == "photograph_route", "M02 opens on its route-photography objective")
	_check(
		int(campaign.state.world_flags.get("local_heat", 0)) > 0,
		"the exposed-Mags campaign consequence remains active on entry to M02"
	)
	_check(
		(
			is_equal_approx(float(m02.get("_tail_seconds_required")), 10.0)
			and is_equal_approx(float(m02.get("_tail_distance_min")), 6.0)
			and is_equal_approx(float(m02.get("_tail_distance_max")), 17.0)
		),
		"M01 exposure makes M02 tailing harder through the persistent heat consequence"
	)
	_check(
		campaign.state.missions.get("M02_THE_COLLECTION_ROUTE", {}).get("status", "") == "active",
		"shared campaign persistence starts M02 after M01"
	)
	_check(
		campaign.state.evidence.has("m01_receipt"),
		"M02 retains M01 evidence in shared campaign state"
	)
	var calloway_m02 = world.get_node("NPC_Calloway")
	hud._route_interaction(calloway_m02.interact(player))
	_check(
		campaign.state.world_flags.get("m02_calloway_briefing_seen", false),
		"Calloway's existing M01 clue is surfaced as an M02 continuity interaction"
	)
	var dialogue_ui: Node = world.get_node_or_null("Dialogue")
	if dialogue_ui and dialogue_ui.is_active() and not dialogue_ui.has_choices():
		var continue_event := InputEventAction.new()
		continue_event.action = "interact"
		continue_event.pressed = true
		dialogue_ui._unhandled_input(continue_event)
	var touch: CanvasLayer = world.get_node("Touch")
	touch.set_enabled(true)
	var joystick: Control = touch.get_node("TouchRoot/StickBase")
	var touch_interact: Control = touch.get_node("TouchRoot/Btn_interact")
	var touch_attack: Control = touch.get_node("TouchRoot/Btn_attack")
	var objective_panel: Control = hud.get_node("Root/ObjectivePanel")
	var evidence_panel: Control = hud.get_node("Root/EvidencePanel")
	for size in [Vector2i(852, 393), Vector2i(812, 375)]:
		root.size = size
		await process_frame
		await process_frame
		var visible_size: Vector2 = root.get_viewport().get_visible_rect().size
		var render_scale := Vector2(float(size.x) / visible_size.x, float(size.y) / visible_size.y)
		var prefix := "M02 %dx%d" % [size.x, size.y]
		_check(_inside(joystick, size, render_scale), prefix + " joystick stays inside viewport")
		_check(
			_inside(touch_interact, size, render_scale),
			prefix + " interaction button stays inside viewport"
		)
		_check(
			_inside(touch_attack, size, render_scale),
			prefix + " attack button stays inside viewport"
		)
		_check(
			not objective_panel.get_global_rect().intersects(evidence_panel.get_global_rect()),
			prefix + " HUD panels do not overlap"
		)
	var route_prompt: Node3D = world.get_node("RoutePhoto_A/Interaction")
	var reached_route_prompt := await _walk_to_interactable(player, route_prompt)
	_check(reached_route_prompt, "player reaches the first M02 route observation through movement")
	_check(
		(
			str(hud.get_node("Root/PromptPanel/Prompt").text)
			== "[E]  Photograph the marked collection route"
		),
		"nearby M02 objective displays its correct interaction prompt"
	)
	_check(
		await _interact_with_focused(
			player, route_prompt, "Photograph the marked collection route"
		),
		"keyboard interaction records the first route observation"
	)
	for target_name in ["RoutePhoto_B", "RoutePhoto_C"]:
		var target: Node3D = world.get_node(target_name + "/Interaction")
		var reached := await _walk_to_interactable(player, target)
		_check(reached, target_name + " is reachable by player movement")
		_check(
			await _interact_with_focused(player, target),
			target_name + " records through focused interaction"
		)
	var route_evidence_ok := true
	for evidence_id in ["m02_route_a", "m02_route_b", "m02_route_c"]:
		var route_record: Dictionary = campaign.state.evidence.get(evidence_id, {})
		route_evidence_ok = (
			route_evidence_ok and route_record.get("mission_id", "") == "M02_THE_COLLECTION_ROUTE"
		)
	_check(route_evidence_ok, "all route observations persist with M02 source provenance")
	_check(m02.phase == "tail_van", "three route observations unlock the live vehicle tail")
	_check(van.route_active, "collection van starts its moving Ashfield route")
	var tail_checkpoint: Dictionary = campaign.state.missions.get("M02_THE_COLLECTION_ROUTE", {})
	_check(
		(
			tail_checkpoint.get("checkpoint", "") == "tail_van"
			and tail_checkpoint.get("objectives", {}).get("photograph_route", {}).get(
				"complete", false
			)
		),
		"completed route survey is the persisted tail-recovery checkpoint"
	)
	_check(
		van.get_node("KenneyDeliveryVehicle") != null,
		"sourced delivery vehicle model is integrated into the active scene"
	)
	van.stop_reached.connect(_record_vehicle_stop)
	# Deliberately lose the courier through ordinary movement input. Recovery must restore the
	# persisted tail checkpoint and retain all three observations; no test-only timer mutation.
	Input.action_press("move_back", 1.0)
	Input.action_press("run")
	for _i in 1800:
		if m02.recovery_count > 0:
			break
		await physics_frame
	_release_movement()
	if m02.recovery_count != 1 or m02.phase != "tail_van":
		print(
			(
				"M02 DIAGNOSTIC recovery phase=%s count=%d player=%s courier=%s distance=%.2f tail=%.2f lost=%.2f suspicion=%.2f failure_count=%s"
				% [
					str(m02.phase),
					m02.recovery_count,
					str(player.global_position),
					str(van.global_position),
					player.global_position.distance_to(van.global_position),
					float(m02.get("_tail_seconds")),
					float(m02.get("_tail_lost_seconds")),
					float(m02.get("_tail_suspicion")),
					str(
						campaign.state.missions.get("M02_THE_COLLECTION_ROUTE", {}).get(
							"failure_count", -1
						)
					),
				]
			)
		)
	_check(
		m02.recovery_count == 1 and m02.phase == "tail_van",
		"moving out of the courier's range restores the persistent M02 checkpoint"
	)
	_check(
		campaign.state.evidence.has("m02_route_a"), "checkpoint recovery preserves route evidence"
	)
	var recovered_state: Dictionary = campaign.state.missions.get("M02_THE_COLLECTION_ROUTE", {})
	_check(
		(
			int(recovered_state.get("failure_count", 0)) == 1
			and recovered_state.get("checkpoint", "") == "tail_van"
		),
		"failure count and retry checkpoint are durable in the campaign save"
	)
	# Steer on foot to a point behind the actual courier while its authored 3 m/s route advances.
	for _i in 1800:
		if m02.phase != "tail_van":
			break
		_steer_toward(player, van.global_position + Vector3(0.0, 0.0, 8.0))
		await physics_frame
	_release_movement()
	_check(
		m02.phase == "identify_stops",
		"sustained player-controlled proximity to the moving van completes tail objective"
	)

	var stop_a: Node3D = world.get_node("CollectionStop_A/Interaction")
	for _i in 1200:
		if vehicle_stops.has(0):
			break
		await physics_frame
	_check(vehicle_stops.has(0), "courier reaches and signals its first collection stop")
	var reached_stop_a := await _walk_to_interactable(player, stop_a)
	_check(reached_stop_a, "player reaches the first collection stop on foot")
	_check(
		await _interact_with_focused(player, stop_a, "Identify the first collection stop"),
		"focused interaction records the first actual collection stop"
	)
	_check(
		m02.phase == "identify_stops",
		"first actual collection stop records without skipping the second"
	)
	var stop_b: Node3D = world.get_node("CollectionStop_B/Interaction")
	for _i in 1500:
		if vehicle_stops.has(1):
			break
		await physics_frame
	_check(vehicle_stops.has(1), "courier reaches and signals its second collection stop")
	var reached_stop_b := await _walk_to_interactable(player, stop_b)
	_check(reached_stop_b, "player reaches the second collection stop on foot")
	_check(
		await _interact_with_focused(player, stop_b, "Identify the second collection stop"),
		"focused interaction records the second actual collection stop"
	)
	_check(m02.phase == "await_garage", "two distinct stops unlock the ledger route")
	_check(
		campaign.state.evidence.has("m02_stop_a") and campaign.state.evidence.has("m02_stop_b"),
		"both distinct collection-stop records persist before garage access"
	)
	for _i in 1800:
		if m02.phase == "intercept_ledger" and van.parked_at_garage:
			break
		await physics_frame
	var garage_reached: bool = m02.phase == "intercept_ledger" and van.parked_at_garage
	if not garage_reached:
		var saved_m02: Dictionary = campaign.state.missions.get("M02_THE_COLLECTION_ROUTE", {})
		print(
			(
				"M02 DIAGNOSTIC garage phase=%s z=%.2f route_active=%s parked=%s waypoint=%s stop_events=%s objectives=%s"
				% [
					str(m02.phase),
					van.global_position.z,
					str(van.route_active),
					str(van.parked_at_garage),
					str(van.get("_waypoint_index")),
					str(vehicle_stops),
					str(saved_m02.get("objectives", {})),
				]
			)
		)
	_check(
		garage_reached, "moving courier parks at the real collection garage before ledger access"
	)
	var ledger: Node3D = van.get_node("LedgerAccess")
	var reached_ledger := await _walk_to_interactable(player, ledger)
	if not reached_ledger:
		print(
			(
				"M02 DIAGNOSTIC ledger reach player=%s target=%s distance=%.2f focus=%s van=%s"
				% [
					str(player.global_position),
					str(ledger.global_position),
					player.global_position.distance_to(ledger.global_position),
					str(player.current_focus()),
					str(van.global_position),
				]
			)
		)
	_check(reached_ledger, "player reaches the parked garage vehicle on foot")
	_check(
		await _interact_with_focused(player, ledger, "Recover the paper ledger"),
		"focused ledger interaction opens its consequential choice"
	)
	_check(
		not campaign.state.choices.has("M02_THE_COLLECTION_ROUTE:ledger"),
		"ledger choice is not committed before player selection"
	)
	dialogue_ui = world.get_node_or_null("Dialogue")
	var choice_ready: bool = dialogue_ui != null and dialogue_ui.has_choices()
	_check(choice_ready, "ledger presents a real two-option gameplay choice")
	var quiet_choice_available := false
	if choice_ready:
		var options: Array = dialogue_ui.current_choices()
		quiet_choice_available = (
			options.size() == 2 and options[0].get("id", "") == "quiet_seizure"
		)
	_check(quiet_choice_available, "quiet seizure remains an explicit selectable consequence")
	if quiet_choice_available:
		var quiet_button: Button = dialogue_ui.choice_box.get_child(0)
		quiet_button.pressed.emit()
		await process_frame
	_check(m02.phase == "complete", "quiet seizure completes the playable M02 route")
	_check(
		campaign.state.campaign.completed_missions.has("M02_THE_COLLECTION_ROUTE"),
		"M02 completion persists in campaign progression"
	)
	_check(
		campaign.state.world_flags.get("m02_ledger_seized_quietly", false),
		"quiet choice persists its gameplay consequence"
	)
	_check(
		campaign.state.evidence.has("m02_paper_ledger"),
		"ledger interaction records persistent M02 evidence"
	)
	_check(
		campaign.state.evidence.has("m01_receipt"),
		"M01 evidence is not overwritten by M02 evidence"
	)
	var child_output: Array = []
	var child_exit := (
		OS
		. execute(
			OS.get_executable_path(),
			[
				"--headless",
				"--path",
				ProjectSettings.globalize_path("res://"),
				"--script",
				"tests/m02_persistence_process_check.gd",
				"--",
				campaign.save_path,
			],
			child_output,
			true,
		)
	)
	for line in child_output:
		print(str(line))
	_check(
		child_exit == 0 and str(child_output).contains("M02 PROCESS PASS"),
		"M02 completion, choice, consequences and both missions' evidence survive a new process"
	)
	_finish()


func _finish() -> void:
	print("M02 TRANSITION RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)
