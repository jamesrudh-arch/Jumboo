extends SceneTree
## Regression guard for B-19: a rig can be correct at bind pose and destroyed by the clip it plays.
##
## Every previous check asserted that poses were WRITTEN, never that the deformed body was still
## body-shaped. This one computes skinned vertex positions - the same arithmetic the GPU does -
## after playing a real gameplay clip, and fails if the body is not within human proportions.
##
## The threshold is generous on purpose. It is not a style check; it catches a 2 m spike and a
## collapsed speck, which are the two failures actually observed.
const MODELS := ["readyplayer", "soldier", "michelle", "xbot"]
## Preferred clips, plus a fallback to whatever the rig actually ships, so a rig with a different
## clip vocabulary is still tested instead of silently reporting NO_CLIP and passing.
const CLIPS := ["Walk_Loop", "Idle_Loop", "Jog_Fwd_Loop"]
## A human is 1.3-2.1 m tall and well under 1.3 m wide through the arms when walking or idling.
const MAX_WIDTH := 1.35
const MIN_HEIGHT := 1.2
const MAX_HEIGHT := 2.15

func _initialize() -> void:
	var fails := 0
	for m in MODELS:
		var sc = load("res://sim/skinned_character.gd").load_file(
			"res://assets_skinned/%s.levmsk" % m)
		if sc == null:
			print("SKINEXT %s LOAD_FAILED" % m)
			fails += 1
			continue
		var to_test: Array = []
		for clip in CLIPS:
			if sc.has_clip(clip):
				to_test.append(clip)
		if to_test.is_empty():
			var avail: PackedStringArray = sc.clip_names()
			var picked := 0
			for nm in avail:
				if nm.to_lower().contains("tpose") or nm.to_lower().contains("t_pose"):
					continue
				to_test.append(nm)
				picked += 1
				if picked >= 3:
					break
		for clip in to_test:
			var ext := _extent(sc, clip)
			var ok: bool = (ext.x <= MAX_WIDTH and ext.y >= MIN_HEIGHT
				and ext.y <= MAX_HEIGHT and ext.z <= 1.35)
			if not ok:
				fails += 1
			print("SKINEXT %s %-8s w=%.2f h=%.2f d=%.2f %s" % [m, clip, ext.x, ext.y, ext.z,
				"PASS" if ok else "FAIL"])
	print("SKINEXT RESULT %s fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(0 if fails == 0 else 1)


func _extent(sc, clip: String) -> Vector3:
	sc.play(clip)
	for i in 10:
		sc.advance(1.0 / 60.0)
	var skel: Skeleton3D = sc.skeleton
	var skin: Skin = sc.rig.skin
	# Bone globals are computed here rather than read from `get_bone_global_pose()`.
	#
	# Under the dummy renderer that call returns the pose from the last ENGINE frame, and a SceneTree
	# script never runs one, so it returns the same stale transform for every sample - which made an
	# earlier version of this file report all three clips as identical. The LOCAL poses written by
	# `advance()` are correct and do vary, so the global chain is rebuilt from them. This is the same
	# arithmetic the skinning shader performs.
	var n: int = skel.get_bone_count()
	var glob: Array[Transform3D] = []
	glob.resize(n)
	for j in n:
		var local := Transform3D(Basis(skel.get_bone_pose_rotation(j)).scaled(
			skel.get_bone_pose_scale(j)), skel.get_bone_pose_position(j))
		var par: int = skel.get_bone_parent(j)
		glob[j] = glob[par] * local if par >= 0 and par < j else local
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	for si in sc.rig.surfaces.size():
		var am: ArrayMesh = sc.rig.ameshes[si]
		if am == null:
			continue
		var arr: Array = am.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var step: int = maxi(1, verts.size() / 300)
		for v in range(0, verts.size(), step):
			var acc := Vector3.ZERO
			for k in 4:
				var bi: int = bones[v * 4 + k]
				var w: float = weights[v * 4 + k]
				if w <= 0.0 or bi >= n:
					continue
				acc += ((glob[bi] * skin.get_bind_pose(bi)) * verts[v]) * w
			acc *= sc.model_scale
			lo = Vector3(minf(lo.x, acc.x), minf(lo.y, acc.y), minf(lo.z, acc.z))
			hi = Vector3(maxf(hi.x, acc.x), maxf(hi.y, acc.y), maxf(hi.z, acc.z))
	return hi - lo
