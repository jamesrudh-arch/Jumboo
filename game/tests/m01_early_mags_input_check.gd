extends SceneTree

var SavePaths: Node
## Regression: early access to Mags must fail through production movement, focus, E input, HUD and mission routing.

var CKPT := ""
var checks := 0
var failures := 0


func _check(ok: bool, label: String, detail := "") -> void:
	checks += 1
	print("EARLYMAGS %s %s%s" % ["PASS" if ok else "FAIL", label, " | " + detail if detail != "" else ""])
	if not ok:
		failures += 1


func _send_key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


func _advance_dialogue(dialogue: Node) -> void:
	for _i in 8:
		if not dialogue.is_active():
			return
		_send_key(KEY_E, true)
		await process_frame
		_send_key(KEY_E, false)
		await process_frame


func _walk_to(player: CharacterBody3D, destination: Vector3) -> void:
	var pivot: Node3D = player.get_node("CameraPivot")
	for _attempt in 180:
		var delta := destination - player.global_position
		delta.y = 0.0
		if delta.length() <= 1.5:
			break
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
		for _frame in 8:
			await physics_frame
		for key in keys:
			_send_key(key, false)
		for _frame in 2:
			await physics_frame
	for _frame in 4:
		await physics_frame


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("EARLYMAGS BLOCKED: isolated test root missing")
		quit(86)
		return
	CKPT=SavePaths.path("m01_checkpoint.json")
	call_deferred("_run")


func _run() -> void:
	# Explicit isolated fixture setup; this is a regression harness, not the fresh-save acceptance run.
	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	print("EARLYMAGS FIXTURE fresh_checkpoint_absent=%s" % str(not FileAccess.file_exists(CKPT)))
	var packed: PackedScene = load("res://scenes/ashfield.tscn")
	var scene := packed.instantiate()
	root.add_child(scene)
	for _frame in 45:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("Player")
	var mission: Node = scene.get_node("Mission")
	var hud: Node = scene.get_node("HUD")
	var dialogue: Node = scene.get_node("Dialogue")
	var mags: Node3D = scene.get_node("NPC_Mags")
	await _advance_dialogue(dialogue)
	_check(int(mission.current_objective) == 0 and String(mission.phase) == "search_home",
		"fresh production scene remains at first search objective")

	# Traverse the room opening and follow the yard's open side to Mags. Movement arrives through mapped
	# W/A/S/D events; neither player.position nor mission progress is assigned by this test.
	await _walk_to(player, scene.get_node("Trace_Print_0").global_position)
	await _walk_to(player, scene.get_node("Trace_Print_1").global_position)
	var early_stand := mags.global_position + Vector3(-2.2, 0.0, 0.0)
	await _walk_to(player, early_stand)
	var distance := player.global_position.distance_to(mags.global_position)
	_check(distance <= float(mags.interact_range), "player physically reached Mags before prerequisites",
		"distance=%.3f" % distance)
	_check(player.current_focus() != mags and not String(hud.prompt_label.text).contains("Talk to Mags"),
		"production focus/HUD hides Mags until preceding objectives are done",
		"focus=%s prompt=%s" % [str(player.current_focus()), hud.prompt_label.text])
	_send_key(KEY_E, true)
	await process_frame
	_send_key(KEY_E, false)
	for _frame in 3:
		await process_frame
	_check(int(mission.current_objective) == 0 and String(mission.phase) == "search_home",
		"real E input cannot advance the mission through early Mags interaction",
		"objective=%d phase=%s" % [int(mission.current_objective), mission.phase])
	_check(not dialogue.has_choices() and not (dialogue.is_active() and dialogue.speaker_label.text == "Mags"),
		"early E input does not open Mags dialogue or decision UI")

	# The world-event boundary also rejects forged/duplicate delivery; the player-facing assertions above
	# remain the acceptance evidence for focus and input enforcement.
	mission.on_world_event("talk_mags")
	_check(not dialogue.has_choices() and int(mission.current_objective) == 0,
		"mission event router independently rejects out-of-order talk_mags")

	print("EARLYMAGS RESULT %s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)
