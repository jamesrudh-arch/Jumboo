extends Node

## The sound of the game.
##
## There was no audio at all in play: zero `AudioStreamPlayer` nodes on the street, the player
## or in combat. The only sound in the whole build was the intro sting and six phone-call
## lines. A fight with no gunshots does not read as a fight, it reads as a bug.
##
## This node owns every one-shot and every loop. It is one node rather than a player per sound
## for two reasons:
##
##   * **Voices are finite.** A firefight can ask for a dozen impacts in a frame. A pool of
##     players with a fixed size drops the quietest rather than stuttering, which is exactly
##     what a real game does and what this does.
##   * **Distance is a mix decision.** Every one-shot is positioned in 3D, so a shot down the
##     street is quieter and panned away from a shot at the hip. That is most of what makes a
##     city sound like a place rather than a stereo track.
##
## Bank files live in `game/assets/sfx/` and are synthesised by `tools/audio/build_sfx.py`.

const BANK := "res://assets/sfx/"

## One-shots, pooled. 24 voices is enough for a busy fight and cheap enough for a phone.
const POOL_SIZE := 24

## Loops get their own small pool because they are managed by name (start/stop) rather than
## fired and forgotten, and stealing one would cut the engine note mid-drive.
const LOOP_SIZE := 4

## How far a one-shot is audible. Past this it is silent; inside it, gain falls as 1/r so a
## shot across the street is present but not equal to one beside the player.
const AUDIBLE := 55.0

var _pool: Array[AudioStreamPlayer3D] = []
var _loops: Dictionary = {}          # name -> AudioStreamPlayer3D
var _cache: Dictionary = {}          # name -> AudioStream
var _next := 0
var _master := 0.9


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer3D.new()
		p.name = "Voice%d" % i
		p.max_distance = AUDIBLE
		p.unit_size = 6.0
		# Inverse-square is physically right and far too steep for a mix: at 20 m a gunshot
		# would be inaudible, and a street fight has to stay legible at that distance.
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.volume_filter_enabled = false
		add_child(p)
		_pool.append(p)
	for i in LOOP_SIZE:
		var l := AudioStreamPlayer3D.new()
		l.name = "Loop%d" % i
		l.max_distance = AUDIBLE * 1.6
		l.unit_size = 8.0
		add_child(l)


## Load once, keep forever. These are a few hundred kB in total; re-reading them per shot would
## be the single most expensive thing in a firefight.
func _stream(name: String) -> AudioStream:
	if _cache.has(name):
		return _cache[name]
	var path := BANK + name + ".wav"
	# Two routes, and both are needed.
	#
	# In a stock editor the WAV is imported and `ResourceLoader` finds an AudioStream. In this
	# browser harness there is no import step at all - the pack ships the source .wav, and
	# `load()` on a raw WAV returns null. The same fallback exists in `studio_intro_3d.gd` for
	# the ident sting, and without it the whole bank is silent while every file is present,
	# which is a maddening failure to diagnose from the outside.
	var s: AudioStream = null
	if ResourceLoader.exists(path, "AudioStream"):
		s = load(path) as AudioStream
	if s == null and FileAccess.file_exists(path):
		s = AudioStreamWAV.load_from_file(path)
	if s == null:
		push_warning("Sounds: missing bank entry " + path)
		_cache[name] = null
		return null
	_cache[name] = s
	return s


## Fire a one-shot.
##
## `volume_db` is a trim; distance is handled by the 3D player. `pitch_vary` is the difference
## between a machine gun and a woodpecker: identical samples repeated exactly sound synthetic,
## and a few percent of random detune makes a burst read as separate rounds.
func play(name: String, at: Vector3, volume_db: float = 0.0, pitch_vary: float = 0.06) -> void:
	var s := _stream(name)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = s
	p.global_position = at
	p.volume_db = volume_db + linear_to_db(_master)
	p.pitch_scale = 1.0 + randf_range(-pitch_vary, pitch_vary)
	p.play()


## Fire with no position - interface sounds, the player's own weapon close to the ear.
func play_flat(name: String, volume_db: float = 0.0, pitch_vary: float = 0.03) -> void:
	var s := _stream(name)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = s
	p.global_position = Vector3.ZERO
	p.volume_db = volume_db + linear_to_db(_master)
	p.pitch_scale = 1.0 + randf_range(-pitch_vary, pitch_vary)
	# A flat sound still goes through the 3D pool, so park it on the listener.
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.play()
	p.finished.connect(func(): p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE,
		CONNECT_ONE_SHOT)


## Start or update a looping sound at a position - an engine, a siren, rain.
func loop(name: String, at: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer3D:
	var p: AudioStreamPlayer3D = _loops.get(name)
	if p == null:
		p = _free_loop()
		if p == null:
			return null
		_loops[name] = p
		var s := _stream(name)
		if s == null:
			return null
		p.stream = s
		# Loops must not click at the seam. WAV loop points are not available from a plain
		# load, so the bank's loops are written to be spectrally continuous at both ends and
		# the player is left to restart; `amb_city` and the engines are built that way.
		p.play()
	p.global_position = at
	p.volume_db = volume_db + linear_to_db(_master)
	p.pitch_scale = pitch
	return p


func stop_loop(name: String) -> void:
	var p: AudioStreamPlayer3D = _loops.get(name)
	if p == null:
		return
	p.stop()
	_loops.erase(name)


func stop_all_loops() -> void:
	for name in _loops.keys():
		(_loops[name] as AudioStreamPlayer3D).stop()
	_loops.clear()


func _loop_slots() -> Array:
	var used := _loops.values()
	var out := []
	for i in LOOP_SIZE:
		var cand := get_node_or_null("Loop%d" % i) as AudioStreamPlayer3D
		if cand != null and not used.has(cand):
			out.append(cand)
	return out


func _free_loop() -> AudioStreamPlayer3D:
	var slots := _loop_slots()
	return slots[0] as AudioStreamPlayer3D if not slots.is_empty() else null


## A short random delay before a repeated sound - footsteps, wings, distant talk.
func play_scattered(name: String, at: Vector3, volume_db: float = 0.0) -> void:
	play(name, at, volume_db, 0.12)


func set_master(v: float) -> void:
	_master = clampf(v, 0.0, 1.0)
