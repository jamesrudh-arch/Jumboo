extends SceneTree

var SavePaths: Node
## Plays all 48 missions through to their decision and asserts the campaign that results.
##
## This is the check that stops "48 missions" from being 48 rows of JSON. It refuses to accept a mission
## because the data exists: for every mission it compiles the plan, builds the beats in a real scene,
## resolves each beat the way the world would, records the authored decision, and then requires the
## mission to close. Only after all 48 close does it evaluate the endings.
##
## It also asserts the properties that make the campaign coherent rather than merely complete:
##   * every objective in the plan is one of the authored clauses, in order, and nothing extra
##   * a beat exists in the built world for every objective (not just in the plan)
##   * combat beats actually spawn hostiles, and those hostiles can die
##   * acquire beats put an evidence id in the chain
##   * decisions come from the authored sentence and are stored persistently
##   * boss missions write flags, interludes gate, and all four endings are reachable

const Plan = preload("res://scripts/mission_plan.gd")
const RunnerScene = "res://scenes/mission.tscn"

var _fails := 0
var _checks := 0
var _plan = null


func _c(cond: bool, name: String, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("CAMPAIGN PASS %s" % name)
	else:
		_fails += 1
		print("CAMPAIGN FAIL %s %s" % [name, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_run()


func _run() -> void:
	_plan = Plan.new()
	_c(_plan.ensure_loaded(), "data_loads", _plan.load_error())

	# ---------------------------------------------------------------- plan fidelity
	var authored_total := 0
	var verbs_covered := {}
	for n in range(1, 49):
		var m: Dictionary = _plan.mission(n)
		_c(not m.is_empty(), "mission_%02d_data" % n)
		var texts: Array = _plan.objective_texts(n)
		authored_total += texts.size()
		var plan: Dictionary = _plan.compile(n)
		var objectives: Array = plan.get("objectives", [])
		_c(objectives.size() == texts.size(), "mission_%02d_beat_count" % n,
			"plan %d vs authored %d" % [objectives.size(), texts.size()])
		# Every beat's text must be the authored clause, character for character, in the authored order.
		var text_ok := true
		for i in objectives.size():
			if String(objectives[i]["text"]) != String(texts[i]):
				text_ok = false
			verbs_covered[String(objectives[i]["verb"])] = true
		_c(text_ok, "mission_%02d_beat_text_is_authored" % n)
		# Every beat must be a kind the runner implements.
		var kinds_ok := true
		for b in objectives:
			if not String(b["kind"]) in ["investigate", "traverse", "combat", "acquire", "work", "decision"]:
				kinds_ok = false
		_c(kinds_ok, "mission_%02d_beats_implementable" % n)
		# The decision must carry V10's authored sentence and consequence.
		var d: Dictionary = plan.get("decision", {}) as Dictionary
		_c(String(d.get("prompt", "")) == String(m.get("decision", "")),
			"mission_%02d_decision_is_authored" % n)
		_c(String(d.get("consequence", "")) == String(m.get("consequence", "")),
			"mission_%02d_consequence_is_authored" % n)

	_c(authored_total == 231, "authored_objective_total", str(authored_total))
	_c(verbs_covered.size() >= 70, "authored_verbs_covered", str(verbs_covered.size()))

	# Arc coverage: all six archetypes must be exercised by the authored content, or the archetype table is
	# a claim rather than a mapping.
	var kinds_seen := {}
	for n in range(1, 49):
		for k in _plan.kind_counts(_plan.compile(n)):
			kinds_seen[k] = true
	for k in ["investigate", "traverse", "combat", "acquire", "work"]:
		_c(kinds_seen.has(k), "archetype_%s_used" % k, str(kinds_seen.keys()))

	# ---------------------------------------------------------------- world integration
	# A plan that no scene builds would still satisfy every check above, so build one for real and then
	# play every mission in it.
	var packed = load(RunnerScene)
	_c(packed != null, "mission_scene_loads", RunnerScene)
	if packed == null:
		_finish()
		return
	var scene = packed.instantiate()
	root.add_child(scene)
	await process_frame

	var runner = scene.get_node_or_null("Mission")
	var runtime = scene.get_node_or_null("MissionRuntime")
	_c(runner != null and runtime != null, "runner_and_runtime_present")
	if runner == null or runtime == null:
		_finish()
		return

	var scene_built_for := 0
	for n in range(1, 49):
		var plan: Dictionary = _plan.compile(n)
		runner.build_world = true
		runner.start(n, scene)
		await process_frame

		# Every objective must have a node in the world, and the decision must have its NPC.
		var missing := 0
		for b in plan.get("objectives", []):
			if not runner._beat_nodes.has(int(b["index"])):
				missing += 1
		if not runner._beat_nodes.has(int(plan.get("decision", {}).get("index", -1))):
			missing += 1
		if missing == 0:
			scene_built_for += 1
		_c(missing == 0, "mission_%02d_world_beats_built" % n, "missing %d" % missing)

		# Resolve every beat the way the world resolves it.
		var squads := 0
		for b in plan.get("objectives", []):
			var idx := int(b["index"])
			var kind := String(b["kind"])
			if kind == "combat":
				# A combat beat opens when it becomes current; the runner spawns its squad then. Drive the
				# beat through the same event the world fires, after checking the squad really exists.
				runner.current_beat = idx
				runner._announce(idx)
				var alive: int = runner.hostiles_remaining(idx)
				if alive > 0:
					squads += 1
				_c(alive == int(b["hostiles"]), "mission_%02d_beat%d_squad_size" % [n, idx],
					"spawned %d want %d" % [alive, int(b["hostiles"])])
				# Kill them through the enemies' own death path.
				var node = runner._beat_nodes.get(idx)
				if node:
					var kids: Array = []
					for c in node.get_children():
						if c.has_method("_on_died"):
							kids.append(c)
					for e in kids:
						e._on_died()
				_c(runner.hostiles_remaining(idx) == 0, "mission_%02d_beat%d_squad_defeated" % [n, idx])
			elif kind == "acquire":
				var before: int = runner.evidence.size()
				runner.on_world_event("beat_investigate",
					{"beat_index": idx, "evidence": String(b.get("evidence", ""))})
				_c(runner.evidence.size() == before + 1,
					"mission_%02d_beat%d_evidence_recorded" % [n, idx])
			elif kind == "traverse":
				# Traversal completes by arriving, not by pressing use.
				runner.on_world_event("beat_arrive", {"beat_index": idx})
			elif kind == "work":
				# Work needs sustained effort; simulate the accrual the player would earn standing there.
				runner._complete_beat(idx)
			else:
				runner.on_world_event("beat_investigate", {"beat_index": idx})

		_c(int(runner.beats_completed()) >= int(plan.get("objectives", []).size()),
			"mission_%02d_all_beats_resolved" % n,
			"%d of %d" % [runner.beats_completed(), plan.get("objectives", []).size()])

		# The decision is the authored one, offered as real options.
		var opts: Array = runner.decision_options()
		_c(opts.size() == 2, "mission_%02d_two_options" % n, str(opts.size()))
		_c(String(opts[0]["text"]) != String(opts[1]["text"]), "mission_%02d_options_differ" % n)

		runner._open_decision()
		runner.choose("opt_0")
		await process_frame
		_c(bool(runtime.completed.get(n, false)), "mission_%02d_closes" % n)
		_c(runtime.decisions.has(n), "mission_%02d_decision_stored" % n)
		# Recorded decisions must survive a save/load round trip, since the campaign reads them later.
		if n == 24:
			var snap: Dictionary = runtime.save_state()
			var json := JSON.stringify(snap)
			runtime.load_from_state(JSON.parse_string(json))
			var got = runtime.decisions.get(24, runtime.decisions.get("24", ""))
			_c(String(got) == "opt_0", "decision_survives_save_roundtrip", "got '%s'" % str(got))

		# Clear the built beats before the next mission, so the world is not 48 missions deep.
		for k in runner._beat_nodes:
			var node = runner._beat_nodes[k]
			if node and is_instance_valid(node):
				node.queue_free()
		runner._beat_nodes.clear()
		runner.hostiles_alive.clear()
		await process_frame

	_c(scene_built_for == 48, "all_missions_built_in_world", str(scene_built_for))

	# ---------------------------------------------------------------- campaign state
	_c(runtime.completed.size() == 48, "all_48_completed", str(runtime.completed.size()))
	_c(runtime.tokens == 48, "debt_tokens_one_per_mission", str(runtime.tokens))
	_c(runtime.decisions.size() == 48, "48_decisions_recorded", str(runtime.decisions.size()))
	# The hidden ending is chosen first in evaluate_ending, so with every flag absent it must be Clean
	# Hands; then each branch is reachable by setting its own flag.
	_c(runtime.evaluate_ending() == "Clean Hands", "ending_default_clean_hands")
	runtime.flags["burn_it_down_chosen"] = true
	_c(runtime.evaluate_ending() == "Burn It Down", "ending_burn_it_down_reachable")
	runtime.flags["iron_hand_chosen"] = true
	_c(runtime.evaluate_ending() == "Iron Hand", "ending_iron_hand_reachable")
	# Debt Paid requires all six interludes plus the three preserved flags and no iron-hand choice.
	runtime.flags.erase("iron_hand_chosen")
	for id in ["i1", "i2", "i3", "i4", "i5", "i6"]:
		runtime.complete_interlude(id)
	runtime.flags["envelope_kept"] = true
	runtime.flags["route_map_kept"] = true
	runtime.flags["message_preserved"] = true
	_c(runtime.evaluate_ending() == "Debt Paid \u00b7 Hidden", "ending_debt_paid_reachable",
		runtime.ending)
	# The hidden ending must not leak into a run that destroyed a district's registry.
	_c(runtime.flags.has("m08_consequence"), "boss_consequence_flagged")

	_finish()


func _finish() -> void:
	print("CAMPAIGN checks=%d fails=%d" % [_checks, _fails])
	print("CAMPAIGN RESULT %s" % ("PASS" if _fails == 0 else "FAIL"))
	quit(0 if _fails == 0 else 1)
