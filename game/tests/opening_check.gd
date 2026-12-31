extends SceneTree

var SavePaths: Node
## Acceptance suite for the opening cinematic (Run 10).
##
## This tests BEHAVIOUR, not pixels: that the story beats are wired to the clock, that subtitles carry the
## right speaker and line at the right times, that skip is distinct from finish-by-completion, that the
## subtitle layer is language-ready, and that the sequence hands over to the game rather than ending on a card.
##
## Timing is advanced through advance(dt) in simulated seconds. Headless frames are ~6.9 ms, so a frame-driven
## test would land in the wrong beat - the defect that made the vehicle suite flaky earlier in this project.

var _f := 0
var _fails := 0
var _checks := 0
var _seq: Node
var _vp: SubViewport
var _cues: Array = []


func _ok(name: String, cond: bool, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("OPEN OK   %s %s" % [name, detail])
	else:
		_fails += 1
		print("OPEN FAIL %s %s" % [name, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(640, 360)
	root.add_child(_vp)
	var ps: PackedScene = load("res://scenes/cinematics/opening.tscn")
	_ok("scene_loads", ps != null)
	if ps == null:
		_finish()
		return
	_seq = ps.instantiate()
	_seq.manual_clock = true
	_seq.auto_advance = false
	_vp.add_child(_seq)


func _face_end_to_end() -> void:
	## The opening must actually move Marcus's face. The driver's own test proves the driver works; only this
	## proves the cinematic calls it. Both halves are needed: a correct driver nobody invokes is still a dead face.
	var c = load("res://scenes/cinematics/opening.tscn").instantiate()
	root.add_child(c)
	var bound: bool = c.face_bound()
	_ok("face_bound", bound, "bound=%s" % str(bound))
	var peak_mouth := 0.0
	var peak_act := 0.0
	var t := 0.0
	var face = c.get("_face")
	while t < 12.0:
		c.advance(1.0 / 30.0)
		t += 1.0 / 30.0
		if face != null:
			peak_mouth = maxf(peak_mouth, float(face.mouth_open()))
			peak_act = maxf(peak_act, float(face.activity()))
	# Mouth opening, not activity: a face that only blinks registers activity but never speaks, and this gate
	# passed a cinematic with the speak() call deleted until it measured the mouth itself.
	_ok("face_moves_during_dialogue", peak_mouth > 0.15,
		"peak_mouth_open=%.3f peak_activity=%.3f" % [peak_mouth, peak_act])
	c.queue_free()


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	if _f == 3:
		_run()
		_finish()
	return false


func _run() -> void:
	var set_root: Node3D = _seq.get_node("Set")
	_ok("set_loaded", set_root.get_child_count() >= 2,
		"children=%d" % set_root.get_child_count())
	_ok("marcus_loaded", _seq.get_node("Marcus").get_child_count() == 1)
	_ok("marcus_animated", _seq._anim != null and _seq._anim.current_animation != "",
		"clip=%s" % (_seq._anim.current_animation if _seq._anim else "none"))
	_ok("marcus_not_tpose", _seq._anim != null and _seq._anim.current_animation != "ual_A_TPose",
		"clip=%s" % (_seq._anim.current_animation if _seq._anim else "none"))

	# --- story beats: walk the clock and record every cue actually fired --------------------------
	_seq.cue.connect(func(i, sp, ln): _cues.append({"i": i, "speaker": sp, "line": ln}))
	var t := 0.0
		# Read the film's own length instead of hard-coding it. The establishing shot moved every cue six seconds
		# later, and a harness with its own 47.0 stopped walking the clock before the film ended - so it reported
		# both "did not finish" and "subtitle left on screen", neither of which was a defect in the film.
	while t < float(_seq.END) + 4.0:
		_seq.advance(0.05)
		t += 0.05
	_ok("cues_fired", _cues.size() == 11, "count=%d" % _cues.size())

	var speakers := {}
	var full := ""
	for c in _cues:
		speakers[String(c["speaker"])] = true
		full += String(c["line"]) + " "
	_ok("marcus_speaks", speakers.has("MARCUS"))
	_ok("caller_speaks", speakers.has("UNKNOWN CALLER"))

	# The canon beats of the M01 opening, as V10 states them.
	_ok("beat_theo_alive", full.to_lower().contains("alive"))
	_ok("beat_stripped_room", full.to_lower().contains("took the time") or full.to_lower().contains("still charging"))
	_ok("beat_forced_window", full.to_lower().contains("latch"))
	_ok("beat_blue_ledger", full.to_lower().contains("blue ledger"))
	_ok("beat_footprints", full.to_lower().contains("prints"))

	# The caller must never be named: identity is withheld by design until later missions.
	var names := ["VANE", "AUGUSTIN", "NINA", "THEO "]
	for n in names:
		_ok("caller_unnamed_" + n.strip_edges(), not speakers.has(n))

	# --- completion ------------------------------------------------------------------------------
	_ok("finishes_on_own", _seq.running == false, "clock=%.1f" % _seq.clock)
	_ok("subtitle_cleared", not _seq.get_node("Subtitles").is_showing())

	# --- skip is a distinct path ---------------------------------------------------------------
	var ps: PackedScene = load("res://scenes/cinematics/opening.tscn")
	var s2 = ps.instantiate()
	s2.manual_clock = true
	s2.auto_advance = false
	_vp.add_child(s2)
	s2.advance(0.5)
	var before: float = s2.clock
	s2.skip()
	_ok("skip_moves_clock", s2.clock > before, "%.1f -> %.1f" % [before, s2.clock])
	_ok("skip_marks_skipped", s2.skipped == true)
	_ok("skip_stops_running", s2.running == false)

	# --- handoff to gameplay ------------------------------------------------------------------
	# Previous version asserted the OPENING scene existed - always true, since we had just loaded it. It
	# passed while nothing connected the cinematic to the game. Assert the real destination instead, that it
	# is a playable mission rather than another menu, and that finishing actually calls the handoff.
	var target: String = _seq.NEXT_SCENE
	_ok("handoff_target_exists", ResourceLoader.exists(target), target)
	_ok("handoff_target_is_gameplay", target.ends_with("ashfield.tscn"), target)
	var handoff_scene: PackedScene = load(target)
	_ok("handoff_scene_loads", handoff_scene != null, target)
	if handoff_scene != null:
		var gm := handoff_scene.instantiate()
		_ok("handoff_has_player", not gm.find_children("*", "CharacterBody3D", true, false).is_empty())
		_ok("handoff_has_mission", not gm.find_children("*", "Node", true, false).filter(
			func(n): return n.is_in_group("mission_controller")).is_empty())
		_ok("handoff_has_district", not gm.find_children("*", "Node3D", true, false).filter(
			func(n): return n.is_in_group("district")).is_empty())
		gm.free()
	_ok("auto_advance_default_on", ps.instantiate().auto_advance == true)

	# --- captions are data, not literals ------------------------------------------------------
	var n_lines := 0
	for c in _seq.TIMELINE:
		if String(c["line"]) != "":
			n_lines += 1
	_ok("caption_data", n_lines == 11, "lines=%d" % n_lines)
	var has_dur := true
	for c in _seq.TIMELINE:
		if not c.has("dur"):
			has_dur = false
	_ok("cue_timings_present", has_dur)
	# The canon opening is D'Youngs -> LEVERAGE -> establishing shot -> call. The third beat used to be missing
	# entirely: the film started inside a bedroom with no sense of where it was.
	var has_city := false
	for c in _seq.TIMELINE:
		if String(c["shot"]) == "city":
			has_city = true
	_ok("establishing_shot_present", has_city, "first shot=%s" % String(_seq.TIMELINE[0]["shot"]))
	# Every spoken line must have a committed recording that loads. The sequence pushes a hard error when one is
	# missing, but an error on stderr and exit code 0 is not a gate - this run said PASS with a line unspoken.
	var unspoken := []
	for c in _seq.TIMELINE:
		if String(c.get("line", "")) == "":
			continue
		var cl := String(c.get("clip", ""))
		var pth: String = "res://assets/audio/voice/" + cl + ".mp3"
		if not ResourceLoader.exists(pth):
			unspoken.append(cl)
			continue
		var st = load(pth)
		if st == null or not (st is AudioStream) or (st as AudioStream).get_length() <= 0.1:
			unspoken.append(cl + "(silent)")
	_ok("every_line_is_recorded", unspoken.is_empty(), "unrecorded=%s" % str(unspoken))
	# The film's length is a consequence of that audio, so a timeline shorter than its own recordings means
	# lines are being cut off, and one much longer means dead air.
	var spoken_total := 0.0
	for c in _seq.TIMELINE:
		if String(c.get("line", "")) != "":
			spoken_total += float(c["dur"])
	_ok("film_length_follows_its_audio", float(_seq.END) >= spoken_total,
		"film=%.2f spoken=%.2f" % [float(_seq.END), spoken_total])
	var city: Node3D = _seq.get("_city")
	_ok("city_loaded", city != null, "node=%s" % str(city != null))
	if city != null:
		# Visible during the establishing shot and hidden afterwards, or the room plays inside a city block.
		#
		# The clock must be RESET first. An earlier check in this file already ran the film to its end, and
		# advance() is a no-op once `running` is false - so this loop walked zero frames, the shot stayed on
		# "end", and the assertion failed while the sequence was in fact correct.
		_seq.start_from_beginning()
		var vis_at_city := false
		var vis_after := true
		var ct := 0.0
		while ct < float(_seq.END):
			_seq.advance(1.0 / 30.0)
			ct += 1.0 / 30.0
			if String(_seq.shot) == "city":
				vis_at_city = vis_at_city or city.visible
			else:
				vis_after = vis_after and not city.visible
		_ok("city_visible_only_for_its_shot", vis_at_city and vis_after,
			"during=%s after=%s" % [str(vis_at_city), str(vis_after)])


func _finish() -> void:
	# Run BEFORE the verdict is computed. Called inside the `_fails == 0` branch it could only ever add to a
	# total that had already been printed as PASS: the face checks failed loudly and the harness still said PASS.
	_face_end_to_end()
	if _fails == 0:
		print("OPENING RESULT PASS checks=%d" % _checks)
	else:
		print("OPENING RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)
