extends SceneTree
## Runtime-facing input/focus/interact smoke test for the actual Ashfield scene.
## This complements, but does not replace, the M01 mission acceptance suite: it verifies that a gameplay
## action moves the real CharacterBody3D and that the real player's interaction signal reaches the HUD,
## which dispatches the world event to the mission controller. No objective helper is called directly.

const CKPT := "user://m01_checkpoint.json"
var checks := 0
var failures := 0

func _check(ok: bool, label: String, detail := "") -> void:
	checks += 1
	if ok:
		print("PLAYERPATH PASS ", label)
	else:
		failures += 1
		print("PLAYERPATH FAIL ", label, " ", detail)

func _initialize() -> void:
	call_deferred("_run")

func _send_key(physical_key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = physical_key
	event.keycode = physical_key
	event.pressed = pressed
	Input.parse_input_event(event)


func _walk_to_mags(scene: Node) -> CharacterBody3D:
	for i in 45:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("Player")
	var dialogue: Node = scene.get_node("Dialogue")
	# Advance the authored opening lines using the same E key event the player uses in-game.
	for i in 6:
		if not dialogue.is_active():
			break
		_send_key(KEY_E, true)
		await process_frame
		_send_key(KEY_E, false)
		await process_frame
	_check(not dialogue.is_active(), "opening dialogue advances via dispatched interact input")
	var start := player.global_position
	_send_key(KEY_W, true)
	for i in 24:
		await physics_frame
	_send_key(KEY_W, false)
	for i in 3:
		await physics_frame
	var moved := start.distance_to(player.global_position)
	_check(moved > 0.15, "move_forward moves live player body", "distance=%0.3f" % moved)
	_check(player.current_focus() == null, "out-of-range world object is not focused")

	# Walk to Mags with engine-dispatched S+D inputs from her authored approach; no teleporting the
	# player or invoking interaction functions. This proves movement and target detection compose.
	var mags: Node3D = scene.get_node("NPC_Mags")
	_send_key(KEY_S, true)
	_send_key(KEY_D, true)
	for i in 85:
		await physics_frame
	_send_key(KEY_S, false)
	_send_key(KEY_D, false)
	_send_key(KEY_S, true)
	for i in 32:
		await physics_frame
	_send_key(KEY_S, false)
	for i in 4:
		await physics_frame
	var mags_distance := player.global_position.distance_to(mags.global_position)
	_check(mags_distance <= 2.6 and player.current_focus() == mags,
		"engine input approaches and focuses Mags", "distance=%0.3f focus=%s player=%s mags=%s" % [
		mags_distance, str(player.current_focus()), str(player.global_position), str(mags.global_position)])
	return player


func _run() -> void:
	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	var packed: PackedScene = load("res://scenes/ashfield.tscn")
	var scene := packed.instantiate()
	root.add_child(scene)
	var player: CharacterBody3D = await _walk_to_mags(scene)
	var mission: Node = scene.get_node("Mission")
	var hud: Node = scene.get_node("HUD")
	var mags: Node3D = scene.get_node("NPC_Mags")
	_check(String(hud.prompt_label.text) == "[E]  Talk to Mags",
		"HUD shows Mags-specific interaction prompt", hud.prompt_label.text)
	_send_key(KEY_E, true)
	_send_key(KEY_E, false)
	for i in 3:
		await process_frame
	var mags_dialogue: Node = scene.get_node("Dialogue")
	var choices: Array = mags_dialogue.current_choices()
	_check(String(mission.phase) == "decision_mags", "Mags conversation opens authored decision",
		String(mission.phase))
	_check(mags_dialogue.has_choices() and mags_dialogue.panel.visible,
		"real dialogue UI presents decision choices")
	_check(String(hud.prompt_label.text) == "",
		"modal dialogue hides unrelated nearby world prompt", hud.prompt_label.text)
	_check(choices.size() == 2, "decision UI exposes both canonical choices", str(choices))
	if choices.size() == 2:
		_check(String(choices[0].get("id")) == "protect_mags"
			and String(choices[1].get("id")) == "expose_mags",
			"choice IDs preserve M01 branch semantics", str(choices))
	# Select option one using a real key event sent through Godot's input dispatcher. The actual dialogue
	# UI handles its keyboard-accessible numbered choice and applies the selected branch.
	_send_key(KEY_1, true)
	_send_key(KEY_1, false)
	for i in 3:
		await process_frame
	var runtime: Node = scene.get_node("MissionRuntime")
	_check(String(runtime.decisions.get(1, "")) == "protect_mags",
		"real UI selection records protect_mags", str(runtime.decisions))
	_check(bool(mission.state.get("mags_protected", false))
		and bool(runtime.flags.get("m01_mags_protected", false)),
		"protect choice applies persistent trust consequence")
	_check(int(mission.current_objective) == 3,
		"choice advances M01 witness objective", str(mission.current_objective))
	_check(String(mags_dialogue.line_label.text).contains("Your name stays out of it"),
		"choice produces canonical narrative response", mags_dialogue.line_label.text)
	_check(FileAccess.file_exists(CKPT), "decision automatically writes production checkpoint")
	_check(not mags.can_interact(), "completed Mags interaction cannot be replayed in current scene")

	# Reload the actual production PackedScene. Its _ready path restores the checkpoint; the test never
	# assigns mission fields or calls load_checkpoint itself.
	scene.queue_free()
	for i in 3:
		await process_frame
	var reloaded := packed.instantiate()
	root.add_child(reloaded)
	for i in 45:
		await physics_frame
	var restored_mission: Node = reloaded.get_node("Mission")
	var restored_runtime: Node = reloaded.get_node("MissionRuntime")
	var restored_hud: Node = reloaded.get_node("HUD")
	var restored_mags: Node3D = reloaded.get_node("NPC_Mags")
	_check(int(restored_mission.current_objective) == 3
		and String(restored_mission.phase) == "follow_receipt",
		"scene reload restores mission progression",
		"objective=%s phase=%s" % [restored_mission.current_objective, restored_mission.phase])
	_check(String(restored_runtime.decisions.get(1, "")) == "protect_mags"
		and bool(restored_mission.state.get("mags_protected", false))
		and bool(restored_runtime.flags.get("m01_mags_protected", false)),
		"scene reload preserves Mags decision and consequence")
	_check(restored_hud.objective_label.text.contains("[x] Question Mags and Calloway"),
		"restored HUD reflects completed witness objective", restored_hud.objective_label.text)
	_check(not restored_mags.can_interact(),
		"restored Mags cannot reopen an already recorded decision")
	_check(not reloaded.get_node("Dialogue").is_active(),
		"restored mission does not replay opening dialogue")

	# Start a clean second playthrough to cover the other canonical branch through the same live input/UI
	# route, then verify its distinct persistent local-heat consequence across another scene reload.
	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	reloaded.queue_free()
	for i in 3:
		await process_frame
	var expose_scene := packed.instantiate()
	root.add_child(expose_scene)
	await _walk_to_mags(expose_scene)
	var expose_mission: Node = expose_scene.get_node("Mission")
	var expose_dialogue: Node = expose_scene.get_node("Dialogue")
	_send_key(KEY_E, true)
	_send_key(KEY_E, false)
	for i in 3:
		await process_frame
	_check(expose_dialogue.has_choices() and expose_dialogue.current_choices().size() == 2,
		"alternate run reaches the actual two-choice Mags UI")
	_send_key(KEY_2, true)
	_send_key(KEY_2, false)
	for i in 3:
		await process_frame
	var expose_runtime: Node = expose_scene.get_node("MissionRuntime")
	_check(String(expose_runtime.decisions.get(1, "")) == "expose_mags",
		"real UI selection records expose_mags", str(expose_runtime.decisions))
	_check(bool(expose_mission.state.get("mags_exposed", false))
		and not bool(expose_mission.state.get("mags_protected", false))
		and int(expose_runtime.flags.get("local_heat", 0)) == 1,
		"expose choice applies its distinct persistent heat consequence")
	_check(String(expose_dialogue.line_label.text).contains("Calloway"),
		"expose branch shows its authored response", expose_dialogue.line_label.text)
	_check(not expose_scene.get_node("NPC_Mags").can_interact(),
		"exposed Mags decision is not replayable")

	expose_scene.queue_free()
	for i in 3:
		await process_frame
	var expose_reloaded := packed.instantiate()
	root.add_child(expose_reloaded)
	for i in 45:
		await physics_frame
	var expose_restored: Node = expose_reloaded.get_node("Mission")
	var expose_restored_rt: Node = expose_reloaded.get_node("MissionRuntime")
	_check(String(expose_restored_rt.decisions.get(1, "")) == "expose_mags"
		and bool(expose_restored.state.get("mags_exposed", false))
		and int(expose_restored_rt.flags.get("local_heat", 0)) == 1,
		"expose decision and heat survive scene reload")
	_check(expose_reloaded.get_node("HUD").objective_label.text.contains("[x] Question Mags and Calloway"),
		"expose-branch HUD restores objective completion")
	_check(not expose_reloaded.get_node("NPC_Mags").can_interact(),
		"reloaded expose branch cannot reopen Mags decision")

	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	expose_reloaded.queue_free()
	for i in 2:
		await process_frame
	print("PLAYERPATH RESULT %s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)
