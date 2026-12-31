extends Node
## Authored playable M02 mission controller: moving collection route, proximity-based tailing,
## two time-windowed stop investigations, working cargo door, a meaningful ledger decision and save state.

signal phase_changed(phase: String)
signal objective_done(index: int)
signal checkpoint_saved(phase: String)
signal consequence(key: String)

const MISSION := 2
const TARGET_SCRIPT := preload("res://scripts/m02_target.gd")
const VEHICLE_SCENE := "res://assets/models/m02_collection_route.glb"
var campaign_path := ""
const M03_SCENE := "res://scenes/m03_name_in_the_wall.tscn"
const OBJECTIVES := [
	"Photograph the collection route",
	"Tail the marked van through market and residential lanes",
	"Identify both collection stops",
	"Intercept the paper ledger and decide how to use it",
]
const ROUTE := [
	Vector3(0.2, 0.0, 10.0),
	Vector3(0.2, 0.0, 3.5),
	Vector3(0.2, 0.0, -7.0),
	Vector3(0.2, 0.0, -19.5),
	Vector3(-2.5, 0.0, -29.0),
]

var save_paths: Node
var runtime: Node
var _dialogue: Node
var _world: Node3D
var _player: CharacterBody3D
var _van: Node3D
var _cargo_hinge: Node3D
var _garage: Node3D
var _route_set: Node3D
var _calloway: Node
var _hanlon: Node
var _tail_hud: Label
var _continue_button: Button
var _tail_active := false
var _route_started := false
var _route_stopped := false
var _route_wp := 0
var _stop_wait := 0.0
var _tail_good_seconds := 0.0
var _suspicion := 0.0
var _stops_found := [false, false]
var _stop_active := [false, false]
var _decision := ""
var _ledger_available := false
var _cargo_is_open := false
var _complete := false
var _briefed := false
var _saved_progress := false
var _targets := {}
var _done := [false, false, false, false]
var phase := "briefing"


func _ready() -> void:
	save_paths = get_node_or_null("/root/SavePaths")
	if not save_paths.require_valid():
		return
	campaign_path = save_paths.path("campaign_save.json")
	add_to_group("mission_controller")
	add_to_group("m02_mission")
	_world = get_parent() as Node3D
	_player = _world.get_node_or_null("Player") as CharacterBody3D
	_dialogue = _world.get_node_or_null("Dialogue")
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		runtime = n
		break
	if runtime:
		_load_m01_campaign_state()
		runtime.begin(MISSION)
		var stored: Array = runtime.objectives.get(MISSION, [])
		for i in mini(stored.size(), _done.size()):
			_done[i] = bool(stored[i])
	_configure_m02_world()
	phase = "briefing"
	emit_signal("phase_changed", phase)
	call_deferred("_finish_world_setup")


func _finish_world_setup() -> void:
	_spawn_route_set()
	_create_route_interactions()
	_create_m02_hud()
	if _calloway and _calloway.has_signal("spoken_to"):
		_calloway.spoken_to.connect(_on_calloway_spoken)
	if _hanlon and _hanlon.has_signal("spoken_to"):
		_hanlon.spoken_to.connect(_on_hanlon_spoken)
	set_process(true)
	print("M02 READY The Collection Route; 4 ordered objectives; two time-windowed stops")


func _load_m01_campaign_state() -> void:
	# M01 writes a completed runtime snapshot before its visible Continue button opens M02.
	# Only restore that previous-mission snapshot here; an already completed M02 save is not replayed.
	var parsed = save_paths.load_json(campaign_path)
	if not parsed is Dictionary:
		return
	var completed: Dictionary = parsed.get("completed", {})
	var m01_done := bool(completed.get("1", completed.get(1, false)))
	var m02_done := bool(completed.get("2", completed.get(2, false)))
	if m01_done and not m02_done:
		runtime.load_from(campaign_path)


func _configure_m02_world() -> void:
	if not _player:
		push_error("M02: Ashfield player missing")
		return
	# M02 reuses the real Ashfield street, district collision, player, camera, touch controls and HUD.
	# Strip M01-only clue markers and local cast; no M01 progression code runs in this scene.
	for node in get_tree().get_nodes_in_group("interactable"):
		if node.name not in ["NPC_Calloway"]:
			node.queue_free()
	var mags := _world.get_node_or_null("NPC_Mags")
	if mags:
		mags.queue_free()
	for enemy_name in ["Enforcer_1", "Enforcer_2"]:
		var enemy := _world.get_node_or_null(enemy_name)
		if enemy:
			enemy.queue_free()
	_player.global_position = Vector3(-3.4, 0.96, 16.0)
	_player.rotation.y = 0.0
	_player.can_move = true
	_calloway = _world.get_node_or_null("NPC_Calloway")
	if _calloway:
		_calloway.global_position = Vector3(-2.8, 0.0, 18.0)
		_calloway.npc_name = "Calloway"
		_calloway.dialogue_key = "m02_calloway"
		_calloway.set("_talked", false)


func _spawn_route_set() -> void:
	var packed := load(VEHICLE_SCENE) as PackedScene
	if not packed:
		push_error("M02: missing Blender-authored route kit " + VEHICLE_SCENE)
		return
	_route_set = packed.instantiate() as Node3D
	_route_set.name = "M02RouteSet"
	_world.add_child(_route_set)
	_van = _route_set.find_child("CollectionVan", true, false) as Node3D
	var stall_a := _route_set.find_child("AshfieldMarketStall", true, false) as Node3D
	var garage := _route_set.find_child("CollectionGarageKit", true, false) as Node3D
	_cargo_hinge = _van.find_child("CargoDoorHinge", true, false) as Node3D if _van else null
	if not _van or not stall_a or not garage:
		push_error("M02: Blender GLB hierarchy missing vehicle/stall/garage root")
		return
	# First real route asset is in-world near the Ashfield market frontage. The second stop uses
	# a second instance of the same original, authored stall kit to keep district art coherent.
	stall_a.global_position = Vector3(-5.4, 0.0, 1.4)
	garage.global_position = Vector3(-5.4, 0.0, -34.2)
	garage.rotation.y = PI
	_add_collision_proxy(stall_a, "MarketStallCollision", Vector3(0, 1.05, 0), Vector3(2.55, 2.3, 1.02))
	_add_collision_proxy(garage, "GarageFacadeCollision", Vector3(0, 1.58, 0), Vector3(5.75, 3.2, 0.45))
	_add_collision_proxy(_van, "CollectionVanCollision", Vector3(0, 1.0, 0), Vector3(1.92, 1.82, 4.15))
	_van.global_position = ROUTE[0]
	_van.rotation.y = PI
	var stall_b := stall_a.duplicate() as Node3D
	stall_b.name = "AshfieldMarketStallStopTwo"
	_route_set.add_child(stall_b)
	stall_b.global_position = Vector3(5.8, 0.0, -14.1)
	stall_b.rotation.y = PI
	_add_collision_proxy(stall_b, "MarketStallCollision", Vector3(0, 1.05, 0), Vector3(2.55, 2.3, 1.02))
	# Individual vendor silhouettes use the existing animated humanoid pipeline, not primitive stand-ins.
	_add_named_npc("MarketVendorNorth", "Market trader", Vector3(-6.0, 0.0, -1.0), "market_vendor_north")
	_add_named_npc("MarketVendorSouth", "Market trader", Vector3(6.1, 0.0, -15.2), "market_vendor_south")
	_hanlon = _add_named_npc("Hanlon", "Hanlon", Vector3(-3.5, 0.0, -30.4), "m02_hanlon")


func _add_collision_proxy(parent: Node3D, node_name: String, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	parent.add_child(body)


func _add_named_npc(node_name: String, label: String, pos: Vector3, key: String) -> Node:
	var actor := CharacterBody3D.new()
	actor.name = node_name
	actor.position = pos
	actor.collision_layer = 2
	actor.collision_mask = 1
	actor.set_script(load("res://scripts/npc.gd"))
	actor.set("npc_name", label)
	actor.set("dialogue_key", key)
	actor.set("faces_player", true)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.31
	capsule.height = 1.8
	shape.shape = capsule
	actor.add_child(shape)
	var model := Node3D.new()
	model.name = "Model"
	actor.add_child(model)
	var human := load("res://assets/models/marcus_hero.glb") as PackedScene
	if human:
		var instance := human.instantiate()
		instance.name = "Body"
		model.add_child(instance)
	_world.add_child(actor)
	return actor


func _create_route_interactions() -> void:
	_targets["RouteBoard"] = _create_target("RouteBoard", "Photograph the route markings", "Photograph the route", Vector3(-3.9, 0.0, 14.6), Color(0.87, 0.68, 0.34))
	_targets["StopOneEvidence"] = _create_target("StopOneEvidence", "Identify the first collection stop", "Inspect collection stop one", Vector3(-5.5, 0.0, -7.4), Color(0.81, 0.59, 0.26))
	_targets["StopTwoEvidence"] = _create_target("StopTwoEvidence", "Identify the second collection stop", "Inspect collection stop two", Vector3(5.3, 0.0, -19.1), Color(0.81, 0.59, 0.26))
	_targets["VanCargoHandle"] = _create_target("VanCargoHandle", "Open or challenge the collection van", "Inspect the rear cargo door", Vector3(-2.5, 0.85, -30.7), Color(0.83, 0.43, 0.18))
	_targets["PaperLedger"] = _create_target("PaperLedger", "Take the paper ledger", "Recover the collection ledger", Vector3(-2.5, 0.15, -31.5), Color(0.38, 0.69, 0.59))
	_set_target_visible("StopOneEvidence", false)
	_set_target_visible("StopTwoEvidence", false)
	_set_target_visible("VanCargoHandle", false)
	_set_target_visible("PaperLedger", false)


func _create_target(node_name: String, display: String, prompt: String, pos: Vector3, color: Color) -> Node3D:
	var target := Node3D.new()
	target.name = node_name
	target.set_script(TARGET_SCRIPT)
	target.set("target_key", node_name)
	target.set("prompt_text", prompt)
	target.position = pos
	var marker := MeshInstance3D.new()
	marker.name = "EvidenceMarker"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.12
	mesh.bottom_radius = 0.18
	mesh.height = 0.62
	marker.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color * 0.32
	mat.roughness = 0.62
	marker.material_override = mat
	marker.position.y = 0.42
	target.add_child(marker)
	var icon := Label3D.new()
	icon.name = "PromptIcon"
	icon.text = display.to_upper()
	icon.font_size = 36
	icon.pixel_size = 0.004
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.position.y = 1.12
	icon.modulate = color.lightened(0.18)
	target.add_child(icon)
	_world.add_child(target)
	return target


func _set_target_visible(key: String, visible: bool) -> void:
	var target: Node3D = _targets.get(key) as Node3D
	if target:
		target.visible = visible


func _create_m02_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "M02TailHUD"
	layer.layer = 5
	var panel := PanelContainer.new()
	panel.name = "TailPanel"
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -310.0
	panel.offset_right = -18.0
	panel.offset_top = 20.0
	panel.offset_bottom = 103.0
	var label := Label.new()
	label.name = "TailReadout"
	label.add_theme_font_size_override("font_size", 18)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(label)
	layer.add_child(panel)
	_world.add_child(layer)
	_tail_hud = label
	_continue_button = Button.new()
	_continue_button.name = "ContinueToM03"
	_continue_button.text = "CONTINUE  ·  A NAME IN THE WALL"
	_continue_button.custom_minimum_size = Vector2(440, 58)
	_continue_button.anchor_left = .5
	_continue_button.anchor_right = .5
	_continue_button.anchor_top = .88
	_continue_button.anchor_bottom = .88
	_continue_button.offset_left = -220
	_continue_button.offset_right = 220
	_continue_button.offset_top = -30
	_continue_button.offset_bottom = 30
	_continue_button.visible = false
	_continue_button.pressed.connect(_continue_to_m03)
	layer.add_child(_continue_button)
	_update_tail_hud(0.0)


func mission_title() -> String:
	return "MISSION 02  ·  THE COLLECTION ROUTE"


func objective_count() -> int:
	return OBJECTIVES.size()


func objective_label(index: int) -> String:
	return OBJECTIVES[index] if index >= 0 and index < OBJECTIVES.size() else ""


func objective_is_done(index: int) -> bool:
	return index >= 0 and index < _done.size() and _done[index]


func can_interact_target(key: String) -> bool:
	if _complete:
		return false
	match key:
		"RouteBoard": return not _done[0]
		"StopOneEvidence": return _route_started and _stop_active[0] and not _stops_found[0]
		"StopTwoEvidence": return _route_started and _stop_active[1] and not _stops_found[1]
		"VanCargoHandle": return _done[0] and _route_stopped and _stops_found.all(func(v): return bool(v)) and _decision == ""
		"PaperLedger": return _ledger_available and _decision != "" and not _complete
	return false


func on_m02_target(key: String, _by: Node) -> Dictionary:
	if not can_interact_target(key):
		return {"ok": false, "why": "mission_gate"}
	match key:
		"RouteBoard":
			_complete_objective(0)
			_route_started = true
			_tail_active = true
			phase = "tailing"
			emit_signal("phase_changed", phase)
			_say("MARCUS", "Route seven. Same van, three blocks apart. I'm staying with the turns.")
			return {"ok": true, "event": "route_photographed"}
		"StopOneEvidence":
			_set_target_visible("StopOneEvidence", false)
			_stops_found[0] = true
			_mark_stop("M02_market_stop_a")
			_check_stops()
			_say("MARCUS", "First stop: a grocery debt settled in cash, recorded before the driver leaves.")
			return {"ok": true, "event": "stop_one_recorded"}
		"StopTwoEvidence":
			_set_target_visible("StopTwoEvidence", false)
			_stops_found[1] = true
			_mark_stop("M02_market_stop_b")
			_check_stops()
			_say("MARCUS", "Second address. The names match the route marks, not the street numbers.")
			return {"ok": true, "event": "stop_two_recorded"}
		"VanCargoHandle":
			_open_ledger_decision()
			return {"ok": true, "event": "ledger_choice_presented"}
		"PaperLedger":
			_complete_ledger_intercept()
			return {"ok": true, "event": "ledger_intercepted"}
	return {"ok": false, "why": "unknown_target"}


func _mark_stop(flag: String) -> void:
	if runtime:
		runtime.flags[flag] = true


func _check_stops() -> void:
	if _stops_found.all(func(v): return bool(v)) and not _done[2]:
		_complete_objective(2)
		if runtime:
			runtime.flags["m02_both_stops_verified"] = true
		if _route_stopped:
			_set_target_visible("VanCargoHandle", true)
		_save_checkpoint("both_stops_identified")


func _process(delta: float) -> void:
	if _route_started and not _route_stopped and _van:
		_advance_van(delta)
	if _route_started and _tail_active and _van and _player:
		var distance := _player.global_position.distance_to(_van.global_position)
		if distance >= 4.2 and distance <= 17.5:
			_tail_good_seconds += delta
			_suspicion = move_toward(_suspicion, 0.0, delta * 14.0)
		elif distance < 4.2:
			_suspicion = minf(100.0, _suspicion + delta * 13.0)
		else:
			_suspicion = minf(100.0, _suspicion + delta * 5.0)
		if _tail_good_seconds >= 5.0 and not _done[1]:
			_complete_objective(1)
			_tail_active = false
			phase = "identify_stops"
			emit_signal("phase_changed", phase)
			_say("CALLOWAY", "Don't crowd the van. Let it show you where the names become money.")
			_save_checkpoint("tail_complete")
		if _suspicion >= 100.0:
			_suspicion = 48.0
			_tail_good_seconds = maxf(0.0, _tail_good_seconds - 2.0)
			_say("MARCUS", "The passenger is watching the mirrors. Give them more room.")
		_update_tail_hud(distance)


func _advance_van(delta: float) -> void:
	if _route_wp >= ROUTE.size() - 1:
		_route_stopped = true
		_stop_wait = 0.0
		_set_target_visible("VanCargoHandle", _stops_found.all(func(v): return bool(v)))
		phase = "garage_intercept"
		emit_signal("phase_changed", phase)
		return
	if _stop_wait > 0.0:
		_stop_wait -= delta
		return
	var target: Vector3 = ROUTE[_route_wp + 1]
	var current: Vector3 = _van.global_position
	var d: Vector3 = target - current
	d.y = 0.0
	var length: float = d.length()
	if length <= 2.25:
		_route_wp += 1
		_van.global_position = Vector3(target.x, target.y, target.z)
		if _route_wp == 2:
			_stop_wait = 9.0
			_stop_active[0] = true
			_set_target_visible("StopOneEvidence", true)
			phase = "collection_stop_one"
			emit_signal("phase_changed", phase)
		elif _route_wp == 3:
			_stop_wait = 9.0
			_stop_active[1] = true
			_set_target_visible("StopTwoEvidence", true)
			phase = "collection_stop_two"
			emit_signal("phase_changed", phase)
		elif _route_wp == 4:
			_stop_wait = 2.0
		return
	var direction: Vector3 = d.normalized()
	_van.global_position += direction * minf(2.25 * delta, length)
	_van.rotation.y = atan2(direction.x, direction.z)


func _update_tail_hud(distance: float) -> void:
	if not _tail_hud:
		return
	var status := "ROUTE LOCKED"
	var tint := Color(0.88, 0.78, 0.53)
	if _complete:
		status = "LEDGER SECURED · HANLON IDENTIFIED"
		tint = Color(0.58, 0.84, 0.68)
	elif _suspicion >= 70.0:
		status = "CREW WATCHING MIRRORS"
		tint = Color(0.96, 0.42, 0.31)
	elif _tail_active and distance >= 4.2 and distance <= 17.5:
		status = "TAILING · KEEP YOUR DISTANCE"
		tint = Color(0.54, 0.83, 0.67)
	elif _route_started and not _route_stopped:
			status = "VAN LOST · REACQUIRE ROUTE"
			tint = Color(0.96, 0.62, 0.36)
	_tail_hud.text = "%s\nTAIL QUALITY  %02d%%     GAP  %.0f m" % [status, int(clampf(_tail_good_seconds / 5.0 * 100.0, 0, 100)), distance]
	_tail_hud.add_theme_color_override("font_color", tint)


func can_interact_npc(key: String) -> bool:
	if key == "m02_calloway": return not _briefed
	if key == "m02_hanlon":
		return _decision == "public_confrontation" and _hanlon != null and not bool(_hanlon.has_talked())
	return false


func _on_calloway_spoken(_npc: Node, key: String) -> void:
	if key != "m02_calloway" or _briefed:
		return
	_briefed = true
	phase = "briefed"
	emit_signal("phase_changed", phase)
	_say("CALLOWAY", "Marked vans visit the same addresses at the same hour. Watch the turns, not the people.")
	_say("MARCUS", "If I keep my distance, I can photograph the route and the stops.")
	if runtime:
		runtime.flags["m02_calloway_briefed"] = true
	_save_checkpoint("calloway_briefed")


func _on_hanlon_spoken(_npc: Node, key: String) -> void:
	if key == "m02_hanlon" and _decision == "public_confrontation":
		_say("HANLON", "Nobody disappears. They get reassigned.")


func _open_ledger_decision() -> void:
	if not _dialogue:
		push_error("M02: dialogue UI missing")
		return
	if not _dialogue.choice_made.is_connected(_on_choice):
		_dialogue.choice_made.connect(_on_choice)
	_dialogue.ask("MARCUS", "The route is proven. The ledger is still in the van. How do you take it?", [
		{"id": "m02_quiet_seizure", "text": "Open the cargo door quietly and take the ledger."},
		{"id": "m02_public_confrontation", "text": "Call Hanlon out in front of the market."},
	])


func _on_choice(choice: String) -> void:
	if choice not in ["m02_quiet_seizure", "m02_public_confrontation"] or _decision != "":
		return
	_decision = "quiet_seizure" if choice == "m02_quiet_seizure" else "public_confrontation"
	if runtime:
		runtime.record_decision(MISSION, _decision)
		runtime.flags["m02_ledger_approach"] = _decision
		runtime.flags["m02_calloway_leverage"] = _decision == "public_confrontation"
	if _decision == "quiet_seizure":
		_animate_cargo_door(true)
		_ledger_available = true
		_set_target_visible("PaperLedger", true)
		_say("MARCUS", "The route stops for thirty seconds. The driver left the ledger beside the manifest.")
	else:
		_ledger_available = true
		_set_target_visible("PaperLedger", true)
		_say("MARCUS", "Hanlon. You ran this route. Tell me where Theo went.")
		if _hanlon and _hanlon.has_method("interact"):
			_hanlon.interact(_player)
	_save_checkpoint("ledger_approach_selected")


func _animate_cargo_door(open: bool) -> void:
	if not _cargo_hinge:
		push_error("M02: cargo door hinge missing from imported van")
		return
	_cargo_is_open = open
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_cargo_hinge, "rotation:y", -1.72 if open else 0.0, 1.2)
	if open:
		_ledger_available = true


func _complete_ledger_intercept() -> void:
	if _complete or _decision.is_empty():
		return
	_complete_objective(3)
	_complete = true
	phase = "complete"
	if runtime:
		runtime.flags["m02_hanlon_identified"] = true
		runtime.flags["m02_collection_route_verified"] = true
		runtime.flags["m02_stops_found"] = _stops_found.duplicate()
		var result: Dictionary = runtime.finish(MISSION)
		if bool(result.get("ok", false)):
			runtime.save_to(campaign_path)
			print("M02 CONSEQUENCE Hanlon identified; decision=%s; campaign saved" % _decision)
		else:
			push_error("M02: campaign finish rejected " + str(result))
	emit_signal("phase_changed", phase)
	emit_signal("consequence", "hanlon_identified")
	_say("MARCUS", "Hanlon ran the field route for Dunne. The names, stops and collections are one moving register.")
	_save_checkpoint("mission_complete")
	if _continue_button:
		_continue_button.visible = true


func _complete_objective(index: int) -> void:
	if index < 0 or index >= _done.size() or _done[index]:
		return
	_done[index] = true
	if runtime:
		runtime.complete_objective(MISSION, index)
	emit_signal("objective_done", index)
	print("M02 OBJECTIVE index=%d text=%s" % [index, OBJECTIVES[index]])


func _say(speaker: String, line: String) -> void:
	if _dialogue and _dialogue.has_method("say"):
		_dialogue.say(speaker, line)
	else:
		print("M02 DIALOGUE %s: %s" % [speaker, line])


func _save_checkpoint(label: String) -> void:
	if runtime:
		runtime.save_to(campaign_path)
	_saved_progress = true
	emit_signal("checkpoint_saved", label)


func on_dialogue_choice(_option: String) -> void:
	# Dialogue UI forwards choices to every mission controller; the choice_made signal owns M02 routing.
	pass


func _continue_to_m03() -> void:
	if not runtime or not bool(runtime.completed.get(MISSION, false)):
		return
	if not ResourceLoader.exists(M03_SCENE):
		push_error("M02: next authored mission scene missing " + M03_SCENE)
		return
	get_tree().change_scene_to_file(M03_SCENE)


func current_phase() -> String:
	return phase


func tail_progress() -> Dictionary:
	return {"good_seconds": _tail_good_seconds, "suspicion": _suspicion,
		"route_waypoint": _route_wp, "stops_found": _stops_found.duplicate(), "phase": phase}
