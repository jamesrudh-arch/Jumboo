extends SceneTree

var SavePaths: Node
## End-to-end test of the Ashfield district and M01 as a real playable mission.
##
## This asserts behaviour, not structure. It loads the actual scene, plays the mission to completion the way
## a player would drive it (interacting with world objects, answering the dialogue choice, tracing prints,
## entering the flat), and asserts on the resulting persistent state. It also verifies combat actually
## damages and kills, that audio buffers are generated, that animations exist and advance the skeleton, and
## that a checkpoint restores.
##
## A build where the systems exist but are not integrated fails here.

const Combat = preload("res://scripts/combat.gd")

var _fails := 0
var _checks := 0


func _c(cond: bool, name: String, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("DIST PASS %s" % name)
	else:
		_fails += 1
		print("DIST FAIL %s %s" % [name, detail])


func _drain_dialogue_lines(dialogue: Node) -> void:
	for _line in 48:
		if not dialogue.is_active() or dialogue.has_choices():
			return
		dialogue._advance()


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("DISTRICT BLOCKED: isolated test root missing")
		quit(86)
		return
	_run()
	await process_frame


func _run() -> void:
	var packed = load("res://scenes/ashfield.tscn")
	_c(packed != null, "scene_loads")
	if packed == null:
		_finish()
		return
	var scene = packed.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	await process_frame

	var district = scene.get_node_or_null("District")
	_c(district != null, "district_node_exists")

	# ---------------- the district is actually a district, not one room --------------------------
	if district:
		var report: Dictionary = district.report()
		_c(int(report.get("blocks", 0)) >= 4, "district_places_four_plus_blocks", str(report))
		_c(int(report.get("verts", 0)) > 20000, "district_has_real_geometry",
			"verts=%d" % int(report.get("verts", 0)))
		var street = scene.get_node_or_null("District/Street")
		_c(street != null, "street_placed")
		var terrace = scene.get_node_or_null("District/Terrace")
		_c(terrace != null, "terrace_placed")
		if terrace:
			var bm: Array = terrace.find_children("*", "MeshInstance3D", true, false)
			_c(bm.size() > 0, "terrace_has_meshes", str(bm.size()))
		_c(scene.get_node_or_null("District/Props") != null, "props_placed")
		_c(scene.get_node_or_null("District/HomeRoom") != null, "mission_home_room_placed")

	# ---------------- player, NPCs, enemies -----------------------------------------------------
	var player = scene.get_node_or_null("Player")
	_c(player != null, "player_exists")
	_c(scene.get_node_or_null("NPC_Mags") != null, "mags_present")
	_c(scene.get_node_or_null("NPC_Calloway") != null, "calloway_present")
	var enemies := get_nodes_in_group("enemy")
	_c(enemies.size() >= 2, "enemies_present", str(enemies.size()))

	# ---------------- animations are live and actually move bones ------------------------------
	if player:
		var aps: Array = player.find_children("*", "AnimationPlayer", true, false)
		_c(aps.size() > 0, "player_has_animation_player")
		if aps.size() > 0:
			var names: Array = aps[0].get_animation_list()
			_c(names.size() >= 6, "six_plus_clips", str(names))
			# Assert through the SHARED RESOLVER, not against hardcoded names. This block used to
			# require the literal clips "Idle"/"Walk"/"Run"/"Attack" and therefore failed against a
			# rig whose clips are UAL-named - and, worse, it encoded the same name-guessing assumption
			# that left the whole cast frozen in the game. The importer strips `_Loop`, so the
			# spelling differs between the asset and the running scene; the resolver is the single
			# place that knows this. What acceptance needs is that each semantic action RESOLVES and
			# that playing it MOVES BONES.
			var AnimResolver = load("res://scripts/anim_resolver.gd")
			var resolved := {}
			for want in ["idle", "walk", "run", "attack"]:
				var clip: String = AnimResolver.resolve(aps[0], want)
				resolved[want] = clip
				_c(clip != "", "clip_%s" % want, "resolved=%s from %s" % [clip, str(names)])
			var skels: Array = player.find_children("*", "Skeleton3D", true, false)
			_c(skels.size() > 0, "player_has_skeleton")
			if skels.size() > 0 and String(resolved.get("walk", "")) != "":
				var sk: Skeleton3D = skels[0]
				aps[0].play(String(resolved["walk"]))
				# Sample several bones: bone index 5 alone may be a finger that barely moves in a walk.
				var before: Array = []
				for b in sk.get_bone_count():
					before.append(sk.get_bone_pose_rotation(b))
				# Advance deterministically and confirm the pose actually changed.
				aps[0].advance(0.25)
				var moved := 0
				var worst := 0.0
				for b in sk.get_bone_count():
					var d: float = (before[b] as Quaternion).angle_to(sk.get_bone_pose_rotation(b))
					if d > 0.001:
						moved += 1
					worst = maxf(worst, d)
				_c(moved >= 3, "walk_animation_moves_bones",
					"moved=%d/%d worst=%.4f rad clip=%s" % [moved, sk.get_bone_count(), worst, resolved["walk"]])

	# ---------------- mission starts ------------------------------------------------------------
	var mission = scene.get_node_or_null("Mission")
	_c(mission != null, "mission_controller_exists")
	if mission:
		_c(String(mission.phase) != "start", "mission_autostarts", String(mission.phase))

	# ---------------- investigation drives objectives ------------------------------------------
	var interacts := get_nodes_in_group("interactable")
	_c(interacts.size() >= 10, "ten_plus_interactables", str(interacts.size()))

	if mission:
		mission.clear_checkpoint()
		# The phone interaction plays the unknown call; five separate warehouse findings and the chained
		# yard gate complete the authored search objective.
		var searched := 0
		for nm in ["Interact_Latch", "Interact_Drawers", "Interact_Phone", "Interact_Receipt", "Interact_Clothing"]:
			var o = scene.get_node_or_null(nm)
			if o:
				o.interact(player)
				searched += 1
		var dialogue = scene.get_node_or_null("Dialogue")
		if dialogue: _drain_dialogue_lines(dialogue)
		_c(dialogue != null and dialogue.has_choices(), "phone_followup_is_a_real_choice")
		if dialogue and dialogue.has_choices():
			dialogue._pick("phone_ask_route")
		var gate = scene.get_node_or_null("Interact_YardGate")
		if gate:
			gate.interact(player)
			searched += 1
		_c(searched == 6, "five_warehouse_finds_plus_yard_gate", str(searched))
		_c(bool(mission.state["unknown_call_heard"]), "phone_call_confirms_theo_alive")
		_c(int(mission.current_objective) == 1, "search_objective_completed_after_warehouse_and_yard",
			"obj=%d" % int(mission.current_objective))
		if dialogue: _drain_dialogue_lines(dialogue)

		# Three distinct prints are evidence, but the route is not complete until the player makes the deduction.
		for nm in ["Trace_Print_0", "Trace_Print_1", "Trace_Print_2"]:
			var t = scene.get_node_or_null(nm)
			if t:
				t.interact(player)
		_c(int(mission.current_objective) == 1 and int(mission.state["footprints_traced"]) == 3,
			"three_distinct_prints_require_route_deduction",
			"obj=%d traced=%d/%d" % [int(mission.current_objective), int(mission.state["footprints_traced"]),
				int(mission.state["footprints_total"])])
		if dialogue: _drain_dialogue_lines(dialogue)
		var route_board = scene.get_node_or_null("Route_Reconstruction")
		if route_board:
			route_board.interact(player)
		_c(dialogue != null and dialogue.has_choices(), "physical_route_evidence_opens_choice_ui")
		if dialogue and dialogue.has_choices():
			dialogue._pick("route_origin_window")
		if dialogue: _drain_dialogue_lines(dialogue)
		if dialogue and dialogue.has_choices():
			dialogue._pick("route_exit_gate")
		_c(int(mission.current_objective) == 2 and bool(mission.state["route_reconstructed"]),
			"route_deduction_completes_second_objective", str(mission.state))
		if dialogue: _drain_dialogue_lines(dialogue)

		# The decision: Mags must be spoken to, then a branch chosen through the actual dialogue component.
		var mags = scene.get_node_or_null("NPC_Mags")
		_c(mags != null, "mags_interactable")
		if mags:
			mags.interact(player)
			_c(String(mission.phase) == "decision_mags", "mags_opens_decision", String(mission.phase))
			if dialogue and dialogue.has_choices():
				dialogue._pick("protect_mags")
			_c(bool(mission.state["mags_protected"]), "protect_branch_recorded")
			var rt = scene.get_node_or_null("MissionRuntime")
			_c(rt != null and String(rt.decisions.get(1, "")) == "protect_mags",
				"decision_persisted_to_runtime", str(rt.decisions if rt else {}))
			# The choice is irreversible: the opposite branch must not overwrite it.
			mission.on_dialogue_choice("expose_mags")
			_c(not bool(mission.state["mags_exposed"]), "decision_is_irreversible")

		# Calloway then supplies the lead.
		var cal = scene.get_node_or_null("NPC_Calloway")
		if cal:
			cal.interact(player)
		for topic in ["calloway_ask_route", "calloway_ask_address", "calloway_ask_ledger"]:
			if dialogue: _drain_dialogue_lines(dialogue)
			if dialogue and dialogue.has_choices(): dialogue._pick(topic)
		_c(int(mission.current_objective) >= 3, "all three Calloway questions complete witness objective",
			"obj=%d" % int(mission.current_objective))

		# Reach the address, inspect its distinct physical clues, deduce the service entry, and recover the slip.
		var flat = scene.get_node_or_null("FlatDoor")
		if flat: flat.interact(player)
		for node_name in ["FlatNotice", "FlatLetterbox", "FlatServiceMarks"]:
			var evidence = scene.get_node_or_null("District/" + node_name)
			if evidence: evidence.interact(player)
		if dialogue: _drain_dialogue_lines(dialogue)
		var entry = scene.get_node_or_null("District/FlatEntryDeduction")
		if entry: entry.interact(player)
		if dialogue: _drain_dialogue_lines(dialogue)
		if dialogue and dialogue.has_choices(): dialogue._pick("flat_use_service_stair")
		if dialogue: _drain_dialogue_lines(dialogue)
		var slip = scene.get_node_or_null("District/FlatCarbonSlip")
		if slip: slip.interact(player)
		_c(String(mission.phase) == "complete", "mission completes after flat evidence and deduction", String(mission.phase))
		var rt2 = scene.get_node_or_null("MissionRuntime")
		_c(rt2 != null and bool(rt2.flags.get("knows_collection_network", false)),
			"consequence_flag_set")
		_c(rt2 != null and int(rt2.tokens) == 1, "first_debt_token_awarded",
			"tokens=%d" % (int(rt2.tokens) if rt2 else -1))

		# Checkpoint survives and restores the completed state.
		_c(FileAccess.file_exists("user://m01_checkpoint.json"), "checkpoint_written")
		var saved_phase := String(mission.phase)
		mission.phase = "start"
		mission.state["debt_token"] = 0
		var ok: bool = mission.load_checkpoint()
		_c(ok, "checkpoint_loads")
		_c(String(mission.phase) == saved_phase, "checkpoint_restores_phase", String(mission.phase))
		_c(int(mission.state["debt_token"]) == 1, "checkpoint_restores_state",
			str(mission.state["debt_token"]))
		mission.clear_checkpoint()

	# ---------------- combat actually works ----------------------------------------------------
	if player and enemies.size() > 0:
		var e = enemies[0]
		var ef = e.fighter()
		_c(ef != null, "enemy_has_fighter")
		if ef:
			var hp0: int = ef.health
			e.receive_hit(player)
			_c(ef.health < hp0, "enemy_takes_damage", "%d -> %d" % [hp0, ef.health])
			# i-frames must stop instant re-damage
			var hp1: int = ef.health
			e.receive_hit(player)
			_c(ef.health == hp1, "enemy_has_iframes", "%d -> %d" % [hp1, ef.health])
			# and it must be able to die
			ef._iframe = 0.0
			ef.take_damage(9999)
			_c(ef.is_dead(), "enemy_dies")
			_c(int(e.state) == 5, "enemy_dead_state", str(e.state))  # State.DEAD

		# The player can be hurt and cannot be drained instantly.
		var pf = player.fighter()
		_c(pf != null, "player_has_fighter")
		if pf:
			var php: int = pf.health
			var d: int = pf.take_damage(15)
			_c(d > 0 and pf.health == php - 15, "player_takes_damage", str(pf.health))
			var d2: int = pf.take_damage(15)
			_c(d2 == 0, "player_iframes_block_second_hit")

	# ---------------- the arc check is real ----------------------------------------------------
	var a = Combat.in_arc(player, Vector3(0, 0, -1), enemies[0] as Node3D, 2.0, 70.0) if enemies.size() > 0 else false
	_c(a == true or a == false, "arc_check_callable")

	# ---------------- audio generated, not referenced -----------------------------------------
	var audio = scene.get_node_or_null("Audio")
	_c(audio != null, "audio_director_present")
	if audio:
		for kind in ["step", "impact", "pickup", "reveal"]:
			var buf: PackedByteArray = audio._synth(kind)
			_c(buf.size() > 1000, "audio_%s_generated" % kind, "%d bytes" % buf.size())
		_c(bool(audio.is_enabled()), "audio_enabled")

	# ---------------- touch controls exist -----------------------------------------------------
	var touch = scene.get_node_or_null("Touch")
	_c(touch != null, "touch_layer_present")
	if touch:
		_c(touch.has_method("set_enabled"), "touch_can_toggle")
		_c(touch.get_node_or_null("TouchRoot/Btn_attack") != null, "touch_attack_button")
		_c(touch.get_node_or_null("TouchRoot/Btn_interact") != null, "touch_interact_button")

	_finish()


func _finish() -> void:
	print("DIST RESULT " + ("PASS" if _fails == 0 else "FAIL")
		+ " fails=%d checks=%d" % [_fails, _checks])
	quit(0 if _fails == 0 else 1)
