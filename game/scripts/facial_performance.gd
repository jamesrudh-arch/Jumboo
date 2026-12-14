extends Node
## Drives facial performance from dialogue, using the expression morph targets the characters already ship.
##
## WHY THIS EXISTS
## Every character GLB carries 34 FACS-derived blend shapes - eye closure, eyebrow raise/lower, and a full set
## of mouth shapes - and until now NOTHING drove them. `face_check.gd` only verified that the targets exist.
## A cast that speaks with a completely motionless face is not performing, and the opening has 11 dialogue
## cues with known durations and text.
##
## HOW IT DECIDES WHAT THE FACE DOES
## The cues carry text, so the mouth shapes are derived from the PHONEMES of the actual line rather than from a
## generic open/close loop. Vowels map to the available mouth targets; consonants add compression and
## closure. That keeps the mouth roughly in sync with what is being said without shipping a lip-sync asset.
##
## Because the project has no recorded voice track, timing comes from the cue duration and the character count
## of the line: a 41-character line over 3.0 s speaks faster than a 12-character line over the same time. That
## is a real approximation, and it is stated here rather than implied to be true lip-sync.
##
## BLEND SHAPE NAME MAPPING
## The GLBs use MPFB's own names (`mouth-open`, `eyebrows-left-up`, ...). Godot exposes them with the `-`
## replaced, so lookup normalises both sides instead of assuming one spelling - a name mismatch would leave the
## face silently frozen, which is the exact failure this script exists to end.

## Vowel -> (target, weight). Values are deliberately modest: MPFB mouth shapes at full weight read as a shout.
const VOWELS := {
	"a": [["mouth-open", 0.42], ["mouth-parling", 0.20]],
	"e": [["mouth-open", 0.26], ["mouth-eversion", 0.22]],
	"i": [["mouth-open", 0.16], ["mouth-upward-retraction", 0.26]],
	"o": [["mouth-open", 0.34], ["mouth-protusion", 0.30]],
	"u": [["mouth-open", 0.20], ["mouth-pursing", 0.34]],
	"y": [["mouth-open", 0.18], ["mouth-upward-retraction", 0.20]],
}
## Consonant classes that visibly close or compress the mouth.
const CLOSURES := ["m", "b", "p"]
const COMPRESSORS := ["f", "v", "s", "z", "th", "sh", "ch"]

const ATTACK := 0.055      ## seconds to reach a shape
const RELEASE := 0.075     ## seconds to fall back toward rest
## Per-line performances, as (blend-shape, weight) pairs, named against the rig's ACTUAL 34 targets.
##
## The first table was written in ARKit spellings (eye-left-wide, mouth-stretch-left) which the rig does not
## carry, so every pair would have been dropped by _apply() and the film would have played all five moods with
## the same face. grief = inner brows up, corners down; fear = eyes wide, outer brows up; fury = brows down,
## nostrils flared, lips pressed; resolve = jaw set; flat = barely-held composure.
var EMOTIONS: Dictionary = _moods()


## Built in code, not as a const literal: a multi-line const Dictionary containing Arrays does not parse in
## GDScript 4 ("Expected closing ) after grouping expression"), and the failure is reported against the file
## rather than the construct, so it reads as a mystery until you bisect to it.
static func _moods() -> Dictionary:
	return {
		"grief": [["eyebrows-left-inner-up", 0.72], ["eyebrows-right-inner-up", 0.72],
		          ["mouth-depression", 0.40], ["mouth-depression-retraction", 0.34],
		          ["eye-left-slit", 0.30], ["eye-right-slit", 0.30]],
		"fear": [["eye-left-opened-up", 0.62], ["eye-right-opened-up", 0.62],
		         ["eyebrows-left-extern-up", 0.58], ["eyebrows-right-extern-up", 0.58],
		         ["mouth-part-later", 0.24]],
		"fury": [["eyebrows-left-down", 0.66], ["eyebrows-right-down", 0.66],
		         ["nose-left-dilatation", 0.40], ["nose-right-dilatation", 0.40],
		         ["mouth-compression", 0.42], ["neck-platysma", 0.22]],
		"resolve": [["mouth-compression", 0.30], ["mouth-retraction", 0.26],
		            ["eyebrows-left-down", 0.26], ["eyebrows-right-down", 0.26]],
		"flat": [["mouth-compression", 0.22], ["eyebrows-left-inner-up", 0.14],
		         ["eyebrows-right-inner-up", 0.14]],
	}

const BLINK_MIN := 2.1     ## seconds between blinks (lower bound)
const BLINK_MAX := 5.4

var _mesh: MeshInstance3D
var _shapes: Dictionary = {}      ## normalised name -> real index
var _targets: Array = []          ## [normalised name, weight] for the current frame
var _speaking := false
var _cue_len := 0.0
var _cue_chars := 0
var _cue_t := 0.0
var _blink_t := 0.0
var _next_blink := 0.0
var _rng := RandomNumberGenerator.new()
var _weights: Dictionary = {}
var _text := ""                   ## the line being spoken, for character-class lookup
var _emotion := ""                ## which performance the current line is played with


func _ready() -> void:
	_rng.seed = 0x5EED
	_next_blink = _rng.randf_range(BLINK_MIN, BLINK_MAX)
	# The owner of this node drives it through tick(), so the engine must not also call it.
	set_process(false)


## Bind to the mesh that carries the expression targets. Returns false when the model has none, so the caller
## can report an unperforming face instead of a silently frozen one.
func bind(root: Node) -> bool:
	var best: MeshInstance3D = null
	var best_count := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var count: int = mi.mesh.get_blend_shape_count()
		if count > best_count:
			best_count = count
			best = mi
	if best == null or best_count == 0:
		return false
	_mesh = best
	_shapes.clear()
	for i in best_count:
		var raw: String = best.mesh.get_blend_shape_name(i)
		_shapes[_norm(raw)] = i
	return true


static func _norm(n: String) -> String:
	## Normalise a blend shape name for comparison: lowercase, and treat '-', '_' and spaces alike.
	##
	## The GLB names arrive as `mouth-open`; the tables above are written the same way. Normalising ONE side
	## (the harness) and not the other meant every lookup missed: `_shapes.has("mouth-open")` was false because
	## the dictionary was keyed on `mouthopen`, so weights were computed, reported by activity() as non-zero, and
	## never written to a single target. Normalise both sides, always, through this one function.
	return n.to_lower().replace("-", "").replace("_", "").replace(" ", "")


func bound_mesh_name() -> String:
	## Which mesh the driver actually bound to. Exposed because a driver attached to the wrong node in the same
	## tree writes weights that no test and no viewer will ever see, and that failure is silent.
	return _mesh.name if _mesh != null else ""


## Mouth opening right now. Distinct from activity(): blinks are activity too, so a face that only ever blinks
## scores non-zero on activity and can satisfy a naive "is it moving" test while never speaking a word.
func mouth_open() -> float:
	if _mesh == null or not _shapes.has(_norm("mouth-open")):
		return 0.0
	return _mesh.get_blend_shape_value(int(_shapes[_norm("mouth-open")]))


## Which performance the current line is being played with, and the set of them. Exposed so a gate can prove
## the film's lines are not all the same face rather than trusting that the table is populated.
func emotion() -> String:
	return _emotion


func shape_count() -> int:
	return _shapes.size()


## Every shape name the bound mesh carries, and the live value of one. A gate that wants to know whether an
## expression reached the face has to read the mesh, not the intent.
func shape_names() -> Array:
	return _shapes.keys()


func has_shape(name: String) -> bool:
	return _shapes.has(_norm(name))


func shape_value(name: String) -> float:
	if _mesh == null or not _shapes.has(_norm(name)):
		return 0.0
	return _mesh.get_blend_shape_value(int(_shapes[_norm(name)]))


## Begin a line. `text` is the actual dialogue, used to derive mouth shapes and speaking rate. `emotion` is the
## performance the line is played with, not a decoration: without it every line in the film carries the same
## face, which reads as a puppet mouthing words rather than a person saying them.
func speak(text: String, duration: float, emotion: String = "") -> void:
	_text = text
	_speaking = true
	_cue_t = 0.0
	_cue_len = maxf(duration, 0.1)
	_cue_chars = maxi(text.length(), 1)
	_emotion = emotion if EMOTIONS.has(emotion) else ""


func stop() -> void:
	_speaking = false


## Public, deliberately NOT named `_process`.
##
## Naming it `_process` made the driver fight the engine: Godot calls `_process` itself every frame, the
## harness also called it directly, and the two runs interleaved so weights were computed twice per frame from
## a half-updated state. The measurement read 0.000 on every target while the driver looked correct. `tick()` is
## explicit about who advances it, and the node opts out of engine-driven processing.
func tick(delta: float) -> void:
	if _mesh == null:
		return

	# Blink on a jittered timer. Not tied to speech, because people blink while listening too.
	_blink_t += delta
	if _blink_t >= _next_blink:
		_blink_t = 0.0
		_next_blink = _rng.randf_range(BLINK_MIN, BLINK_MAX)

	var want: Dictionary = {}

	if _speaking:
		_cue_t += delta
		# Character budget for the current instant: mouth movement tracks the line, not the wall clock, so a
		# longer line produces more shapes in the same window.
		var frac := clampf(_cue_t / _cue_len, 0.0, 1.0)
		var idx := int(frac * float(_cue_chars))
		var ch := _char_at(idx)

		if VOWELS.has(ch):
			for pair in VOWELS[ch]:
				var key: String = _norm(pair[0])
				want[key] = maxf(want.get(key, 0.0), float(pair[1]))
		elif ch in CLOSURES:
			want[_norm("mouth-compression")] = 0.46
		elif ch in COMPRESSORS:
			want[_norm("mouth-compression")] = 0.30
			want[_norm("mouth-depression")] = 0.16
		elif ch != " ":
			want[_norm("mouth-open")] = 0.10

		# Speaking is not only mouth: brows and a small nose compression keep the upper face alive, and a
		# speaker who only moves their jaw reads as a puppet.
		want[_norm("eyebrows-left-inner-up")] = 0.10 + 0.05 * sin(_cue_t * 2.6)
		want[_norm("eyebrows-right-inner-up")] = 0.10 + 0.05 * sin(_cue_t * 2.6 + 0.4)
		want[_norm("nose-compression")] = 0.05

		# The performance for THIS line, layered over the viseme. Grief closes the inner brows and pulls the
		# mouth corners down; fear opens the eyes wide and lifts the outer brow; fury drops the brows inward and
		# flares the nostrils. Each is a slow envelope across the line so the expression arrives and leaves
		# rather than switching on at the first frame and off at the last.
		if _emotion != "":
			var env := clampf(_cue_t / maxf(_cue_len * 0.22, 0.05), 0.0, 1.0)
			if _cue_t > _cue_len * 0.82:
				env *= clampf((_cue_len - _cue_t) / maxf(_cue_len * 0.18, 0.05), 0.0, 1.0)
			for pair in EMOTIONS[_emotion]:
				var k2 := _norm(String(pair[0]))
				want[k2] = maxf(float(want.get(k2, 0.0)), float(pair[1]) * env)

		if _cue_t >= _cue_len:
			_speaking = false
	elif _weights.size() > 0:
		# Listening: a slow breath of brow movement so the face is not stone.
		want[_norm("eyebrows-left-up")] = 0.05 + 0.03 * sin(Time.get_ticks_msec() * 0.0009)
		want[_norm("eyebrows-right-up")] = 0.05 + 0.03 * sin(Time.get_ticks_msec() * 0.0009 + 0.7)

	# Blink: closure target always present so the eyes have a lid to close.
	var blink := 0.0
	if _blink_t < 0.09:
		blink = 1.0 - absf(_blink_t / 0.045 - 1.0)   # 0 -> 1 -> 0 over 90 ms
	want[_norm("eye-left-closure")] = blink
	want[_norm("eye-right-closure")] = blink

	# Smooth toward the requested weights so shapes do not snap between frames.
	var k := clampf(delta / (ATTACK if want.size() > 0 else RELEASE), 0.0, 1.0)
	var names := {}
	for n in _weights.keys():
		names[n] = true
	for n in want.keys():
		names[_norm(n)] = true
	_weights.clear()
	for n in names.keys():
		var idx: int = int(_shapes.get(n, -1))
		var cur := _mesh.get_blend_shape_value(idx) if idx >= 0 else 0.0
		var goal := float(want.get(n, 0.0))
		_weights[n] = lerpf(cur, goal, k)

	_apply()


func _char_at(idx: int) -> String:
	# Walk the cue text by index without storing it: the class only needs the character class at this instant.
	if _text.is_empty():
		return " "
	var i := idx % _text.length()
	return _text.substr(i, 1).to_lower()



func _apply() -> void:
	for n in _weights.keys():
		if not _shapes.has(n):
			continue
		_mesh.set_blend_shape_value(int(_shapes[n]), clampf(float(_weights[n]), 0.0, 1.0))


## Total mouth activity, for a test to assert the face is actually moving rather than assuming it.
func activity() -> float:
	var total := 0.0
	for n in _weights.keys():
		var nm: String = n as String
		if nm.begins_with("mouth") or nm.begins_with("eyebrow"):
			total += absf(float(_weights[n]))
	return total


func is_speaking() -> bool:
	return _speaking
