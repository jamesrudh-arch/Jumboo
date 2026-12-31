extends SceneTree

var SavePaths: Node
## Plays the authored M02 interaction path against the real Ashfield scene tree and imported GLB.

var failures := 0
var checks := 0
var scene: Node3D
var mission: Node
var runtime: Node
var player: CharacterBody3D


func _check(condition: bool, label: String, detail := "") -> void:
	checks += 1
	if condition:
		print("M02 PASS %s" % label)
	else:
		failures += 1
		print("M02 FAIL %s %s" % [label, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("M02 BLOCKED: isolated test root missing")
		quit(86)
		return
	_run()


func _run() -> void:
	var packed := load("res://scenes/m02_collection_route.tscn") as PackedScene
	_check(packed != null, "scene_resource_loads")
	if not packed:
		_finish()
		return
	scene = packed.instantiate() as Node3D
	root.add_child(scene)
	await process_frame
	await process_frame
	mission = scene.get_node_or_null("Mission")
	runtime = scene.get_node_or_null("MissionRuntime")
	player = scene.get_node_or_null("Player") as CharacterBody3D
	_check(mission != null and mission.has_method("mission_title"), "M02_mission_controller_replaces_M01")
	_check(runtime != null and runtime.objectives.has(2), "campaign_runtime_begins_mission_two")
	_check(player != null and player.global_position.distance_to(Vector3(-3.4, .96, 16.0)) < .2,
		"player_starts_at_route_observation_point", str(player.global_position if player else "missing"))
	if not mission or not player:
		_finish()
		return

	var van: Node3D = mission.get("_van")
	var route_set: Node3D = mission.get("_route_set")
	var hinge: Node3D = mission.get("_cargo_hinge")
	_check(van != null and hinge != null, "imported_van_and_working_door_hierarchy")
	_check(route_set != null and route_set.find_child("AshfieldMarketStall", true, false) != null
		and route_set.find_child("CollectionGarageKit", true, false) != null,
		"market_stall_and_collection_garage_instanced")
	var route_meshes: Array = route_set.find_children("*", "MeshInstance3D", true, false) if route_set else []
	var route_vertices := 0
	var route_surfaces := 0
	for mesh_instance in route_meshes:
		if mesh_instance.mesh == null: continue
		for surface in mesh_instance.mesh.get_surface_count():
			route_surfaces += 1
			route_vertices += mesh_instance.mesh.surface_get_array_len(surface)
	_check(route_meshes.size() >= 20 and route_surfaces >= 20 and route_vertices >= 10000,
		"Godot_imported_detailed_van_market_and_garage_geometry",
		"meshes=%d surfaces=%d verts=%d" % [route_meshes.size(), route_surfaces, route_vertices])
	_check(scene.get_node_or_null("HUD") != null and scene.get_node("HUD").get("mission") == mission,
		"shared_M01_HUD_binds_to_M02_controller")
	var calloway: Node = scene.get_node("NPC_Calloway")
	_check(bool(calloway.call("can_interact")), "Calloway_is_available_for_route_briefing")
	calloway.call("interact", player)
	_check(bool(mission.get("_briefed")) and bool(runtime.flags.get("m02_calloway_briefed", false)),
		"Calloway_briefing_is_interactive_and_saved")
	if not van or not hinge:
		_finish()
		return

	var board := scene.get_node("RouteBoard")
	var player_node: Node = player
	_check(bool(board.call("can_interact")), "route_photograph_target_available")
	board.call("interact", player_node)
	_check(bool(mission.objective_is_done(0)) and bool(mission.get("_route_started")),
		"photograph_starts_marked_van_route")
	var stops: Array = mission.get("_stops_found")
	var tail_progress := 0
	var safety := 500
	while not bool(mission.get("_route_stopped")) and safety > 0:
		safety -= 1
		# Keep a deliberate 8 m following gap; use the same per-frame update that the playable scene uses.
		player.global_position = van.global_position + Vector3(0.0, .96, 8.0)
		mission.call("_process", .1)
		if not bool(mission.get("_done")[1]): tail_progress += 1
		if bool(mission.get("_stop_active")[0]) and not bool(stops[0]):
			player.global_position = Vector3(-5.5, .96, -7.4)
			scene.get_node("StopOneEvidence").call("interact", player_node)
		if bool(mission.get("_stop_active")[1]) and not bool(stops[1]):
			player.global_position = Vector3(5.3, .96, -19.1)
			scene.get_node("StopTwoEvidence").call("interact", player_node)
	_check(safety > 0, "van_completes_authored_route", "waypoint=%s" % str(mission.get("_route_wp")))
	_check(tail_progress >= 50 and bool(mission.objective_is_done(1)),
		"proximity_tail_meter_requires_sustained_following", "samples=%d" % tail_progress)
	_check(stops.size() == 2 and bool(stops[0]) and bool(stops[1]) and bool(mission.objective_is_done(2)),
		"both_stop_windows_are_interactable_and_recorded", str(stops))
	_check(bool(mission.can_interact_target("VanCargoHandle")), "garage_intercept_unlocked_after_evidence")

	var handle := scene.get_node("VanCargoHandle")
	handle.call("interact", player_node)
	var dialogue = scene.get_node("Dialogue")
	for _line in 12:
		if not dialogue.is_active() or dialogue.has_choices():
			break
		dialogue.call("_advance")
	_check(bool(dialogue.is_active()) and bool(dialogue.has_choices()), "ledger_approach_presents_real_choice_ui")
	dialogue.call("_pick", "m02_quiet_seizure")
	_check(String(mission.get("_decision")) == "quiet_seizure" and runtime.decisions.get(2, "") == "quiet_seizure",
		"quiet_seizure_choice_persisted")
	_check(bool(mission.get("_ledger_available")) and bool(scene.get_node("PaperLedger").call("can_interact")),
		"cargo_door_choice_exposes_interactable_paper_ledger")
	scene.get_node("PaperLedger").call("interact", player_node)
	_check(bool(mission.objective_is_done(3)) and bool(runtime.completed.get(2, false)),
		"ledger_intercept_completes_mission_two")
	_check(bool(runtime.flags.get("m02_hanlon_identified", false)) and bool(runtime.flags.get("m02_collection_route_verified", false)),
		"Hanlon_and_moving_debt_register_consequence_recorded")
	_check(FileAccess.file_exists(SavePaths.path("campaign_save.json")), "campaign_save_written")
	print("M02 RESULT %s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	_finish()


func _finish() -> void:
	quit(0 if failures == 0 else 1)
