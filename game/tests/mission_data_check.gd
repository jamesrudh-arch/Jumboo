extends SceneTree

var SavePaths: Node
## Runtime guard on the mission register itself.
##
## Complements the Python generator: the generator proves the file matches V10 at build time, this proves
## the *shipped* file is complete and usable at runtime. It exists because a register that lost a field in
## transit would still be valid JSON, and a mission with an empty objective list would still "load".

const DATA := "res://data/missions.json"
const REQUIRED_FIELDS := [
	"premise", "sequence", "decision", "consequence", "cast_location", "gameplay", "assets",
	"voice_line", "duration_baseline",
]

var _fails := 0


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		print("MDC PASS %s" % name)
	else:
		_fails += 1
		print("MDC FAIL %s %s" % [name, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	if not FileAccess.file_exists(DATA):
		_check(false, "data_file_exists", DATA)
		_finish()
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	_check(parsed != null and typeof(parsed) == TYPE_DICTIONARY, "data_parses")
	if parsed == null:
		_finish()
		return

	var ms: Array = parsed.get("missions", [])
	var il: Array = parsed.get("interludes", [])
	var en: Array = parsed.get("endings", [])

	_check(ms.size() == 48, "48_missions", str(ms.size()))
	_check(il.size() == 6, "6_interludes", str(il.size()))
	_check(en.size() == 4, "4_endings", str(en.size()))

	# numbering must be exactly 1..48 with no gaps or repeats
	var numbers: Array = []
	for m in ms:
		numbers.append(int(m.get("number", -1)))
	var expected: Array = []
	for i in range(1, 49):
		expected.append(i)
	_check(numbers == expected, "numbering_is_1_to_48_ordered")

	# every mission carries every required field, with real text
	var missing := 0
	var short_fields := 0
	for m in ms:
		for f in REQUIRED_FIELDS:
			var v = m.get(f)
			if v == null or String(v).strip_edges() == "":
				missing += 1
				print("   M%02d missing %s" % [int(m.get("number", 0)), f])
			elif String(v).length() < 20:
				short_fields += 1
	_check(missing == 0, "all_fields_populated", "missing=%d" % missing)
	_check(short_fields == 0, "no_placeholder_fields", "short=%d" % short_fields)

	# the narrative spine V10 fixes must be present and correct
	var by_num := {}
	for m in ms:
		by_num[int(m.get("number", 0))] = m
	_check(String(by_num.get(1, {}).get("title", "")) == "The Empty Room", "m01_title")
	_check(String(by_num.get(48, {}).get("title", "")).length() > 0, "m48_present",
		String(by_num.get(48, {}).get("title", "")))
	# betrayal at 38, revelation at 46, finale at 48 (V10 fixed story anchors)
	for anchor in [38, 46, 48]:
		_check(by_num.has(anchor), "anchor_mission_%d" % anchor)

	# the six interludes land after the six district bosses
	var after: Array = []
	for i in il:
		after.append(int(i.get("after_mission", -1)))
	_check(after == [8, 16, 24, 32, 40, 46], "interludes_after_boss_missions", str(after))
	for i in il:
		for f in ["title", "premise", "purpose", "playable_cast", "mechanics",
				"choice_and_consequence"]:
			if String(i.get(f, "")).strip_edges() == "":
				_check(false, "interlude_%s_has_%s" % [String(i.get("id", "?")), f])
				break

	var names: Array = []
	for e in en:
		names.append(String(e.get("name", "")))
	_check(names.has("Clean Hands") and names.has("Iron Hand")
		and names.has("Burn It Down"), "three_public_endings_named", str(names))
	_check(names.size() == 4 and names[3].contains("Debt Paid"), "hidden_ending_named", str(names))
	for e in en:
		_check(String(e.get("body", "")).length() > 40, "ending_%s_has_body" % e.get("name"))

	# the retired world must not have leaked into narrative data
	var raw := FileAccess.get_file_as_string(DATA).to_lower()
	for bad in ["hearthline", "glassward", "violet mile", "low cross", "breakwater",
			"foundry reach"]:
		_check(not raw.contains(bad), "no_retired_name_%s" % bad.replace(" ", "_"))

	_finish()


func _finish() -> void:
	print("MDC RESULT " + ("PASS" if _fails == 0 else "FAIL") + " fails=%d" % _fails)
	quit(0 if _fails == 0 else 1)
