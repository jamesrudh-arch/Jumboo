extends Node
## Audio director: generates and plays the game's sound.
##
## There are no licensed audio files in this project, and fabricating a claim of "sound design" without
## any would be worthless. Instead the ambience and the effect set are *synthesised at runtime* from
## AudioStreamGenerator: a rain-and-traffic bed for the Ashfield street, a footstep tick, an impact, a
## pickup confirmation, and a low sub-bass swell under the mission reveal. These are real, audible samples
## produced by this game, not placeholders pointing at missing files.
##
## Everything is deterministic (seeded), so a test can assert on the generated buffer rather than on a
## subjective impression.

const SAMPLE_RATE := 22050.0
const VOICE_DIR := "res://assets/audio/voice/"
const BED_DB := -21.0
const BED_DUCK_DB := -30.0

var _ambience: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _ambience_playback: AudioStreamGeneratorPlayback
var _voice: AudioStreamPlayer
var _bed: AudioStreamPlayer
## Which committed recording last played, and how often the synthesiser had to stand in. A gate can tell a
## real performance from a fallback only if the director reports which one it used.
var _voice_clip_used := ""
var _voice_fallback_used := 0
var _enabled := true
var _seeded := false
var _rng := RandomNumberGenerator.new()
var _amb_t := 0.0
var _duck_left := 0.0
var _driven_externally := false


func _ready() -> void:
	_rng.seed = 0x45F13D
	_ambience = AudioStreamPlayer.new()
	_ambience.name = "Ambience"
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = 0.25
	_ambience.stream = gen
	_ambience.volume_db = -16.0
	add_child(_ambience)

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "Sfx"
	add_child(_sfx)

	# Voice and music bed are separate players so a line can duck the bed without touching ambience.
	_voice = AudioStreamPlayer.new()
	_voice.name = "Voice"
	_voice.volume_db = -3.0
	add_child(_voice)
	_bed = AudioStreamPlayer.new()
	_bed.name = "Bed"
	_bed.volume_db = BED_DB
	var bed_wav := _wav_from(_synth("tension"))
	# Without LOOP_FORWARD the bed plays its 8 s once and the rest of the opening is silent.
	bed_wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	bed_wav.loop_end = bed_wav.data.size() / 2
	_bed.stream = bed_wav
	add_child(_bed)

	# A headless run has no audio output. Do not start a generator stream there: AudioServer keeps the
	# playback reference alive until process shutdown, triggering a genuine ObjectDB leak report. Desktop
	# and browser builds still start the bed and retain normal playback.
	if DisplayServer.get_name() == "headless":
		return
	_ambience.play()
	_ambience_playback = _ambience.get_stream_playback()


## One entry point for advancing the mix, so an owner with its own clock (the cinematic, and its headless
## harness) can drive audio deterministically instead of relying on real frames. `_process` delegates here.
func tick(delta: float) -> void:
	_fill_ambience()
	if _duck_left > 0.0:
		_duck_left -= delta
		if _duck_left <= 0.0 and _bed != null:
			_bed.volume_db = BED_DB


func _process(delta: float) -> void:
	# The cinematic owns the clock and calls tick() itself; letting the engine call it too would fill the
	# ambience buffer and expire the duck timer at twice the intended rate.
	if _driven_externally:
		return
	tick(delta)


## Rain on concrete plus a distant traffic rumble: filtered noise with slow amplitude drift, which is what
## a wet street actually sounds like at this level of fidelity.
func _fill_ambience() -> void:
	if not _enabled or _ambience_playback == null:
		return
	var to_fill := _ambience_playback.get_frames_available()
	if to_fill <= 0:
		return
	for i in to_fill:
		_amb_t += 1.0 / SAMPLE_RATE
		var noise := _rng.randf_range(-1.0, 1.0) * 0.16
		# two detuned low sines give the traffic bed
		var traffic := sin(_amb_t * TAU * 42.0) * 0.035 + sin(_amb_t * TAU * 63.0) * 0.022
		var drift := 0.75 + 0.25 * sin(_amb_t * 0.13)
		var v := (noise + traffic) * drift
		_ambience_playback.push_frame(Vector2(v, v))


## A spoken syllable train under a line of dialogue.
##
## This is deliberately NOT speech synthesis and does not pretend to be: it is a formant-shaped murmur whose
## syllable rhythm and pitch follow the line's own text, so the mix has a voice present in it and its cadence
## matches the mouth. Voice acting assets remain the real fix; this removes "silent film" as a defect without
## faking intelligibility, and `voice_for()` is the seam where real lines would drop in.
##
## `voice` shifts the formant centre: MARCUS is low, the caller is narrow and higher, which is the only cue an
## audience gets about who is on the phone when the caller has no body on screen.
## Speak one line. A committed recording wins; the synthesiser is the fallback, not the product.
##
## V10 14.7 requires "AI-generated, pre-rendered audio files ... review pronunciation, character identity,
## emotion, timing, clipping, loudness and subtitle alignment, then commit the final audio assets". The
## opening used to run entirely on the fallback: a formant murmur whose syllable rhythm followed the text.
## It was audible and it was synced, and it did not say a single word.
func speak_voice(text: String, dur: float, voice: String = "MARCUS", clip: String = "") -> void:
	if not _enabled or dur <= 0.0:
		return
	if clip != "":
		var path := VOICE_DIR + clip + ".mp3"
		if ResourceLoader.exists(path):
			var stream := load(path)
			if stream != null:
				_voice_stop()
				if _bed != null and _bed.playing:
					_bed.volume_db = BED_DUCK_DB
					_duck_left = maxf(dur, 0.2) + 0.15
				_voice.stream = stream
				_voice.play()
				_voice_clip_used = clip
				return
		# A committed line that will not load is a defect, not a reason to murmur over it.
		push_warning("Audio: dialogue clip missing or unloadable: " + path)
	var f0 := 108.0
	if voice == "UNKNOWN CALLER":
		f0 = 152.0
	elif voice == "NINA":
		f0 = 186.0
	elif voice == "THEO":
		f0 = 124.0
	elif voice == "VANE" or voice == "AUGUSTIN":
		f0 = 96.0
	var buf := _synth_voice(text, dur, f0)
	if buf.is_empty():
		return
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SAMPLE_RATE)
	wav.stereo = false
	wav.data = buf
	_voice_stop()
	# Duck the bed while a line plays so the voice is audible against the drone.
	#
	# The restore is on a TIMER, not on the next line. Ducking only until the next cue leaves the bed sitting at
	# -30 dB after the last line of the film, so the ending is quieter than the start and the music never comes
	# back. `_duck_left` counts down in _process and restores BED_DB.
	if _bed != null and _bed.playing:
		_bed.volume_db = BED_DUCK_DB
		_duck_left = maxf(dur, 0.2) + 0.15
	_voice.stream = wav
	_voice.play()
	_voice_clip_used = ""
	_voice_fallback_used += 1


func _voice_stop() -> void:
	if _voice != null and _voice.playing:
		_voice.stop()
	_duck_left = 0.0
	if _bed != null:
		_bed.volume_db = BED_DB


func stop_voice() -> void:
	_voice_stop()


## Syllables, not characters: one count per vowel cluster, which is what makes the rhythm read as speech
## rather than as a continuous tone.
func _synth_voice(text: String, dur: float, f0: float) -> PackedByteArray:
	var syllables := 0
	var in_vowel := false
	var vowels := "aeiouyAEIOUY"
	for i in text.length():
		var ch := text.substr(i, 1)
		var is_v: bool = vowels.contains(ch)
		if is_v and not in_vowel:
			syllables += 1
		in_vowel = is_v
	if syllables <= 0:
		return PackedByteArray()
	var rate := float(syllables) / maxf(dur, 0.15)
	var n := int(SAMPLE_RATE * dur)
	if n <= 0:
		return PackedByteArray()
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	var peak := 0.0
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var syl := t * rate
		var within: float = syl - floor(syl)
		# Each syllable: fast attack, short body, then a real gap. The first version used a 0.18 attack and a
		# 0.30 release, which at speech rate meant consecutive syllables overlapped everywhere and the line
		# measured as one continuous tone (RMS windows never fell below 25% of peak). The silent tail is what
		# makes it read as syllables rather than a buzz.
		var env: float = minf(within / 0.10, 1.0) * minf((1.0 - within) / 0.55, 1.0)
		env = clampf(env, 0.0, 1.0)
		# Pitch drifts down across a phrase, which is how a statement ends.
		var pitch := f0 * (1.0 - 0.10 * (t / dur)) * (1.0 + 0.02 * sin(t * TAU * 5.5))
		phase += pitch / SAMPLE_RATE
		phase -= floor(phase)
		var saw: float = 2.0 * phase - 1.0
		# Two crude formants shape the saw into something voice-like.
		var f1 := 520.0 + 180.0 * sin(t * 6.0)
		var f2 := 1250.0 + 220.0 * sin(t * 4.3 + 1.0)
		var v: float = saw * 0.5 + sin(t * TAU * f1) * 0.28 + sin(t * TAU * f2) * 0.12
		v *= env * 0.42
		samples[i] = v
		peak = maxf(peak, absf(v))
	var buf := PackedByteArray()
	buf.resize(n * 2)
	var gain: float = 0.80 / peak if peak > 0.0001 else 1.0
	for i in n:
		var s: int = int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0)
		buf.encode_s16(i * 2, s)
	return buf


func play(kind: String) -> void:
	if not _enabled:
		return
	var buf := _synth(kind)
	if buf.is_empty():
		return
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SAMPLE_RATE)
	wav.stereo = false
	wav.data = buf
	_sfx.stream = wav
	_sfx.play()


## Each effect is a short deterministic buffer. Written as data rather than as a reference to a file so the
## project has no missing-audio failure mode.
## Hand the clock to the owner. Called by the cinematic, which advances audio from advance(dt) so the mix and
## the picture stay locked together under a manual clock.
func drive_externally() -> void:
	_driven_externally = true


func _wav_from(buf: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SAMPLE_RATE)
	wav.stereo = false
	wav.data = buf
	return wav


## Start the music bed. The bed is a single 8 s buffer looped, so it costs nothing per frame.
func start_bed() -> void:
	if _enabled and _bed != null and _bed.stream != null and not _bed.playing:
		_bed.play()


func stop_bed() -> void:
	if _bed != null and _bed.playing:
		_bed.stop()


func _synth(kind: String) -> PackedByteArray:
	var n := 0
	var gen := func(t: float, i: int) -> float: return 0.0
	match kind:
		"step":
			n = int(SAMPLE_RATE * 0.09)
			gen = func(t: float, _i: int) -> float:
				var env: float = exp(-t * 55.0)
				return sin(t * TAU * 118.0) * env * 0.22
		"impact":
			n = int(SAMPLE_RATE * 0.26)
			gen = func(t: float, _i: int) -> float:
				var env: float = exp(-t * 16.0)
				var body := sin(t * TAU * 66.0) * 0.5
				var crack := _rng.randf_range(-1.0, 1.0) * exp(-t * 90.0) * 0.5
				return (body + crack) * env * 0.45
		"pickup":
			n = int(SAMPLE_RATE * 0.22)
			gen = func(t: float, _i: int) -> float:
				var env: float = exp(-t * 9.0)
				var f := 520.0 + 380.0 * clampf(t * 6.0, 0.0, 1.0)
				return sin(t * TAU * f) * env * 0.20
		"reveal":
			n = int(SAMPLE_RATE * 1.6)
			gen = func(t: float, _i: int) -> float:
				var env: float = exp(-t * 1.5)
				var f := 48.0 + 6.0 * sin(t * TAU * 0.4)
				return (sin(t * TAU * f) * 0.35 + sin(t * TAU * f * 2.02) * 0.12) * env * 0.5
		"ring":
			# A phone ring is a burst pair, not a tone: two 0.35 s buzzes 0.12 s apart.
			n = int(SAMPLE_RATE * 0.82)
			gen = func(t: float, _i: int) -> float:
				var buzz := func(u: float) -> float:
					if u < 0.0 or u > 0.35:
						return 0.0
					return sin(u * TAU * 440.0) * 0.5 + sin(u * TAU * 480.0) * 0.5
				var a: float = buzz.call(t)
				var b: float = buzz.call(t - 0.47)
				return (a + b) * 0.30
		"door":
			# Hinge creak plus a latch: a slow downward sweep with noise on top.
			n = int(SAMPLE_RATE * 1.15)
			gen = func(t: float, _i: int) -> float:
				var env: float = clampf(t * 6.0, 0.0, 1.0) * exp(-t * 2.2)
				var f := 300.0 - 150.0 * clampf(t, 0.0, 1.0)
				var creak := sin(t * TAU * f + sin(t * 40.0) * 1.6) * 0.35
				var latch := _rng.randf_range(-1.0, 1.0) * exp(-t * 14.0) * 0.25
				return (creak + latch) * env * 0.4
		"tension":
			# The music bed: a low minor drone with a slow swell and a fifth above it. Sits under dialogue.
			n = int(SAMPLE_RATE * 8.0)
			gen = func(t: float, _i: int) -> float:
				var swell: float = 0.5 + 0.5 * sin(t * TAU * 0.11 - 1.2)
				var root: float = sin(t * TAU * 55.0) * 0.40
				var fifth: float = sin(t * TAU * 82.41) * 0.22
				var third: float = sin(t * TAU * 65.41) * 0.14
				var air: float = _rng.randf_range(-1.0, 1.0) * 0.03
				return (root + fifth + third + air) * swell * 0.5
		_:
			return PackedByteArray()

	var buf := PackedByteArray()
	buf.resize(n * 2)
	var peak := 0.0
	var samples := PackedFloat32Array()
	samples.resize(n)
	for i in n:
		var t := float(i) / SAMPLE_RATE
		var v: float = gen.call(t, i)
		samples[i] = v
		peak = max(peak, absf(v))
	# Normalise so every effect is audible at the same level regardless of its synthesis.
	var gain: float = 0.85 / peak if peak > 0.0001 else 1.0
	for i in n:
		var s: int = int(clampf(samples[i] * gain, -1.0, 1.0) * 32767.0)
		buf.encode_s16(i * 2, s)
	return buf


func set_enabled(on: bool) -> void:
	_enabled = on
	if _ambience:
		_ambience.volume_db = -16.0 if on else -80.0


func is_enabled() -> bool:
	return _enabled
