extends SceneTree

var SavePaths: Node
## Proves the opening is audible, not merely that an audio class exists.
##
## The trap this avoids: a check that looks for files or for a node named "Audio" passes on a silent film.
## These assertions read the players' own state - is a stream assigned, is it playing, does it carry samples,
## does the bed loop, does a cue actually start a voice - while driving the real cinematic clock.
var _checks := 0
var _fails := 0
var _t := 0.0
var _seq: Node
var _frames := 0
var _ready_checked := false
var _voice_starts := 0
var _sfx_plays := 0
var _last_voice := ""
var _shot_seen := {}
var _end := 0.0

func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_seq = load("res://scenes/cinematics/opening.tscn").instantiate()
	# Walk to the film's OWN end, not a constant. This harness stopped at 46.7 s while the film ran to 52.6 s, so
	# it sampled the mix mid-line and reported the bed as stuck ducked - a defect in the test, not the audio.
	_end = float(_seq.END)
	_seq.manual_clock = true
	root.add_child(_seq)


## Static checks run on a frame, not in _initialize: Node._ready() fires after the tree enters, so reading the
## director in _initialize saw null and reported "audio_bound false" on a sequence that had audio.
func _spoken_count() -> int:
	var n := 0
	for c in _seq.TIMELINE:
		if String(c.get("line", "")) != "":
			n += 1
	return n


func _static_checks() -> void:
	var a = _seq.get("_audio")
	_ok("audio_bound", a != null and _seq.audio_bound(), "director=%s" % str(a != null))
	if a == null:
		_finish()
		return
	var amb = a.get("_ambience")
	var bed = a.get("_bed")
	var sfx = a.get("_sfx")
	var voice = a.get("_voice")
	_ok("ambience_playing", amb != null and amb.playing, "stream=%s" % str(amb.stream != null if amb else false))
	_ok("bed_playing", bed != null and bed.playing, "loop=%s" % str(bed.stream.loop_mode if bed and bed.stream else -1))
	_ok("bed_loops", bed != null and bed.stream != null and bed.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "")
	_ok("voice_bus_present", voice != null, "")
	# Every spoken cue must have a committed recording that actually loads. This is the check that separates
	# dialogue from a murmur: the synthesiser will happily produce something for any text, so "a voice played"
	# was true of the murmur too and proved nothing about whether the line was intelligible.
	var missing := []
	var total := 0.0
	for c in _seq.TIMELINE:
		if String(c.get("line", "")) == "":
			continue
		var clip := String(c.get("clip", ""))
		var path: String = a.VOICE_DIR + clip + ".mp3"
		if not ResourceLoader.exists(path):
			missing.append(clip)
			continue
		var st = load(path)
		if st == null or not (st is AudioStream) or (st as AudioStream).get_length() <= 0.1:
			missing.append(clip)
			continue
		total += (st as AudioStream).get_length()
	_ok("every_line_has_a_recording", missing.is_empty(), "missing=%s" % str(missing))
	# A line's slot must be its recording's length, not a number authored to suit one. If the timeline were
	# still hand-timed, these two would disagree and the film would talk over itself.
	var slot_mismatch := []
	for c in _seq.TIMELINE:
		if String(c.get("line", "")) == "":
			continue
		var want: float = _seq._clip_duration(String(c.get("clip", "")))
		if absf(float(c["dur"]) - want) > 0.02:
			slot_mismatch.append("%s %.2f!=%.2f" % [String(c["clip"]), float(c["dur"]), want])
	_ok("timeline_matches_recordings", slot_mismatch.is_empty(), "mismatch=%s" % str(slot_mismatch))
	print("OAUD dialogue lines=%d total_audio=%.2fs film=%.2fs" % [_spoken_count(), total, float(_seq.END)])
	_ok("sfx_bus_present", sfx != null, "")
	var vb: PackedByteArray = a._synth_voice("Theo? I'm back.", 3.0, 108.0)
	_ok("voice_buffer_nonempty", vb.size() > 22050, "bytes=%d" % vb.size())
	var silent := true
	for i in min(vb.size() / 2, 4000):
		if absi(vb.decode_s16(i * 2)) > 500:
			silent = false
			break
	_ok("voice_buffer_not_silence", not silent, "")
	# Syllable rhythm: a line must swing between loud and quiet. A comfortably non-empty buffer can still be a
	# continuous tone, which is what the first version was - 24 RMS windows never dropped below 25% of peak.
	var win: int = max(1, vb.size() / 2 / 48)
	var rms := PackedFloat32Array()
	for b in 48:
		var acc := 0.0
		for k in win:
			var idx: int = (b * win + k) * 2
			if idx + 1 < vb.size():
				var v: float = float(vb.decode_s16(idx)) / 32768.0
				acc += v * v
		rms.append(sqrt(acc / float(win)))
	var peak := 0.0
	for r in rms:
		peak = maxf(peak, r)
	var low := 0
	for r in rms:
		if r < peak * 0.35:
			low += 1
	_ok("voice_has_syllable_rhythm", low >= 8, "quiet_windows=%d/48 peak=%.3f" % [low, peak])
	var all_kinds := true
	for k in ["ring", "door", "tension"]:
		if a._synth(k).size() <= 0:
			all_kinds = false
	_ok("story_sfx_synth", all_kinds, "ring door tension")
	_ready_checked = true


func _process(d: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	if not _ready_checked:
		_static_checks()
		if _fails > 0:
			_finish()
			return true
	var a = _seq.get("_audio")
	# One second of film per frame-set, in small steps, so cue edges are crossed the way a viewer crosses them.
	var step := 1.0 / 60.0
	var target := minf(_t + 1.0, _end)
	while _t < target:
		_seq.advance(step)
		_t += step
		if a != null:
			var voice = a.get("_voice")
			var track := String(_seq.get("shot"))
			if voice != null and voice.playing and not _shot_seen.has(track + str(int(_t * 2))):
				_shot_seen[track + str(int(_t * 2))] = true
				_voice_starts += 1
				_last_voice = track
	if _t >= _end:
		_ok("voice_plays_during_lines", _voice_starts >= 5, "starts=%d" % _voice_starts)
		_finish()
		return true
	return false


func _finish() -> void:
	var a = _seq.get("_audio")
	if a != null:
		var bed = a.get("_bed")
		# The bed must still be alive at the end, and un-ducked: a duck that never restores leaves the film
		# quieter and quieter until it is silent.
		_ok("bed_alive_at_end", bed != null and bed.playing, "")
		_ok("bed_not_stuck_ducked", bed != null and bed.volume_db > -30.0, "db=%.1f" % (bed.volume_db if bed else 0.0))
		# And which stream actually played. The synthesiser increments this counter whenever it stands in for a
		# committed recording, so a film that quietly went back to murmuring cannot pass by being audible.
		var fb: int = a.get("_voice_fallback_used")
		_ok("dialogue_used_recordings_not_fallback", fb == 0, "fallbacks=%d" % fb)
		if a != null:
			print("OAUD last_clip=%s" % String(a.get("_voice_clip_used")))
	if _fails == 0:
		print("OPENAU RESULT PASS checks=%d voice_starts=%d" % [_checks, _voice_starts])
	else:
		print("OPENAU RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


func _ok(name: String, cond: bool, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("OAUD OK   %s %s" % [name, detail])
	else:
		_fails += 1
		print("OAUD FAIL %s %s" % [name, detail])
