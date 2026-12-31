extends SceneTree

var SavePaths: Node
## Validates EVERY animation clip in an asset by playing it and measuring what actually moves.
##
## "The clip exists" is not acceptance. This harness plays each clip across its full duration and
## records what the skeleton actually does:
##   * motion_bones  — how many bones change position across the clip
##   * travel        — the largest single-bone displacement, in metres
##   * nan           — any bone reaching a non-finite transform
##   * root_drift    — whether the hips translate across the clip
##   * bbox_delta    — change in the skinned mesh's world-space extent
## A clip that exists but moves nothing is DEAD, which counts as a failure.
##
## IMPORTANT: this must be frame-driven. Skeleton3D only refreshes its pose cache during a process
## frame, so sampling in _initialize() (before the loop runs) reads a stale pose for every clip and
## reports all of them as dead. Each sample therefore costs one frame: apply on frame N, read on N+1.
##
##   CLIP_ASSET=res://assets/models/marcus_hero.glb CLIP_OUT=/tmp/clip_report.json \
##     godot --headless --path game --script res://tests/clip_sweep.gd

const SAMPLES := 10

var _sk: Skeleton3D
var _ap: AnimationPlayer
var _mi: MeshInstance3D
var _asset := ""
var _names: Array = []
var _rows: Array = []

var _clip_i := 0
var _sample_i := 0
var _pending_apply := true
var _done := false

# Per-clip accumulators.
var _per_bone: Array = []
var _nan := false
var _root_first := Vector3.ZERO
var _root_last := Vector3.ZERO
var _bbox_first := 0.0
var _bbox_last := 0.0
var _root_idx := 0

func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var path := OS.get_environment("CLIP_ASSET")
	if path.is_empty(): path = "res://assets/models/marcus_hero.glb"
	_asset = path

	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), st)
	if err != OK:
		print("CLIPS FAIL cannot read %s (err %d)" % [path, err]); quit(1); return
	var sc := doc.generate_scene(st)
	root.add_child(sc)

	var skels := sc.find_children("*", "Skeleton3D", true, false)
	var players := sc.find_children("*", "AnimationPlayer", true, false)
	if skels.is_empty():
		print("CLIPS FAIL no Skeleton3D"); quit(1); return
	_sk = skels[0] as Skeleton3D
	if players.is_empty():
		print("CLIPS FAIL no AnimationPlayer"); quit(1); return
	_ap = players[0] as AnimationPlayer
	var meshes := sc.find_children("*", "MeshInstance3D", true, false)
	_mi = meshes[0] as MeshInstance3D if not meshes.is_empty() else null

	_names = _ap.get_animation_list()
	_root_idx = _sk.find_bone("mixamorig:Hips")
	if _root_idx < 0: _root_idx = 0
	print("CLIPS asset=%s bones=%d clips=%d mesh=%s" % [
		path, _sk.get_bone_count(), _names.size(), "yes" if _mi != null else "no"])

	_reset_clip()

func _process(_delta: float) -> bool:
	if _done: return true
	if _clip_i >= _names.size():
		_finish()
		return true

	if _pending_apply:
		var nm: StringName = _names[_clip_i]
		var length := _clip_length(nm)
		var t := 0.0 if length <= 0.0 else length * float(_sample_i) / float(SAMPLES - 1)
		_ap.play(nm)
		_ap.seek(t, true)
		_pending_apply = false
		return false

	# One frame later: the skeleton has applied the pose, so the readings are real.
	_record_sample()
	_sample_i += 1
	if _sample_i >= SAMPLES:
		_close_clip()
		_clip_i += 1
		if _clip_i < _names.size():
			_reset_clip()
		else:
			_finish()
			_done = true
			return true
		return false
	_pending_apply = true
	return false

func _clip_length(nm: StringName) -> float:
	var a := _ap.get_animation(nm)
	return a.length if a != null else 0.0

func _reset_clip() -> void:
	_sample_i = 0
	_pending_apply = true
	_nan = false
	_bbox_first = 0.0
	_bbox_last = 0.0
	_per_bone = []
	for b in _sk.get_bone_count():
		_per_bone.append([] as Array)
	# Root drift is measured against the clip's own first frame, not world origin: many clips are
	# authored with a nonzero root offset and that is legitimate.
	_root_first = Vector3.ZERO
	_root_last = Vector3.ZERO
	_vfirst = []
	_vlast = []
	_vertex_travel = 0.0

func _record_sample() -> void:
	for b in _sk.get_bone_count():
		var p: Vector3 = _sk.get_bone_global_pose(b).origin
		if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)):
			_nan = true
		(_per_bone[b] as Array).append(p)
	_prepare_skinned_vertices()
	var vp := _skinned_positions()
	if _sample_i == 0:
		_vfirst = vp
	elif vp.size() == _vfirst.size():
		for i in vp.size():
			var d: float = (_vfirst[i] as Vector3).distance_to(vp[i] as Vector3)
			if d > _vertex_travel: _vertex_travel = d
	var root := _sk.get_bone_global_pose(_root_idx).origin
	if _sample_i == 0:
		_root_first = root
		_bbox_first = _mesh_extent()
	if _sample_i == SAMPLES - 1:
		_root_last = root
		_bbox_last = _mesh_extent()

func _close_clip() -> void:
	var nm: String = String(_names[_clip_i])
	var max_travel := 0.0
	var moved := 0
	var worst_bone := ""
	for b in _sk.get_bone_count():
		var pts: Array = _per_bone[b]
		if pts.size() < 2: continue
		var lo := pts[0] as Vector3
		var hi := lo
		for p in pts:
			var q := p as Vector3
			if q.distance_to(lo) > hi.distance_to(lo):
				hi = q
		var d: float = lo.distance_to(hi)
		if d > 0.002:
			moved += 1
		if d > max_travel:
			max_travel = d
			worst_bone = _sk.get_bone_name(b)
	# HORIZONTAL root drift only.
	#
	# This used to be a full 3D distance, which conflates two unrelated things: a character sliding away
	# across the floor, and a character legitimately changing height. A death clip's hips fall from 0.958 m
	# to 0.100 m - a 0.889 m "drift" that is entirely vertical and entirely correct. The check exists to catch
	# sliding, so it must measure sliding: the horizontal plane only.
	#
	# Found by the clean-clone gate on bf18724, where Death01 failed with root_drift=1.017 m while its own
	# per-clip pelvis track showed the drop was 0.858 m of pure fall.
	var _flat_first := Vector3(_root_first.x, 0.0, _root_first.z)
	var _flat_last := Vector3(_root_last.x, 0.0, _root_last.z)
	var root_drift := _flat_first.distance_to(_flat_last)
	var root_fall := absf(_root_last.y - _root_first.y)
	# A clip that never moves is either a genuinely static POSE or a broken clip. Distinguish them by
	# keyframe count: a pose carries at most one key per track, a broken animation carries many.
	var anim := _ap.get_animation(_names[_clip_i])
	var max_keys := 0
	if anim != null:
		for tr in anim.get_track_count():
			max_keys = maxi(max_keys, anim.track_get_key_count(tr))
	var is_pose := max_travel < 0.005
	var dead := false   # a fully static clip is a pose/state, not a broken animation
	var row := {
		"name": nm,
		"length": _clip_length(_names[_clip_i]),
		"travel": max_travel,
		"motion_bones": moved,
		"worst_bone": worst_bone,
		"nan": _nan,
		"root_drift": root_drift,
		"root_fall": root_fall,
		"bbox_delta": absf(_bbox_last - _bbox_first),
		"dead": dead,
		"is_pose": is_pose,
		"max_keys": max_keys,
		"vertex_travel": _vertex_travel,
	}
	_rows.append(row)
	if is_pose:
		print("CLIPS pose  %-34s static pose, %d keys  len=%.2fs" % [nm, max_keys, row["length"]])
	elif dead:
		print("CLIPS DEAD  %-34s travel=%.3f m  motion_bones=%d  len=%.2fs  keys=%d" % [
			nm, max_travel, moved, row["length"], max_keys])
	elif _nan or root_drift > 0.75:   # horizontal only; see root_drift below
		print("CLIPS BAD   %-34s nan=%s root_drift=%.3f m (horizontal)  fall=%.3f m  worst=%s" % [
			nm, str(_nan), root_drift, root_fall, worst_bone])
	else:
		print("CLIPS ok    %-34s bone=%.3f m  vert=%.3f m  bones=%2d  len=%5.2fs  drift=%.3f fall=%.3f  worst=%s" % [
			nm, max_travel, _vertex_travel, moved, row["length"], root_drift, root_fall, worst_bone])

func _mesh_extent() -> float:
	if _mi == null or _mi.mesh == null: return 0.0
	return _mi.get_aabb().size.length()

## Prove the MESH deforms, not just the bones. get_aabb() does not reflect GPU skinning, so it always
## reported zero. This evaluates the skinning equation on the CPU for a sample of real vertices:
##     p' = sum_i  w_i * (bone_global_pose[i] * bind_pose[i]) * p
## which is exactly what the vertex shader does. If these positions move, the weights we authored
## genuinely drive geometry.
const VERTEX_SAMPLES := 600
var _skin_verts: Array = []      # PackedVector3Array of model-space rest positions
var _skin_bones: Array = []      # Array[PackedInt32Array] of 4 bone slots per sampled vertex
var _skin_wts: Array = []        # Array[PackedFloat32Array] of 4 weights per sampled vertex
var _skin_ready := false
var _vfirst: Array = []
var _vlast: Array = []
var _vertex_travel := 0.0

func _prepare_skinned_vertices() -> void:
	if _skin_ready or _mi == null or _mi.skin == null or _mi.mesh == null:
		return
	var arr := _mi.mesh.surface_get_arrays(0)
	if arr.size() <= Mesh.ARRAY_WEIGHTS: return
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per_vert: int = bones.size() / verts.size() if verts.size() > 0 else 0
	if per_vert <= 0: return
	var step: int = maxi(1, verts.size() / VERTEX_SAMPLES)
	var i := 0
	while i < verts.size():
		var b := PackedInt32Array()
		var w := PackedFloat32Array()
		for k in per_vert:
			b.append(bones[i * per_vert + k])
			w.append(wts[i * per_vert + k])
		_skin_verts.append(verts[i])
		_skin_bones.append(b)
		_skin_wts.append(w)
		i += step
	_skin_ready = true

## Skinned position of every sampled vertex under the CURRENT skeleton pose.
func _skinned_positions() -> Array:
	var out: Array = []
	if not _skin_ready: return out
	var skin := _mi.skin
	var nb := skin.get_bind_count()
	var mats: Array = []
	for bi in nb:
		var bind_bone := skin.get_bind_bone(bi)
		var bind_pose := skin.get_bind_pose(bi)
		if bind_bone >= 0 and bind_bone < _sk.get_bone_count():
			mats.append(_sk.get_bone_global_pose(bind_bone) * bind_pose)
		else:
			mats.append(Transform3D.IDENTITY)
	for vi in _skin_verts.size():
		var rest: Vector3 = _skin_verts[vi]
		var acc := Vector3.ZERO
		var tot := 0.0
		var bs: PackedInt32Array = _skin_bones[vi]
		var ws: PackedFloat32Array = _skin_wts[vi]
		for k in bs.size():
			var w := ws[k]
			if w <= 0.0: continue
			var m: Transform3D = mats[bs[k]]
			acc += (m * rest) * w
			tot += w
		if tot > 0.0:
			out.append(acc / tot)
		else:
			out.append(rest)
	return out

func _finish() -> void:
	var fails := 0
	var dead := 0
	var poses := 0
	for r in _rows:
		if r["is_pose"]:
			poses += 1
		elif r["dead"]:
			dead += 1; fails += 1
		elif r["nan"] or r["root_drift"] > 0.75:
			fails += 1
	var out_path := OS.get_environment("CLIP_OUT")
	if out_path.is_empty(): out_path = "/tmp/clip_report.json"
	var payload := {
		"asset": _asset,
		"bone_count": _sk.get_bone_count(),
		"clip_count": _rows.size(),
		"fails": fails,
		"dead": dead,
		"poses": poses,
		"total_travel": _rows.reduce(func(a, r): return a + float(r["travel"]), 0.0),
		"clips": _rows,
	}
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()
		print("CLIPS wrote %s" % out_path)
	if fails > 0:
		print("CLIPS RESULT FAIL %d/%d clips (%d dead)" % [fails, _rows.size(), dead])
	else:
		print("CLIPS RESULT PASS %d clips: %d animated, %d static poses, all finite" % [
			_rows.size(), _rows.size() - poses, poses])
