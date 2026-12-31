extends SceneTree

var SavePaths: Node
var fails := 0
func _c(c: bool, n: String, d: String = "") -> void:
	if c: print("SWAP PASS ", n)
	else:
		fails += 1
		print("SWAP FAIL ", n, " ", d)
func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var scene = load("res://scenes/mission.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var loader = scene.get_node("District")
	var runner = scene.get_node("Mission")
	runner.build_world = false
	# M02 is act 1 (Ashfield), M17 act 3 (Neon), M41 act 6 (Crown). The district must follow.
	for pair in [[2, "ashfield"], [17, "neon"], [41, "crown"], [9, "harbor"]]:
		runner.start(pair[0], scene)
		await process_frame
		await process_frame
		_c(loader.district == pair[1], "district_follows_m%02d_%s" % [pair[0], pair[1]], loader.district)
		var rep: Dictionary = loader.report()
		_c(int(rep.get("blocks", 0)) == 4, "m%02d_district_has_4_blocks" % pair[0], str(rep))
		_c(int(rep.get("verts", 0)) > 1000, "m%02d_district_has_geometry" % pair[0], str(rep.get("verts")))
	print("SWAP RESULT ", "PASS" if fails == 0 else "FAIL")
	quit(0 if fails == 0 else 1)
