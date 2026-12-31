extends SceneTree

var SavePaths: Node
## Verifies all six districts load real geometry and expose their correct V10 act.
##
## This is the check that stops "six districts" from being six directory names. For each district it
## asserts the generated blocks exist, that geometry actually assembled, and that the district knows which
## eight missions and which power figure belong to it - matching the canon register.

const EXPECTED := [
	{"slug": "ashfield", "missions": [1, 8], "power": "Knuckles Dunne"},
	{"slug": "harbor", "missions": [9, 16], "power": "Kessler"},
	{"slug": "neon", "missions": [17, 24], "power": "Sable"},
	{"slug": "hollows", "missions": [25, 32], "power": "Hale"},
	{"slug": "foundry", "missions": [33, 40], "power": "Brandt"},
	{"slug": "crown", "missions": [41, 48], "power": "Vane"},
]

var _fails := 0
var _checks := 0


func _c(cond: bool, name: String, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("TOUR PASS %s" % name)
	else:
		_fails += 1
		print("TOUR FAIL %s %s" % [name, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_run()


func _run() -> void:
	var packed = load("res://scenes/district_tour.tscn")
	_c(packed != null, "tour_scene_loads")
	if packed == null:
		_finish()
		return
	var scene = packed.instantiate()
	root.add_child(scene)
	await process_frame

	var loader = scene.get_node_or_null("District")
	_c(loader != null, "loader_present")
	if loader == null:
		_finish()
		return

	var seen_verts := {}
	for spec in EXPECTED:
		var slug := String(spec["slug"])
		# Every one of the four blocks must exist on disk for every district.
		for block in ["street", "buildings", "props", "interiors"]:
			var p := "res://assets/models/%s_%s.glb" % [slug, block]
			_c(ResourceLoader.exists(p), "%s_%s_exists" % [slug, block], p)

		var rep: Dictionary = loader.load_district(slug)
		await process_frame

		_c(int(rep.get("blocks", 0)) == 4, "%s_four_blocks" % slug, str(rep.get("blocks")))
		var v := int(rep.get("verts", 0))
		_c(v > 15000, "%s_real_geometry" % slug, "verts=%d" % v)
		seen_verts[slug] = v

		# The district knows its own act from the V10 register.
		var rng: Array = loader.act_range()
		_c(rng.size() == 2 and int(rng[0]) == int(spec["missions"][0])
			and int(rng[1]) == int(spec["missions"][1]),
			"%s_act_range" % slug, str(rng))
		_c(loader.mission_count() == 8, "%s_eight_missions" % slug,
			str(loader.mission_count()))
		_c(loader.power_figure().contains(String(spec["power"])), "%s_power_figure" % slug,
			loader.power_figure())

		# Its missions must be the authored ones, not placeholders.
		var titles: Array = []
		for m in loader.missions:
			titles.append(String(m.get("title", "")))
			_c(String(m.get("sequence", "")).length() > 60, "%s_m%d_has_sequence"
				% [slug, int(m.get("number", 0))])
		titles.sort()
		_c(titles.size() == 8 and titles[0] != "", "%s_mission_titles" % slug, str(titles.size()))

	# Districts must not be identical recolours of one build.
	var distinct := {}
	for slug in seen_verts:
		distinct[int(seen_verts[slug])] = true
	_c(distinct.size() >= 4, "districts_have_distinct_geometry", str(seen_verts))

	# The whole 48-mission campaign is covered exactly once by the six acts.
	var covered := {}
	for spec in EXPECTED:
		for n in range(int(spec["missions"][0]), int(spec["missions"][1]) + 1):
			covered[n] = int(covered.get(n, 0)) + 1
	_c(covered.size() == 48, "all_48_missions_covered", str(covered.size()))
	var dupes := 0
	for n in covered:
		if int(covered[n]) != 1:
			dupes += 1
	_c(dupes == 0, "no_mission_double_assigned", str(dupes))

	# Power figures are the six canon names, all distinct.
	var powers := {}
	for spec in EXPECTED:
		powers[String(spec["power"])] = true
	_c(powers.size() == 6, "six_distinct_power_figures")

	_finish()


func _finish() -> void:
	print("TOUR RESULT " + ("PASS" if _fails == 0 else "FAIL")
		+ " fails=%d checks=%d" % [_fails, _checks])
	quit(0 if _fails == 0 else 1)
