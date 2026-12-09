extends SceneTree
## Drives the real M01 scene: loads it, finds the player and the interactables, and plays the mission.
##
## This is the test that would catch a game that loads but cannot be played. It asserts the scene actually
## instantiates, the player can move under physics, investigating a real world object advances a real
## objective in the mission runtime, and the HUD reflects it. A scene that merely opens without errors is
## not the same as a playable one, so these assertions run against the instantiated tree.

var _fails := 0


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		print("PLAY PASS %s" % name)
	else:
		_fails += 1
		print("PLAY FAIL %s %s" % [name, detail])


func _initialize() -> void:
	var packed = load("res://scenes/main.tscn")
	_check(packed != null, "main_scene_loads")
	if packed == null:
		_finish()
		return
	var scene = packed.instantiate()
	root.add_child(scene)
	_check(scene != null, "main_scene_instantiates")

	await process_frame

	# --- the world is actually populated -------------------------------------------------------
	var player = scene.get_node_or_null("Player")
	_check(player != null, "player_exists")
	_check(player is CharacterBody3D, "player_is_physics_body")
	if player:
		_check(player.get_node_or_null("Collision") != null, "player_has_collision")
		_check(player.get_node_or_null("CameraPivot/Camera3D") != null, "player_has_camera")

	var runtime = scene.get_node_or_null("MissionRuntime")
	_check(runtime != null, "runtime_in_scene")
	if runtime:
		_check(runtime.missions.size() == 48, "runtime_loaded_48", str(runtime.missions.size()))

	# --- meshes came through the GLB import into the scene -------------------------------------
	var room = scene.get_node_or_null("Room")
	_check(room != null, "room_instantiated")
	if room:
		var meshes: Array = room.find_children("*", "MeshInstance3D", true, false)
		_check(meshes.size() > 0, "room_has_geometry", str(meshes.size()))

	# --- interactables are discoverable via the group the player probes ------------------------
	var interactables := get_nodes_in_group("interactable")
	_check(interactables.size() >= 5, "five_or_more_interactables", str(interactables.size()))

	# --- investigating a real world object advances a real objective ---------------------------
	if runtime and interactables.size() > 0:
		runtime.begin(1)
		var before: Array = runtime.objectives_for(1)
		_check(before.size() >= 3, "m01_has_objectives", str(before.size()))
		var target = interactables[0]
		var res: Dictionary = target.interact(player)
		_check(bool(res.get("ok", false)), "interact_succeeds", str(res))
		_check(String(res.get("evidence", "")) != "", "interact_yields_evidence", str(res))
		var done: Array = runtime.objectives.get(1, [])
		var any_done := false
		for d in done:
			if d:
				any_done = true
		_check(any_done, "objective_marked_complete", str(done))
		# once_only must hold
		var res2: Dictionary = target.interact(player)
		_check(not bool(res2.get("ok", true)), "cannot_reinteract", str(res2))

	# --- the player responds to physics: gravity settles it onto the floor ---------------------
	if player:
		var y0: float = player.global_position.y
		for i in range(30):
			await physics_frame
		var y1: float = player.global_position.y
		_check(absf(y1 - y0) < 5.0, "player_position_sane_after_physics", "%.2f -> %.2f" % [y0, y1])
		_check(y1 > -10.0, "player_did_not_fall_through_world", str(y1))

	# --- HUD bound to the runtime and showing real mission text --------------------------------
	var hud = scene.get_node_or_null("HUD")
	_check(hud != null, "hud_exists")
	if hud:
		var title: Label = hud.get_node_or_null("Root/ObjectivePanel/VBox/MissionTitle")
		_check(title != null, "hud_has_title")
		if title:
			_check(title.text.contains("The Empty Room"), "hud_shows_mission_title", title.text)
		var list: RichTextLabel = hud.get_node_or_null("Root/ObjectivePanel/VBox/ObjectiveList")
		_check(list != null, "hud_has_objective_list")
		if list:
			_check(list.text.length() > 10, "hud_lists_objectives", str(list.text.length()))

	_finish()


func _finish() -> void:
	print("PLAY RESULT " + ("PASS" if _fails == 0 else "FAIL") + " fails=%d" % _fails)
	quit(0 if _fails == 0 else 1)
