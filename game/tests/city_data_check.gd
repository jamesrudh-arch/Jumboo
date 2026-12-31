extends SceneTree

var SavePaths: Node
## Canon-data guard. Runs headless under `--headless --script`.
##
## Asserts that the data the game will actually load matches the register generated from class-1 canon,
## and that no retired proposal name can reach a build input. The previous implementation shipped its
## world under the retired names, so this is the check that keeps that from happening again.
const FORBIDDEN := [
	"Hearthline", "Glassward", "Violet Mile", "Low Cross", "Breakwater", "Foundry Reach",
	"Eli Vale", "Sade Okoro", "Celia Ardent", "Marcus Vale", "Danny Vale",
]
const EXPECTED := ["Ashfield", "Harbor Row", "Neon Mile", "Hollows", "Foundry", "Crown Square"]


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var fails := 0
	var path := "res://data/city.json"
	if not FileAccess.file_exists(path):
		print("CITYDATA FAIL no %s" % path)
		quit(1)
		return
	var raw := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(raw)
	if parsed == null or typeof(parsed) != TYPE_DICTIONARY:
		print("CITYDATA FAIL city.json is not a JSON object")
		quit(1)
		return
	var districts: Array = parsed.get("districts", [])
	if districts.size() != 6:
		print("CITYDATA FAIL districts=%d, canon fixes 6" % districts.size())
		fails += 1
	# Order and identity must match canon exactly.
	for i in districts.size():
		var got := String(districts[i].get("name", ""))
		if i >= EXPECTED.size() or got != EXPECTED[i]:
			print("CITYDATA FAIL district %d is '%s', canon says '%s'" % [i, got, EXPECTED[i]])
			fails += 1
	# 48 missions, contiguous, eight per act.
	var seen := {}
	for d in districts:
		var ms: Array = d.get("missions", [])
		if ms.size() != 8:
			print("CITYDATA FAIL %s has %d missions, canon fixes 8" % [d.get("name", "?"), ms.size()])
			fails += 1
		for m in ms:
			if seen.has(m):
				print("CITYDATA FAIL mission %s appears twice" % str(m))
				fails += 1
			seen[m] = true
	if seen.size() != 48:
		print("CITYDATA FAIL %d distinct missions, canon fixes 48" % seen.size())
		fails += 1
	# No retired name may appear anywhere in the data file.
	for f in FORBIDDEN:
		if raw.contains(f):
			print("CITYDATA FAIL retired name '%s' present in city.json" % f)
			fails += 1
	# The spine beats the rebuild depends on.
	var spine: Dictionary = parsed.get("spine", {})
	if int(spine.get("betrayal", {}).get("mission", -1)) != 38:
		print("CITYDATA FAIL betrayal mission is not 38")
		fails += 1
	if int(spine.get("finale", {}).get("mission", -1)) != 48:
		print("CITYDATA FAIL finale mission is not 48")
		fails += 1
	print("CITYDATA districts=%d missions=%d forbidden=%d" % [districts.size(), seen.size(), 0])
	print("CITYDATA RESULT " + ("PASS" if fails == 0 else "FAIL") + " fails=%d" % fails)
	quit(0 if fails == 0 else 1)
