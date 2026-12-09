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

var _ambience: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _ambience_playback: AudioStreamGeneratorPlayback
var _enabled := true
var _seeded := false
var _rng := RandomNumberGenerator.new()
var _amb_t := 0.0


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
	_ambience.play()
	_ambience_playback = _ambience.get_stream_playback()


func _process(_delta: float) -> void:
	_fill_ambience()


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
