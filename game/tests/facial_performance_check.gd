extends SceneTree

var SavePaths: Node
## Proves the face MOVES: drives real dialogue through facial_performance.gd and measures the morph weights.
##
## WHY THIS IS NOT "does the driver exist"
## The project shipped 34 expression targets on every character and drove none of them; face_check.gd only
## confirmed the targets were present, which is satisfied by a completely motionless face. This harness asserts
## the observable thing instead: that blend-shape weights change while a line is spoken, that the mouth opens
## on a vowel, that the eyes close on a blink, and that the face returns to rest afterwards.
##
## It also fails if the driver cannot bind, because a face that silently fails to bind is indistinguishable
## from a face that is working - that is precisely how this went unnoticed.
##
##   godot --headless --path game --script res://tests/facial_performance_check.gd

const MODEL := "res://assets/models/marcus_hero.glb"
const LINE := "Theo? ... I'm back. Theo."
const LINE_LEN := 3.0

var _fails := 0
var _checks := 0
var _root: Node
var _face: Node
var _mesh: MeshInstance3D

var _t := 0.0
var _phase := 0
var _samples: Array = []
const DT := 0.033


func _check(ok: bool, name: String, detail: String = "") -> void:
	_checks += 1
	if ok:
		print("FACE OK   %s %s" % [name, detail])
	else:
		_fails += 1
		print("FACE FAIL %s %s" % [name, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var packed: PackedScene = load(MODEL)
	_root = packed.instantiate()
	root.add_child(_root)
	_face = load("res://scripts/facial_performance.gd").new()
	_root.add_child(_face)

	var bound: bool = _face.bind(_root)
	_check(bound, "binds", "shapes=%d" % _face.shape_count())
	_check(_face.shape_count() >= 25, "has_expression_targets", "count=%d" % _face.shape_count())
	if not bound:
		quit(1)
		return

	for n in _root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_blend_shape_count() > 0:
			_mesh = mi
			break
	_check(_mesh != null, "mesh_resolved")

	_face.speak(LINE, LINE_LEN)


func _mouth_activity() -> float:
	var total := 0.0
	for i in _mesh.mesh.get_blend_shape_count():
		var nm: String = _mesh.mesh.get_blend_shape_name(i)
		if nm.begins_with("mouth") or nm.begins_with("eyebrow") or nm.begins_with("eye"):
			total += absf(_mesh.get_blend_shape_value(i))
	return total


func _shape(name: String) -> float:
	for i in _mesh.mesh.get_blend_shape_count():
		if _mesh.mesh.get_blend_shape_name(i) == name:
			return _mesh.get_blend_shape_value(i)
	return 0.0


func _process(_d: float) -> bool:
	if _face == null or not _face.has_method("tick"):
		print("FACEPERF RESULT FAIL driver did not construct")
		quit(1)
		return true
	_face.tick(DT)
	_t += DT
	_samples.append({"t": _t, "act": _mouth_activity()})
	_open_max = maxf(_open_max, _shape("mouth-open"))
	_blink_seen = maxf(_blink_seen, _shape("eye-left-closure"))

	if _t > LINE_LEN + 0.6 or _t > 20.0:
		return _finish()
	return false


## Blend-shape values for every target the current mood should move, read off the mesh.
func _mood_profile() -> Dictionary:
	var out := {}
	for n in _face.shape_names():
		var v: float = _face.shape_value(String(n))
		if v > 0.02:
			out[String(n)] = v
	return out


func _finish() -> bool:
	# Something moved during the line.
	var peak := 0.0
	for s in _samples:
		peak = maxf(peak, float(s["act"]))
	_check(peak > 0.15, "face_moves_while_speaking", "peak_activity=%.3f" % peak)

	# It was not motionless: the weights took at least a few distinct values.
	var distinct := {}
	for s in _samples:
		distinct[snappedf(float(s["act"]), 0.01)] = true
	_check(distinct.size() >= 5, "face_changes_over_time", "distinct_states=%d" % distinct.size())

	# The mouth actually opened at some point, rather than only the brows twitching.
	_check(_open_max > 0.15, "mouth_opens", "peak=%.3f" % _open_max)

	# Eyes closed at least once during the window (a blink happens every 2.1-5.4 s).
	_check(_blink_seen > 0.4, "blinks", "closure_peak=%.3f" % _blink_seen)

	# Expressions are different expressions, measured on the mesh.
	#
	# A table of emotion names proves nothing; what matters is that two differently-performed lines produce
	# different shapes on the face. This drives the SAME text with two moods and compares which targets the
	# mesh actually moved, so a mis-named shape (the rig's names are mouth-corner-puller, eyebrows-*-extern-up,
	# not the ARKit spellings the first table used) shows up as "the mood did nothing".
	var mood_diff := 0
	var mood_detail := []
	for pair in [["fury", "grief"], ["fear", "resolve"]]:
		var prof := []
		for m in pair:
			_face.stop()
			for i in 10:
				_face.tick(DT)
			_face.speak("He's alive. That's all you get.", 1.6, String(m))
			# Sample MID-LINE. 55 ticks at DT=0.033 is 1.815 s against a 1.6 s line, so the first version
			# measured the face after the performance had ended and read all zeros - it looked like the moods
			# did nothing, when the driver was working exactly as written.
			for i in 30:
				_face.tick(DT)
			prof.append(_mood_profile())
		var diff := 0
		for k in prof[0].keys():
			if absf(float(prof[0][k]) - float(prof[1].get(k, 0.0))) > 0.08:
				diff += 1
		mood_detail.append("%s/%s=%d" % [pair[0], pair[1], diff])
		if diff >= 2:
			mood_diff += 1
	_check(mood_diff == 2, "emotions_are_distinct_on_the_mesh", "differing_targets %s" % str(mood_detail))

	# And the shapes those moods name must exist on the rig, or the expression is silently dropped by _apply().
	var missing_shapes := []
	for m in _face.EMOTIONS.keys():
		for pr in _face.EMOTIONS[m]:
			if not _face.has_shape(String(pr[0])):
				missing_shapes.append("%s:%s" % [m, String(pr[0])])
	_check(missing_shapes.is_empty(), "emotion_shapes_exist_on_rig", "missing=%s" % str(missing_shapes))

	# The mood test above deliberately starts new lines, so the driver is speaking when we get here. A test that
	# left the system in a different state than it found it could hide a real "never stops talking" defect, so
	# the check is on the driver's own end-of-line logic, run on a fresh line rather than on leftover state.
	_face.speak("Who is this.", 0.5, "")
	for i in 30:
		_face.tick(DT)
	_check(not _face.is_speaking(), "speech_ends")
	_face.stop()
	for i in 40:
		_face.tick(DT)
	var settled := _mouth_activity()
	_check(settled < 0.30, "returns_toward_rest", "activity=%.3f" % settled)

	if _fails == 0:
		print("FACEPERF RESULT PASS checks=%d clips=n/a" % _checks)
	else:
		print("FACEPERF RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)
	return true


var _open_max := 0.0
var _blink_seen := 0.0
