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

func _press_interact(player: Node) -> void:
	var event := InputEventAction.new()
	event.action = "interact"
	event.pressed = true
	player._unhandled_input(event)

func _run() -> void:
	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	var packed: PackedScene = load("res://scenes/ashfield.tscn")
	var scene := packed.instantiate()
	root.add_child(scene)
	for i in 45:
		await physics_frame
	var player: CharacterBody3D = scene.get_node("Player")
	var mission: Node = scene.get_node("Mission")
	var hud: Node = scene.get_node("HUD")
	var start := player.global_position
	Input.action_press("move_forward")
	for i in 24:
		await physics_frame
	Input.action_release("move_forward")
	for i in 3:
		await physics_frame
	var moved := start.distance_to(player.global_position)
	_check(moved > 0.15, "move_forward moves live player body", "distance=%0.3f" % moved)
	_check(player.current_focus() == null, "out-of-range world object is not focused")

	# Place the player inside the latch's authored interaction reach, let the real focus scan run,
	# then send the mapped gameplay action through the player's production input handler.
	var latch: Node3D = scene.get_node("Interact_Latch")
	player.velocity = Vector3.ZERO
	player.global_position = latch.global_position + Vector3(0, -0.7, 0.9)
	for i in 4:
		await physics_frame
	_check(player.current_focus() == latch, "nearby latch becomes current focus",
		str(player.current_focus()))
	_press_interact(player)
	for i in 3:
		await physics_frame
	_check(bool(latch.get("_used")), "interact action uses focused latch")
	_check(bool(mission.state.get("found_latch", false)), "HUD routes interaction event into mission")
	var focused: Node3D = player.current_focus()
	var expected_prompt := ""
	if focused:
		expected_prompt = "[E]  " + String(focused.get("prompt_text"))
	_check(String(hud.prompt_label.text) == expected_prompt, "HUD prompt follows live player focus",
		"shown='%s' expected='%s'" % [hud.prompt_label.text, expected_prompt])
	_check(int(mission.current_objective) == 0, "one investigation cannot prematurely finish search",
		str(mission.current_objective))

	if FileAccess.file_exists(CKPT):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CKPT))
	scene.queue_free()
	for i in 2:
		await process_frame
	print("PLAYERPATH RESULT %s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)
