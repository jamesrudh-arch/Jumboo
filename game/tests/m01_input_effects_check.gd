extends SceneTree

const SCENE := "res://scenes/ashfield.tscn"

var failures := 0
var checkpoint_path := ""


func _initialize() -> void:
	call_deferred("run_test")


func check(condition: bool, label: String) -> void:
	if condition:
		print("M01_INPUT PASS: " + label)
	else:
		failures += 1
		push_error("M01_INPUT FAIL: " + label)


func run_test() -> void:
	var suffix := str(Time.get_ticks_usec())
	checkpoint_path = "user://m01_input_%s.json" % suffix
	var campaign = root.get_node_or_null("CampaignState")
	if campaign:
		campaign.save_path = "user://m01_input_campaign_%s.json" % suffix
		campaign.temp_path = campaign.save_path + ".tmp"
		campaign.backup_path = campaign.save_path + ".bak"
		campaign.reset_fresh()
		campaign.save_game()

	var packed: PackedScene = load(SCENE)
	check(packed != null, "integrated Ashfield gameplay scene loads")
	if packed == null:
		quit(1)
		return
	var scene: Node = packed.instantiate()
	scene.get_node("Mission").checkpoint_path = checkpoint_path
	root.add_child(scene)
	for _frame in 12:
		await physics_frame

	var mission: Node = scene.get_node("Mission")
	var player: CharacterBody3D = scene.get_node("Player")
	var latch: Node3D = scene.get_node("Interact_Latch")
	player.global_position = latch.global_position + Vector3(0.0, 0.0, -0.85)
	player._update_focus()
	check(player._focused == latch, "keyboard-controlled player focuses a reachable evidence object")
	var key_event := InputEventKey.new()
	key_event.keycode = KEY_E
	key_event.physical_keycode = KEY_E
	key_event.pressed = true
	player._unhandled_input(key_event)
	check(bool(mission.state.get("found_latch", false)), "keyboard E path records M01 latch evidence")
	check(
		campaign.state.evidence.get("m01_latch", {}).get("object_id", "") == "Interact_Latch",
		"keyboard investigation stores sourced evidence in the persistent campaign"
	)

	var touch: CanvasLayer = scene.get_node("Touch")
	touch.set_enabled(true)
	var drawers: Node3D = scene.get_node("Interact_Drawers")
	player.global_position = drawers.global_position + Vector3(0.0, 0.0, -0.85)
	player._update_focus()
	check(player._focused == drawers, "touch-enabled player focuses the next evidence target")
	var interact_button: Button = touch._buttons.get("interact")
	check(interact_button != null and interact_button.visible, "mobile interact button is present and enabled")
	if interact_button:
		Input.action_release("interact")
		interact_button.button_down.emit()
		check(Input.is_action_pressed("interact"), "touch button feeds the shared interact InputMap action")
		var touch_action := InputEventAction.new()
		touch_action.action = "interact"
		touch_action.pressed = true
		player._unhandled_input(touch_action)
		interact_button.button_up.emit()
		check(bool(mission.state.get("found_drawers", false)), "touch interact action records drawer evidence")
		check(
			campaign.state.evidence.get("m01_drawers", {}).get("object_id", "") == "Interact_Drawers",
			"touch investigation stores sourced evidence in the persistent campaign"
		)
		Input.action_release("interact")
	check(int(mission.current_objective) == 0, "two distinct evidence interactions do not skip the four-item objective")
	scene.queue_free()
	await process_frame

	print("M01_INPUT RESULT failures=%d" % failures)
	quit(1 if failures else 0)
