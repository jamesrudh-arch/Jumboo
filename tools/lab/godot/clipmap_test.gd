extends Node3D
## Validates core/clip_map.gd against the real animation library on disk.
##
## The map is only useful if every clip name in it actually exists. This loads UAL1 natively, reads
## the clip list the engine sees, and checks both directions:
##   - every clip the map references exists in the file (no invented names)
##   - every combat verb is either mapped to a real clip or explicitly reported as missing
## It then proves the binding end to end: build an AnimationPlayer on the loaded rig, play the mapped
## clip for each verb, and confirm bones actually move.

const ClipMap = preload("res://core/clip_map.gd")

var _pass := 0
var _fail := 0
var _skel_hit: Skeleton3D = null
var _ap_hit: AnimationPlayer = null


func _ok(cond: bool, name_text: String, detail := "") -> void:
	if cond:
		_pass += 1
		print("CLIPTEST PASS %s %s" % [name_text, detail])
	else:
		_fail += 1
		print("CLIPTEST FAIL %s %s" % [name_text, detail])


func _ready() -> void:
	var path := OS.get_environment("UAL_PATH")
	if path == "":
		path = "/home/user/Jumboo/asset_review/acquired/combat/animation_library/UAL1_Standard.glb"
	_ok(FileAccess.file_exists(path), "library_present", path.get_file())

	var doc = ClassDB.instantiate("GLTFDocument")
	var st = ClassDB.instantiate("GLTFState")
	var err = doc.append_from_file(path, st)
	_ok(err == OK, "native_load", "err=%d" % err)
	var scene: Node = doc.generate_scene(st)
	_skel_hit = null
	_ap_hit = null
	_walk(scene, null, null)
	var skel: Skeleton3D = _skel_hit
	var ap: AnimationPlayer = _ap_hit
	_ok(ap != null and skel != null, "rig_found",
		"bones=%d" % (skel.get_bone_count() if skel else -1))

	# The scene must be in the tree before playback is meaningful: AnimationPlayer only evaluates
	# while the tree runs, and seek() alone does not push poses into Skeleton3D without a frame.
	add_child(scene)

	var real: Array = []
	for n in ap.get_animation_list():
		real.append(String(n))
	print("CLIPTEST library_clips=%d" % real.size())

	# --- direction 1: nothing invented
	var invented: Array = []
	for c in ClipMap.referenced_clips():
		if not real.has(c):
			invented.append(c)
	_ok(invented.is_empty(), "no_invented_clip_names", "invented=%s" % str(invented))

	# --- direction 2: every required combat verb resolves or is reported missing
	var cov: Dictionary = ClipMap.coverage()
	print("CLIPTEST combat_coverage %d/%d (%.0f%%) missing=%s"
		% [cov["have"], cov["total"], cov["pct"], str(cov["missing"])])
	_ok(cov["have"] + cov["missing"].size() == cov["total"], "coverage_accounts_for_all",
		"%d have + %d missing = %d required" % [cov["have"], cov["missing"].size(), cov["total"]])

	# --- direction 3: player states all resolve to something real
	var bad_states: Array = []
	for s in ClipMap.PLAYER_STATES:
		var c := ClipMap.clip_for(String(s))
		if c == "" or not real.has(c):
			bad_states.append(s)
	_ok(bad_states.is_empty(), "player_states_bound", "unbound=%s" % str(bad_states))

	# --- direction 4: the binding actually animates. Play each mapped verb clip and measure bone
	# motion, so "bound" means the skeleton moves, not that a string matched.
	var static_verbs: Array = []
	var tested := 0
	for verb in ClipMap.REQUIRED_COMBAT:
		var clip := ClipMap.clip_for(verb)
		if clip == "":
			continue
		tested += 1
		if not _moves(ap, skel, clip):
			static_verbs.append(verb)
	_ok(static_verbs.is_empty(), "mapped_clips_animate",
		"%d mapped verbs played, static=%s" % [tested, str(static_verbs)])
	_ok(tested == cov["have"], "tested_matches_coverage", "%d tested vs %d claimed" % [tested, cov["have"]])

	print("CLIPTEST SUMMARY pass=%d fail=%d" % [_pass, _fail])
	print("CLIPTEST RESULT " + ("ALL_PASS" if _fail == 0 else "FAILURES"))
	get_tree().quit(0 if _fail == 0 else 1)


## Plays `clip` and reports whether the skeleton's bone global poses change between two times.
func _moves(ap: AnimationPlayer, skel: Skeleton3D, clip: String) -> bool:
	var an: Animation = ap.get_animation(clip)
	if an.get_track_count() == 0:
		return false
	ap.play(clip)
	ap.seek(0.0, true)
	skel.force_update_all_bone_transforms()
	var a: Array = []
	for i in skel.get_bone_count():
		a.append(skel.get_bone_global_pose(i))
	ap.seek(an.length * 0.5, true)
	skel.force_update_all_bone_transforms()
	var mx := 0.0
	for i in skel.get_bone_count():
		mx = maxf(mx, a[i].origin.distance_to(skel.get_bone_global_pose(i).origin))
	return mx > 0.0005


## Collects the rig nodes. Returns them in an Array because GDScript passes objects by handle but
## cannot write back through typed out-parameters -- the first version of this function silently
## found nothing and reported bones=-1 on a file that has 65.
func _walk(n: Node, skel: Skeleton3D, ap: AnimationPlayer) -> void:
	if skel != null and ap != null:
		return
	if n is Skeleton3D and skel == null:
		_skel_hit = n
	if n is AnimationPlayer and ap == null:
		_ap_hit = n
	for c in n.get_children():
		_walk(c, skel, ap)
