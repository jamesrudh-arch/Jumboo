extends SceneTree

var SavePaths: Node
## Objective deformation probe.
##
## Renders nothing and asserts nothing about beauty. It measures, per clip and per sampled time,
## how far each bone's deformed vertices sit from that bone's POSED segment. A correctly skinned
## limb keeps its surface a roughly constant distance from its own bone through the whole pose
## range; a drifting or collapsing limb shows the distance blowing up or the verts migrating to a
## different bone's neighbourhood.
##
## Usage:
##   MODEL=res://assets/models/marcus_hero.glb \
##   CLIPS=ual_Idle_Loop,ual_Walk_Loop,ual_Punch_Cross \
##   SAMPLES=6 PROBE_OUT=/tmp/probe.json \
##   godot --headless --path game --script res://tests/deform_probe.gd
##
## Emits one JSON report plus a human-readable summary line per clip.

const BONES := [
	"mixamorig_LeftShoulder", "mixamorig_LeftArm", "mixamorig_LeftForeArm",
	"mixamorig_LeftHand", "mixamorig_RightArm", "mixamorig_RightForeArm",
	"mixamorig_RightHand",
	# Controls. The legs and torso already deform correctly in the original asset, so they must
	# score well here. If they do not, the probe itself is wrong.
	"mixamorig_LeftUpLeg", "mixamorig_LeftLeg", "mixamorig_LeftFoot",
	"mixamorig_Spine1", "mixamorig_Spine2",
]

var _f := 0
var _rp: Node3D
var _sk: Skeleton3D
var _ap: AnimationPlayer
var _mi: MeshInstance3D
var _report := {"model": "", "clips": {}}
var _bone_len_cache := {}

func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var src := OS.get_environment("MODEL")
	if src.is_empty(): src = "res://assets/models/marcus_hero.glb"
	_report["model"] = src
	_rp = (load(src) as PackedScene).instantiate() as Node3D
	root.add_child(_rp)
	_sk = _rp.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_ap = _rp.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_mi = _rp.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	print("PROBE model=%s bones=%d clips=%d" % [src, _sk.get_bone_count(), _ap.get_animation_list().size()])

## All skinned surfaces, kept separate.
##
## The mesh is split one surface per material, so reading only surface 0 measures whichever
## material sorts first and reports zero vertices for most bones. Each surface is carried as its
## own vertex/bones/weights triple: concatenating them would break index alignment whenever two
## surfaces have different influences-per-vertex.
func _rest_array() -> Array:
	var out: Array = []
	for s in _mi.mesh.get_surface_count():
		var arr := _mi.mesh.surface_get_arrays(s)
		if arr.size() <= Mesh.ARRAY_WEIGHTS:
			continue
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		if v.is_empty() or b.is_empty() or w.is_empty():
			continue
		var per := b.size() / v.size()
		if per <= 0:
			continue
		out.append({"v": v, "b": b, "w": w, "per": per})
	return out

## Bind matrices, resolved BY NAME.
##
## Godot imports glTF skins with named binds: get_bind_bone() returns -1 for every one of the 52
## binds, so index-based resolution silently yields 52 identity matrices and any deformation maths
## built on it measures nothing. The names resolve 52/52, so resolve them explicitly and return the
## bone index alongside each matrix.
func _skin_matrices() -> Array:
	var skin := _mi.skin
	var out := []
	for bi in skin.get_bind_count():
		var idx := -1
		var nm := skin.get_bind_name(bi)
		if nm != &"":
			idx = _sk.find_bone(nm)
		if idx < 0:
			idx = skin.get_bind_bone(bi)
		if idx >= 0 and idx < _sk.get_bone_count():
			out.append({"idx": idx, "m": _sk.get_bone_global_pose(idx) * skin.get_bind_pose(bi)})
		else:
			out.append({"idx": -1, "m": Transform3D.IDENTITY})
	return out

## Median / p90 distance from each vertex to a bone segment, for the vertices that bone dominates.
func _measure(mats: Array, arr: Dictionary, bone_idx: int, seg_a: Vector3, seg_b: Vector3) -> Dictionary:
	var v: PackedVector3Array = arr["v"]
	var b: PackedInt32Array = arr["b"]
	var w: PackedFloat32Array = arr["w"]
	var per: int = arr["per"]
	var d: Array[float] = []
	var i := 0
	while i < v.size():
		# Dominant influence for this vertex.
		var best_w := 0.0
		var best_j := -1
		for k in per:
			var ww := w[i * per + k]
			if ww > best_w:
				best_w = ww
				best_j = b[i * per + k]
		if best_j >= 0 and mats[best_j]["idx"] == bone_idx:
			var acc := Vector3.ZERO
			for k in per:
				var ww := w[i * per + k]
				if ww > 0.0:
					acc += ((mats[b[i * per + k]]["m"] as Transform3D) * v[i]) * ww
			d.append(acc.distance_to(Geometry3D.get_closest_point_to_segment(acc, seg_a, seg_b)))
		i += 1
	if d.is_empty():
		return {"n": 0}
	return {"n": d.size(), "d": d}

## True bone length.
##
## Skeleton3D exposes no bone-length getter, and the rest basis is a unit rotation, so
## (basis * UP).length() is always 1.0 -- measuring against that produces a 1 m "bone" and makes
## every distance meaningless. The length is recoverable from the rest hierarchy: a child's rest
## origin is its offset from its parent's head, i.e. the parent's length along the bone.
func _bone_length(idx: int) -> float:
	if _bone_len_cache.has(idx):
		return _bone_len_cache[idx]
	var best := 0.0
	for c in _sk.get_bone_children(idx):
		var d := (_sk.get_bone_rest(c).origin as Vector3).length()
		if d > 0.0001:
			best = d
			break
	if best <= 0.0:
		# Leaf bone: mirror its parent's length so the segment stays anatomically shaped.
		var par := _sk.get_bone_parent(idx)
		best = 0.02 if par < 0 else _bone_length(par) * 0.6
	_bone_len_cache[idx] = best
	return best

## Rest-pose baseline: the same measurement with no animation applied.
func _rest_baseline(mats: Array, surfaces: Array) -> Dictionary:
	var out := {}
	for bn in BONES:
		var idx := _sk.find_bone(bn)
		if idx < 0: continue
		var gt := _sk.get_bone_global_pose(idx)
		var seg_a := gt.origin
		var seg_b := gt * Vector3(0.0, _bone_length(idx), 0.0)
		var pooled: Array[float] = []
		for suf in surfaces:
			var m := _measure(mats, suf, idx, seg_a, seg_b)
			if m["n"] > 0:
				pooled.append_array(m["d"])
		if not pooled.is_empty():
			pooled.sort()
			out[bn] = pooled[pooled.size() / 2]
	return out

func _run_clip(clip: String) -> void:
	var anim := _ap.get_animation(clip)
	if anim == null:
		print("PROBE MISSING %s" % clip)
		return
	var samples := int(OS.get_environment("SAMPLES"))
	if samples <= 0: samples = 6
	var surfaces := _rest_array()
	# Rest baseline: clear the animation so the skeleton sits in its bind pose.
	_ap.stop()
	_sk.reset_bone_poses()
	var rest_mats := _skin_matrices()
	var rest := _rest_baseline(rest_mats, surfaces)
	var rec := {"length": snappedf(anim.length, 0.0001), "samples": []}
	for s in samples:
		# Sample across the clip, including the wrap point for loops but never only the ends.
		var t := anim.length * float(s) / float(samples)
		_ap.play(clip)
		_ap.seek(t, true)
		_ap.advance(0.0)
		var mats := _skin_matrices()
		var row := {"t": snappedf(t, 0.0001), "bones": {}}
		for bn in BONES:
			var idx := _sk.find_bone(bn)
			if idx < 0: continue
			var gt := _sk.get_bone_global_pose(idx)
			# Bone segment in model space: head at origin, tail along the bone's own Y axis.
			var seg_a := gt.origin
			var seg_b := gt * Vector3(0.0, _bone_length(idx), 0.0)
			# Pool the RAW distances across surfaces, then take one median. Taking a median of
			# per-surface medians is not the median of the population: a 64-vertex eyeball surface
			# weighs as much as a 21,849-vertex body surface and skews the number badly.
			var pooled: Array[float] = []
			for suf in surfaces:
				var m := _measure(mats, suf, idx, seg_a, seg_b)
				if m["n"] > 0:
					pooled.append_array(m["d"])
			if not pooled.is_empty():
				pooled.sort()
				row["bones"][bn] = {
					"n": pooled.size(),
					"med": snappedf(pooled[pooled.size() / 2], 0.0001),
					"p90": snappedf(pooled[int(pooled.size() * 0.9)], 0.0001),
					"max": snappedf(pooled[pooled.size() - 1], 0.0001),
				}
		rec["samples"].append(row)
	_report["clips"][clip] = rec
	# Stability: how much each bone's surface-to-bone distance changes from REST.
	# Raw distance is dominated by anatomy (a torso sits ~0.14 m from its spine), so it cannot
	# gate anything. The ratio is what matters: a correctly deforming limb holds its surface at a
	# constant offset from its own bone; a drifting or collapsing one changes it.
	var worst_ratio := 0.0
	var worst_bone := ""
	var table := {}
	for row in rec["samples"]:
		for bn in row["bones"]:
			if not rest.has(bn) or rest[bn] < 0.02:
				continue
			var r: float = float(row["bones"][bn]["med"]) / float(rest[bn])
			var dev := absf(r - 1.0)
			if not table.has(bn):
				table[bn] = []
			table[bn].append(dev)
			if dev > worst_ratio:
				worst_ratio = dev
				worst_bone = bn
	rec["stability"] = {}
	for bn in table:
		var arr2: Array = table[bn]
		arr2.sort()
		rec["stability"][bn] = snappedf(arr2[arr2.size() - 1], 0.0001)
	print("PROBE %-24s len=%.2f worst_drift=%.3f (%s)" % [clip, anim.length, worst_ratio, worst_bone.replace("mixamorig_", "")])

func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	var clips := OS.get_environment("CLIPS")
	if clips.is_empty():
		clips = "ual_Idle_Loop,ual_Walk_Loop,ual_Run_Loop,ual_Punch_Cross"
	for c in clips.split(","):
		_run_clip(c.strip_edges())
	var out := OS.get_environment("PROBE_OUT")
	if out.is_empty(): out = "/tmp/probe.json"
	var fa := FileAccess.open(out, FileAccess.WRITE)
	fa.store_string(JSON.stringify(_report, "  "))
	fa.close()
	print("PROBE wrote %s" % out)
	quit(0)
	return true
