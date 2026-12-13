extends Node3D
## THE OPENING. Marcus comes home, finds the room stripped, and the phone rings.
##
## This is the intro - not a title card. It plays in the real M01 interior (m01_room_intro.glb) with real
## lighting, a moving camera, Marcus present and animated, and the actual first phone call of the campaign.
##
## Story, from V10 and the M01 dossier:
##   Marcus returns to the warehouse home he shared with Theo. The room is stripped, the window forced, a
##   phone still charging. A call from an unknown number confirms Theo is alive - and the caller knows
##   details no outsider should know.
##
## Craft decisions that matter:
##   * Shots are framed on object relationships, not on a turntable. The camera finds the forced latch, the
##     bare mattress, the phone. It never circles for the sake of motion.
##   * Marcus is in frame for most of it and is doing something specific in each shot: entering, stopping,
##     turning, picking up the phone. Standing idle in the middle of a shot is what makes a cinematic read as
##     a placeholder.
##   * Dialogue has pauses, an interruption and a withheld answer. The caller is never named on screen.
##   * Skip is explicit and distinct from advance. Subtitles are data, not string literals.
##
## The first pass of this file was going to animate dialogue in GDScript timers. That would have been a
## mistake: headless frames are ~6.9 ms, so every beat would land in the wrong place. All timing hangs off a
## single accumulated clock in `advance()`, which is also what lets captures be exact and reproducible.

signal cue(index: int, speaker: String, line: String)

## Facial performance. Every character GLB ships 34 expression morph targets and, until this existed, nothing
## drove them: Marcus spoke eleven lines with a completely motionless face. The driver derives mouth shapes from
## the phonemes of the actual cue text and blinks on its own clock, so the face is alive while listening too.
const FacialPerformance = preload("res://scripts/facial_performance.gd")

## Audio. The opening ran as a silent film: no ambience, no bed, no rings, and no voice for eleven captions.
const AudioDirector = preload("res://scripts/audio_director.gd")
signal request_restart
signal finished

const ROOM := "res://assets/models/m01_room_intro.glb"
const YARD := "res://assets/models/m01_yard_intro.glb"
const MARCUS := "res://assets/models/marcus_hero.glb"

## Every cue: t = start second, dur = how long it holds, speaker, line, and the shot it belongs to.
## A shot change is authored as `shot`, so dialogue and camera cannot drift apart.
const CUES := [
	{"t": 0.0, "dur": 0.0, "shot": "establish", "speaker": "", "line": ""},
	{"t": 2.6, "dur": 3.0, "shot": "door", "speaker": "MARCUS",
	 "line": "Theo? ... I'm back. Theo."},
	{"t": 6.2, "dur": 3.2, "shot": "room", "speaker": "MARCUS",
	 "line": "They didn't take his things. They took the time he had left."},
	{"t": 10.0, "dur": 2.6, "shot": "window", "speaker": "MARCUS",
	 "line": "Latch is torn off from the outside. Nobody came in through the door."},
	{"t": 13.2, "dur": 0.9, "shot": "phone", "speaker": "", "line": ""},
	{"t": 14.1, "dur": 3.4, "shot": "phone", "speaker": "MARCUS",
	 "line": "Still charging. He'd have taken it. He wouldn't have left it."},
	{"t": 17.9, "dur": 0.3, "shot": "phone", "speaker": "", "line": ""},        # the ring
	{"t": 18.6, "dur": 3.6, "shot": "phone_low", "speaker": "UNKNOWN CALLER",
	 "line": "You're standing in his room. Put your hand on the window frame."},
	{"t": 22.6, "dur": 2.2, "shot": "phone_low", "speaker": "MARCUS",
	 "line": "Who is this."},
	{"t": 25.2, "dur": 4.4, "shot": "marcus", "speaker": "UNKNOWN CALLER",
	 "line": "Someone who knows what he was doing at two this morning. He's alive. That's all you get."},
	{"t": 30.0, "dur": 3.0, "shot": "marcus", "speaker": "MARCUS",
	 "line": "Then you'll want something from me. Say what it is."},
	{"t": 33.4, "dur": 3.6, "shot": "window_out", "speaker": "UNKNOWN CALLER",
	 "line": "Look at the gate. Count the prints. One set in. None out."},
	{"t": 37.4, "dur": 2.8, "shot": "window_out", "speaker": "MARCUS",
	 "line": "You were in the yard."},
	{"t": 40.6, "dur": 3.2, "shot": "marcus", "speaker": "UNKNOWN CALLER",
	 "line": "I was in the yard. Now bring me the Blue Ledger, or he stops being alive."},
	{"t": 44.2, "dur": 2.4, "shot": "marcus", "speaker": "", "line": ""},
	{"t": 46.6, "dur": 0.0, "shot": "end", "speaker": "", "line": ""},
]

## Shots are authored in BLENDER coordinates, because that is the space the room was modelled in and the
## only space where the numbers can be checked against the set.
##
## The conversion matters and was wrong at first. glTF export maps Blender (x, y, z) to (x, z, -y): the room's
## north wall at Blender y=+3 arrives at Godot z=-3. Writing the shots directly in Godot coordinates put every
## camera on the opposite side of the room from the prop it was meant to be looking at, so the phone shot
## photographed a blank wall. `_bl()` is now the single place that conversion happens.
static func _bl(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, z, -y)


var SHOTS := {}


## Built at runtime rather than declared const: GDScript will not accept a function call inside a constant
## expression, and duplicating the conversion by hand is how the shots got mirrored in the first place.
func _build_shots() -> Dictionary:
	var d := {
	# From outside the open doorway, looking in. The room reads dark; the hallway is behind the camera.
	"establish": {"from": _bl(-5.4, -0.30, 1.98), "to": _bl(-4.3, -0.10, 1.78),
	              "look_from": _bl(-2.30, 0.30, 1.32), "look_to": _bl(-1.60, 0.55, 1.22), "fov": 48.0},
	# Inside now, behind Marcus as he comes through the door.
	"door": {"from": _bl(-1.05, -1.30, 1.64), "to": _bl(-1.25, -1.05, 1.60),
	         "look_from": _bl(-2.62, 0.05, 1.34), "look_to": _bl(-2.55, 0.35, 1.38), "fov": 54.0},
	# Wide on the stripped room: bare mattress, drawers out, clothes on the floor.
	"room": {"from": _bl(1.75, -1.95, 1.96), "to": _bl(1.35, -1.62, 1.86),
	         "look_from": _bl(-1.70, 1.30, 0.86), "look_to": _bl(-1.80, 1.10, 0.62), "fov": 46.0},
	# The forced window: latch torn, pane cracked.
	"window": {"from": _bl(0.95, 0.85, 1.70), "to": _bl(1.55, 0.55, 1.64),
	           "look_from": _bl(2.94, 0.18, 1.30), "look_to": _bl(2.95, 0.30, 1.26), "fov": 38.0},
	# Over Marcus's shoulder onto the phone on the dresser.
	"phone": {"from": _bl(1.92, 1.30, 1.38), "to": _bl(1.72, 1.33, 1.36),
	          "look_from": _bl(0.62, 2.62, 1.055), "look_to": _bl(0.62, 2.62, 1.048), "fov": 46.0},
	# Low on the ringing phone, dresser edge across the frame.
	"phone_low": {"from": _bl(1.42, 1.52, 1.22), "to": _bl(1.34, 1.58, 1.19),
	              "look_from": _bl(0.60, 2.62, 1.04), "look_to": _bl(0.62, 2.62, 1.05), "fov": 40.0},
	# Medium on Marcus, three-quarter, room behind him.
	"marcus": {"from": _bl(2.05, -1.55, 1.56), "to": _bl(1.92, -1.42, 1.54),
	           "look_from": _bl(0.75, -1.02, 1.05), "look_to": _bl(0.74, -1.00, 1.02), "fov": 44.0},
	# Out through the window at the yard: gate, footprints, one set in.
	"window_out": {"from": _bl(2.10, 0.30, 1.54), "to": _bl(2.22, 0.26, 1.52),
	               "look_from": _bl(3.60, 2.30, 0.95), "look_to": _bl(3.70, 2.60, 0.88), "fov": 52.0},
	# The last beat: Marcus alone in the stripped room, phone in hand.
	"end": {"from": _bl(2.90, 1.15, 1.60), "to": _bl(2.60, 1.05, 1.58),
	        "look_from": _bl(0.40, 1.05, 1.15), "look_to": _bl(0.35, 1.00, 1.12), "fov": 44.0},
	}
	return d

const SHOT_ORDER := ["establish", "door", "room", "window", "phone", "phone_low",
                     "marcus", "window_out", "end"]

## Where the opening hands off when it ends: the first playable mission, in the real district.
## This constant is the contract the title -> cinematic -> gameplay chain rests on. It is asserted by
## opening_check.gd, which previously "verified" the handoff by checking that the opening scene ITSELF
## existed - a tautology that passed while nothing linked the cinematic to gameplay at all.
const NEXT_SCENE := "res://scenes/ashfield.tscn"

## Set false by tests and by any caller that wants to drive the clock by hand without leaving the scene.
@export var auto_advance := true

@onready var camera: Camera3D = $Camera
@onready var set_root: Node3D = $Set
@onready var marcus_root: Node3D = $Marcus

var _face: Node
var _face_bound := false
var _audio: Node
@onready var bulb: SpotLight3D = $BulbLight
@onready var window_light: SpotLight3D = $WindowLight
@onready var fill: OmniLight3D = $Fill
@onready var subtitles: CanvasLayer = $Subtitles
@onready var ring_light: OmniLight3D = $PhoneRingLight

var clock := 0.0
var running := false
var skipped := false
var manual_clock := false
var shot := ""
var _cue_shown := -1
var _marcus: Node3D
var _anim: AnimationPlayer
var _shot_start := 0.0


func _ready() -> void:
	add_to_group("opening_cinematic")
	SHOTS = _build_shots()
	_load_set()
	_load_marcus()
	_bind_audio()
	_apply_shot("establish", 0.0)
	running = true
	if subtitles and subtitles.has_method("set_hint"):
		subtitles.set_hint("Hold X to skip")
	# Bind at ready, not at start: the face must be live even if the sequence is driven via advance() directly.
	_bind_face()



func _process(delta: float) -> void:
	if manual_clock or not running:
		return
	advance(delta)


## Advance the face by the same delta the cinematic advanced. Kept inside the master clock so headless frames
## that are not 1/60 s still drive the face at the right rate.
## The mix. One director for the whole sequence; bound at ready so the bed and the room start with the film.
func _bind_audio() -> void:
	if _audio != null:
		return
	_audio = AudioDirector.new()
	_audio.name = "Audio"
	add_child(_audio)
	if _audio.has_method("_ready"):
		_audio._ready()
	if _audio.has_method("drive_externally"):
		_audio.drive_externally()
	if _audio.has_method("start_bed"):
		_audio.start_bed()


func audio_bound() -> bool:
	return _audio != null


func _drive_face(dt: float) -> void:
	if _audio != null and _audio.has_method("tick"):
		_audio.tick(dt)
	if not _face_bound:
		return
	if _face != null and _face.has_method("tick"):
		_face.tick(dt)


## The one clock. Everything - camera, dialogue, ring, lights - is a pure function of this number.
## Separate from _process for the same reason the vehicle test needed it: headless frames are not 1/60 s.
func advance(dt: float) -> void:
	if not running or dt <= 0.0:
		return
	_drive_face(dt)
	clock += dt
	_apply_shot(_shot_at(clock), clock)
	_fire_cues(clock)
	_drive_lighting(clock)
	_drive_animation(clock)
	if clock >= 46.6:
		_finish()


func skip() -> void:
	if skipped:
		return
	skipped = true
	clock = 46.6
	_finish()


func _finish() -> void:
	if not running:
		return
	running = false
	if subtitles:
		subtitles.clear_cue()
		if subtitles.has_method("set_hint"):
			subtitles.set_hint("")
	print("INTRO RESULT finished at t=%.1f skipped=%s" % [clock, skipped])
	emit_signal("finished")
	if auto_advance:
		_go_to_gameplay()


## The end of the cinematic is the start of the game, not the end of the scene. Without this the opening ran
## to completion and then sat on a dead frame - the player never reached Mission 01.
func _go_to_gameplay() -> void:
	if not ResourceLoader.exists(NEXT_SCENE):
		push_warning("Opening: gameplay scene missing: " + NEXT_SCENE)
		return
	print("INTRO handoff -> ", NEXT_SCENE)
	get_tree().change_scene_to_file.call_deferred(NEXT_SCENE)


func _shot_at(t: float) -> String:
	var name := "establish"
	for c in CUES:
		if float(c["t"]) <= t:
			name = String(c["shot"])
		else:
			break
	return name


func _fire_cues(t: float) -> void:
	for i in CUES.size():
		var c: Dictionary = CUES[i]
		var start := float(c["t"])
		var line := String(c["line"])
		if t >= start and t < start + maxf(float(c["dur"]), 0.4) and line != "" and _cue_shown != i:
			_cue_shown = i
			if subtitles:
				subtitles.show_cue(String(c["speaker"]), line)
			emit_signal("cue", i, String(c["speaker"]), line)
			# Only Marcus is on screen and only Marcus has a visible mouth, so only his lines move it. Driving
			# the caller's lines onto Marcus's face would look like a badly dubbed film.
			if String(c["speaker"]) == "MARCUS" and _face != null:
				_face.speak(line, maxf(float(c["dur"]), 0.4))
			if _audio != null:
				_audio.speak_voice(line, maxf(float(c["dur"]), 0.4), String(c["speaker"]))
				# The phone beats are the only story events the audience cannot see happen, so they are the
				# ones that most need a sound.
				if String(c["shot"]) == "phone" and String(c["speaker"]) == "MARCUS":
					_audio.play("ring")
			# During a call, Marcus reacts: he is not standing still while a stranger talks about his brother.
			if String(c["speaker"]) == "UNKNOWN CALLER":
				_react_marcus()
		elif _cue_shown == i and t >= start + maxf(float(c["dur"]), 0.4):
			if subtitles:
				subtitles.clear_cue()


func _apply_shot(name: String, t: float) -> void:
	if SHOTS.is_empty():
		SHOTS = _build_shots()
	if name == "" or not SHOTS.has(name):
		return
	if name != shot:
		shot = name
		_shot_start = t
		_on_shot_change(name)
	var s: Dictionary = SHOTS[name]
	# Local progress inside the shot, so each shot has its own slow move regardless of global clock.
	var span := 1.0
	var idx := SHOT_ORDER.find(name)
	if idx >= 0 and idx + 1 < SHOT_ORDER.size():
		for c in CUES:
			if String(c["shot"]) == SHOT_ORDER[idx + 1]:
				span = maxf(float(c["t"]) - _shot_start, 0.8)
				break
	var u: float = clampf((t - _shot_start) / span, 0.0, 1.0)
	var e: float = 1.0 - pow(1.0 - u, 3.0)

	if camera:
		camera.position = (s["from"] as Vector3).lerp(s["to"] as Vector3, e)
		camera.fov = float(s["fov"])
		var target := (s["look_from"] as Vector3).lerp(s["look_to"] as Vector3, e)
		camera.look_at(target, Vector3.UP)


func _on_shot_change(name: String) -> void:
	# Marcus has one specific action per shot. This is what keeps him from being furniture.
	match name:
		"establish":
			_play("Idle")
			if _marcus: _marcus.position = _bl(-2.35, -1.55, 0.0)
		"door":
			_play("Walk")
			if _marcus:
				_marcus.position = _bl(-1.95, -0.55, 0.0)
				_marcus.rotation_degrees.y = 96.0
		"room":
			_play("Idle")
			if _marcus:
				_marcus.position = _bl(-0.30, 0.10, 0.0)
				_marcus.rotation_degrees.y = 132.0
		"window":
			_play("Walk")
			if _marcus:
				_marcus.position = _bl(1.55, -0.30, 0.0)
				_marcus.rotation_degrees.y = 74.0
		"phone":
			# Marcus steps to the dresser and LOOKS DOWN at the phone - he must not stand in front of it.
			_play("Idle")
			if _marcus:
				_marcus.position = _bl(-0.18, 2.02, 0.0)
				_marcus.rotation_degrees.y = 196.0
		"phone_low":
			_play("Idle")
			if _marcus:
				_marcus.position = _bl(-0.22, 1.98, 0.0)
				_marcus.rotation_degrees.y = 198.0
		"marcus":
			_play("Idle")
			if _marcus:
				_marcus.position = _bl(0.75, 1.05, 0.0)
				_marcus.rotation_degrees.y = 208.0
		"window_out":
			_play("Idle")
			if _marcus: _marcus.position = _bl(1.70, 0.70, 0.0)
		"end":
			_play("Idle")
			if _marcus: _marcus.position = _bl(1.35, 0.85, 0.0)


## Animation is a pure function of the same clock as everything else.
##
## Without this, a capture that advances the sequence clock by simulated seconds leaves the AnimationPlayer
## frozen at whatever frame it was seeked to - which is why a frame taken at t=27 showed Marcus in the very
## first pose of the idle loop rather than somewhere inside it. Driving the clip position from the clock makes
## every captured frame reproducible and makes the cinematic behave identically in a headless test, in the
## editor and on device.
## Bind the face driver to Marcus's expression targets. Reported, not assumed: a driver that fails to bind and
## one that is working look identical on screen, so `face_bound` is exposed for the harness.
func face_bound() -> bool:
	return _face_bound


func _bind_face() -> void:
	if _face != null:
		return
	_face = FacialPerformance.new()
	add_child(_face)
	_face_bound = _face.bind(marcus_root)


func _drive_animation(t: float) -> void:
	if _anim == null or _anim.current_animation == "":
		return
	var a := _anim.get_animation(_anim.current_animation)
	if a == null or a.length <= 0.0:
		return
	var loops := not _anim.current_animation.begins_with("ual_Jump") \
		and not _anim.current_animation.begins_with("ual_Interact")
	var pos := t * _anim.speed_scale
	if loops:
		pos = fmod(pos, a.length)
	_anim.seek(pos if loops else minf(pos, a.length), true)


## The phone rings: light pulses on the dresser, and Marcus's attention turns to it.
func _react_marcus() -> void:
	if _anim:
		_anim.speed_scale = 1.35


## The bulb is failing and the streetlight through the window is doing most of the work. Both breathe, so
## the room is never evenly lit - flat even lighting is the single biggest tell of an unfinished scene.
func _drive_lighting(t: float) -> void:
	if bulb:
		var flick := sin(t * 11.3) * 0.5 + sin(t * 27.7) * 0.3 + sin(t * 3.1) * 0.2
		bulb.light_energy = maxf(1.1, 3.4 + flick * 0.55)
	if window_light:
		window_light.light_energy = 5.6 + sin(t * 0.7) * 0.7
	if fill:
		fill.light_energy = 1.15 + sin(t * 0.43) * 0.15
	if ring_light:
		# Only during the ring and the call.
		var on := t >= 17.5 and t <= 45.0
		ring_light.visible = on
		if on:
			ring_light.light_energy = 0.9 + absf(sin(t * 6.4)) * 2.6


## Plays a clip, resolving the short name against the UAL prefix.
##
## The 46 clips are named ual_Idle_Loop, ual_Walk_Loop and so on. The first version of this function asked
## for "Idle", found nothing, and fell back to animation index 0 - which is ual_A_TPose. The character stood
## in a T-pose for the entire opening and nothing in the log said so. Resolving properly, and refusing to
## fall back to a T-pose, is the fix.
func _play(clip: String) -> void:
	if _anim == null:
		return
	var names := _anim.get_animation_list()
	var pick := ""
	for candidate in ["ual_" + clip, clip, "ual_" + clip + "_Loop", "ual_" + clip + "_Idle_Loop"]:
		if names.has(candidate):
			pick = candidate
			break
	if pick == "":
		push_warning("Opening: no clip for '%s' in %s" % [clip, names])
		return
	if _anim.current_animation != pick:
		_anim.play(pick)
		_anim.seek(0.0, true)
		_anim.speed_scale = 1.0


func _load_set() -> void:
	if set_root == null:
		return
	var room := _load_glb(ROOM)
	if room:
		room.name = "Room"
		set_root.add_child(room)
	var yard := _load_glb(YARD)
	if yard:
		yard.name = "Yard"
		# The yard sits outside the window wall, to the east (+X).
		yard.position = Vector3(3.0, 0.0, 0.0)
		set_root.add_child(yard)
	print("INTRO set room=%s yard=%s" % [room != null, yard != null])


func _load_marcus() -> void:
	if marcus_root == null:
		return
	var inst := _load_glb(MARCUS)
	if inst == null:
		push_warning("Opening: Marcus failed to load")
		return
	marcus_root.add_child(inst)
	_marcus = inst as Node3D
	_marcus.position = Vector3.ZERO
	for n in inst.find_children("*", "AnimationPlayer", true, false):
		_anim = n as AnimationPlayer
		break
	_play("Idle")


## GLTFDocument first: a .glb that has never been imported by the editor passes ResourceLoader.exists()
## and then returns null from load(). Discovered the hard way in Run 09.
func _load_glb(path: String) -> Node3D:
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_path, st) == OK:
			var scene := doc.generate_scene(st) as Node3D
			if scene != null:
				return scene
	return null


## Used by the title sequence to hand over into the game: the title fades, this starts at t=0.
func start_from_beginning() -> void:
	_bind_face()
	clock = 0.0
	skipped = false
	running = true
	_cue_shown = -1
	shot = ""
	_apply_shot("establish", 0.0)
