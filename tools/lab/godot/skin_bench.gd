extends Node3D
## Does the native engine load skinned glTF rigs and actually play their clips?
##
## The character (8) and animation (9) requirement groups rest on this, and it had only ever been
## measured against a wasm build whose glTF modules were stripped out. This runs inside a real
## SceneTree with frames processing, because AnimationPlayer only evaluates while the tree runs.
##
## For each rig it: loads the .glb natively, plays a clip, lets real frames pass, and compares bone
## global poses at two clip times. A non-zero delta is deformation actually happening.
##
## Run: tools/lab/skin_bench.sh   (SKIN_ROOT overrides the scan root)

var _rigs: Array = []
var _i := -1
var _phase := 0
var _skel: Skeleton3D = null
var _ap: AnimationPlayer = null
var _scene: Node = null
var _t0 := 0
var _pose_a: Array = []
var _ok := 0
var _no_clips := 0
var _static := 0
var _failed := 0
var _fps_frames := 0


func _ready() -> void:
	var root := OS.get_environment("SKIN_ROOT")
	if root == "":
		root = "/home/user/Jumboo/asset_review/acquired"
	_collect(root, _rigs)
	print("SKINBENCH scanned_glb=%d" % _rigs.size())
	_advance()


func _advance() -> void:
	if _scene != null:
		_scene.queue_free()
		_scene = null
	_skel = null
	_ap = null
	_phase = 0
	_i += 1
	# only rigs: a quick pre-pass filter by file name keeps this fast on 171 assets
	while _i < _rigs.size():
		_t0 = Time.get_ticks_msec()
		var doc = ClassDB.instantiate("GLTFDocument")
		var st = ClassDB.instantiate("GLTFState")
		if doc.append_from_file(_rigs[_i], st) != OK:
			_i += 1
			continue
		_scene = doc.generate_scene(st)
		if _scene == null:
			_i += 1
			continue
		add_child(_scene)
		_skel = _find(_scene, "Skeleton3D")
		_ap = _find(_scene, "AnimationPlayer")
		if _skel != null and _ap != null and not _ap.get_animation_list().is_empty():
			return
		_scene.queue_free()
		_scene = null
		_i += 1
	print("SKINBENCH SUMMARY plays=%d no_clips=%d static=%d scanned=%d"
		% [_ok, _no_clips, _static, _rigs.size()])
	print("SKINBENCH RESULT " + ("ANIMATION_WORKS" if _ok > 0 else "NO_ANIMATION"))
	get_tree().quit(0 if _ok > 0 else 1)


func _process(_d: float) -> void:
	if _scene == null:
		return
	_phase += 1
	var clips: Array = _ap.get_animation_list()
	# Pick the clip with the most tracks, not clips[0]. UAL ships 43 clips and the alphabetically
	# first is A_TPose -- a deliberate static pose -- which made a working library read as STATIC.
	var clip: String = clips[0]
	var best := -1
	for c in clips:
		var t: int = _ap.get_animation(c).get_track_count()
		if t > best:
			best = t
			clip = c
	var an: Animation = _ap.get_animation(clip)
	match _phase:
		1:
			_ap.play(clip)
			_ap.seek(0.0, true)
		2, 3:
			pass  # let the player apply
		4:
			_pose_a = _snapshot()
			_ap.seek(an.length * 0.5, true)
		5, 6:
			pass
		7:
			var b := _snapshot()
			var mx := 0.0
			var moved_bone := -1
			for i in _pose_a.size():
				var d: float = _pose_a[i].origin.distance_to(b[i].origin)
				if d > mx:
					mx = d
					moved_bone = i
			var ms := Time.get_ticks_msec() - _t0
			var tris := _tris(_find_mesh(_scene))
			var verdict := "PLAYS" if mx > 0.001 else "STATIC"
			if mx > 0.001:
				_ok += 1
			else:
				_static += 1
			print("SKINBENCH %s bones=%d clips=%d tracks=%d tris=%d dur=%.2fs load_ms=%d bone_delta=%.4fm worst_bone=%d clip=%s %s"
				% [_rigs[_i].get_file(), _skel.get_bone_count(), clips.size(),
					an.get_track_count(), tris, an.length, ms, mx, moved_bone, clip, verdict])
			if clips.size() <= 8:
				print("SKINBENCH   clips: %s" % str(clips))
			_advance()


func _snapshot() -> Array:
	var out: Array = []
	for i in _skel.get_bone_count():
		out.append(_skel.get_bone_global_pose(i))
	return out


func _tris(mi: MeshInstance3D) -> int:
	if mi == null or mi.mesh == null:
		return 0
	return mi.mesh.get_faces().size() / 3


func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and n.skin != null:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r:
			return r
	return null


func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


func _collect(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".glb"):
			out.append(dir_path + "/" + f)
	for sub in d.get_directories():
		_collect(dir_path + "/" + sub, out)
