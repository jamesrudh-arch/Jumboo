extends RefCounted
## Compiles a V10 mission into playable, placed world beats.
##
## V10 is the authority for what each mission contains: `sequence` holds the ordered objectives,
## `decision` the one branching choice, `assets` the furniture the mission needs. M01 was hand-authored
## because it is the tutorial; doing that 47 more times would be 47 places for the specification and the
## implementation to drift apart, and would leave M02-M48 as data that no player can actually enter.
##
## So this compiler reads the authored text and derives the plan:
##   * each objective becomes one beat, typed by the archetype of its leading verb
##     (data/objective_verbs.json - six implementable verbs back all 78 authored ones)
##   * beats are placed on a legible route through the district, spaced by walking distance
##   * a beat that needs a hostile presence gets one, scaled by its act rather than capped
##   * the decision is a beat of its own and carries the mission's authored choice
## The plan is pure data with no node references, so it can be asserted on before anything is built, and
## every field a beat carries can be checked back against missions.json.

const VERB_PATH := "res://data/objective_verbs.json"
const MISSION_PATH := "res://data/missions.json"

## Spacing between consecutive beats. Wide enough that the player crosses the district, which is what
## makes traversal and hostile patrols mean anything.
const BEAT_SPACING := 7.5
const LANE_SPREAD := 3.2
## Hostiles per hostile beat. There is no cap: it scales with act, because a Crown Square squad is not an
## Ashfield squad. The number is derived, not arbitrary.
const SQUAD_BASE := 2

var _verbs: Dictionary = {}
var _missions: Array = []
var _loaded := false


func ensure_loaded() -> bool:
	if _loaded:
		return not _missions.is_empty()
	_loaded = true
	if not FileAccess.file_exists(VERB_PATH) or not FileAccess.file_exists(MISSION_PATH):
		push_error("MissionPlan: missing data file")
		return false
	var v = JSON.parse_string(FileAccess.get_file_as_string(VERB_PATH))
	if v == null or typeof(v) != TYPE_DICTIONARY:
		push_error("MissionPlan: objective_verbs.json is not an object")
		return false
	_verbs = v.get("verbs", {})
	var m = JSON.parse_string(FileAccess.get_file_as_string(MISSION_PATH))
	if m == null or typeof(m) != TYPE_DICTIONARY:
		push_error("MissionPlan: missions.json is not an object")
		return false
	_missions = m.get("missions", [])
	return not _missions.is_empty()


func load_error() -> String:
	if _missions.is_empty():
		return "missions.json did not parse into 48 missions"
	if _verbs.is_empty():
		return "objective_verbs.json has no verbs table"
	return ""


func mission(number: int) -> Dictionary:
	ensure_loaded()
	if number < 1 or number > _missions.size():
		return {}
	return _missions[number - 1]


## Act 1-6. Every mission belongs to exactly one act; the last eight are act 6.
func act_of(number: int) -> int:
	return clampi((number - 1) / 8 + 1, 1, 6)


func district_of(number: int) -> String:
	var slugs := ["ashfield", "harbor", "neon", "hollows", "foundry", "crown"]
	return slugs[act_of(number) - 1]


## Splits V10's authored `sequence` into its ordered objectives, exactly as authored.
func objective_texts(number: int) -> Array:
	var m := mission(number)
	if m.is_empty():
		return []
	var out: Array = []
	for part in String(m.get("sequence", "")).split(";"):
		var t := part.strip_edges()
		if t.ends_with("."):
			t = t.substr(0, t.length() - 1)
		if t != "":
			out.append(t)
	return out


## The archetype a single authored objective is realised as. Unknown verbs fall back to `investigate`
## rather than silently producing a beat the player cannot resolve.
func archetype_of(text: String) -> String:
	var words := text.strip_edges().to_lower().split(" ", false)
	if words.is_empty():
		return "investigate"
	return String(_verbs.get(words[0], "investigate"))


func verb_of(text: String) -> String:
	var words := text.strip_edges().to_lower().split(" ", false)
	return "" if words.is_empty() else String(words[0])


## Compiles one mission into an ordered plan.
##
## Returned dictionary:
##   number, title, act, district, objectives: Array[Dictionary], decision: Dictionary, boss: bool
## Each objective beat:
##   index, text, verb, kind, position (Vector3), requires_hostiles (bool), hostiles (int),
##   decision (bool), evidence (String) - empty unless the beat records evidence
## Decide where a beat sits. Beats walk a gentle arc away from the district origin so that consecutive
## objectives are separated by real ground, and alternate lanes so the route is not a straight line the
## player can run down without looking.
func beat_position(index: int) -> Vector3:
	var lane := 1.0 if index % 2 == 0 else -1.0
	return Vector3(sin(index * 0.7) * 11.0, 0.0, -float(index) * BEAT_SPACING + 6.0) \
		+ Vector3(lane * LANE_SPREAD, 0.0, 0.0)


func compile(number: int) -> Dictionary:
	ensure_loaded()
	var m := mission(number)
	if m.is_empty():
		return {}
	var texts := objective_texts(number)
	var act := act_of(number)
	var plan := {
		"number": number,
		"title": String(m.get("title", "")),
		"act": act,
		"district": district_of(number),
		"boss": number in [8, 16, 24, 32, 40, 48],
		"objectives": [],
		"decision": {},
	}
	for i in texts.size():
		var text := String(texts[i])
		var kind := archetype_of(text)
		var beat := {
			"index": i,
			"text": text,
			"verb": verb_of(text),
			"kind": kind,
			"position": beat_position(i),
			"requires_hostiles": kind == "combat",
			"hostiles": 0,
			"decision": false,
			"evidence": "",
		}
		if kind == "combat":
			# Act-scaled, uncapped. A boss mission ends on its boss, so the final hostile beat is the boss.
			var n := SQUAD_BASE + act
			if plan["boss"] and i == texts.size() - 1:
				n = SQUAD_BASE + act * 2
			beat["hostiles"] = n
		elif kind == "acquire":
			# Evidence ids are stable and derived from the mission and objective, so the evidence chain
			# can be audited back to the exact authored clause that produced it.
			beat["evidence"] = "m%02d_o%d" % [number, i + 1]
		plan["objectives"].append(beat)

	# V10 gives every mission exactly one decision. It is placed after the objectives so it is the point
	# where the mission's course is set, not a question asked before the player has any information.
	plan["decision"] = {
		"index": texts.size(),
		"prompt": String(m.get("decision", "")),
		"consequence": String(m.get("consequence", "")),
		"position": beat_position(texts.size()),
	}
	return plan


## All beats a player must resolve to close the mission: objectives plus the decision.
func beat_count(plan: Dictionary) -> int:
	return int(plan.get("objectives", []).size()) + (1 if not plan.get("decision", {}).is_empty() else 0)


## Total hostiles a mission places. Used by the tour check to assert squads exist and scale with act.
func hostile_count(plan: Dictionary) -> int:
	var n := 0
	for b in plan.get("objectives", []):
		n += int(b.get("hostiles", 0))
	return n


## The evidence ids a mission's acquire beats record, in order.
func evidence_ids(plan: Dictionary) -> Array:
	var out: Array = []
	for b in plan.get("objectives", []):
		if String(b.get("evidence", "")) != "":
			out.append(String(b["evidence"]))
	return out


## Counts of each archetype in a plan, for the coverage report.
func kind_counts(plan: Dictionary) -> Dictionary:
	var d := {}
	for b in plan.get("objectives", []):
		var k := String(b.get("kind", ""))
		d[k] = int(d.get(k, 0)) + 1
	return d
