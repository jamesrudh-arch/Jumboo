extends SceneTree
## Independent trace: is a rig broken at REST, or only once animated?
## Reports the skinned extent with no animation applied, then with animation, plus per-joint drift of
## the computed global transform away from the rest global.

func _initialize() -> void:
	for m in ["readyplayer", "soldier", "michelle", "xbot"]:
		var sc = load("res://sim/skinned_character.gd").load_file(
			"res://assets_skinned/%s.levmsk" % m)
		if sc == null:
			continue
		var skel: Skeleton3D = sc.skeleton
		var rest_ext := _extent(sc)
		var clips: PackedStringArray = sc.clip_names()
		var pick := ""
		for nm in clips:
			if nm.to_lower().contains("walk"):
				pick = nm
				break
		if pick == "" and clips.size() > 0:
			pick = clips[0]
		sc.play(pick)
		for i in 10:
			sc.advance(1.0 / 60.0)
		var anim_ext := _extent(sc)
		print("TRACE %-12s rest=[%.2f x %.2f x %.2f] anim(%s)=[%.2f x %.2f x %.2f]" % [
			m, rest_ext.x, rest_ext.y, rest_ext.z, pick,
			anim_ext.x, anim_ext.y, anim_ext.z])
	quit()


func _globals(sc) -> Array:
	var skel: Skeleton3D = sc.skeleton
	var n: int = skel.get_bone_count()
	var g: Array[Transform3D] = []
	g.resize(n)
	for j in n:
		var local := Transform3D(Basis(skel.get_bone_pose_rotation(j)).scaled(
			skel.get_bone_pose_scale(j)), skel.get_bone_pose_position(j))
		var p: int = skel.get_bone_parent(j)
		g[j] = g[p] * local if p >= 0 and p < j else local
	return g


func _extent(sc) -> Vector3:
	var skel: Skeleton3D = sc.skeleton
	var skin: Skin = sc.rig.skin
	var glob := _globals(sc)
	var n: int = skel.get_bone_count()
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
		var step: int = maxi(1, verts.size() / 400)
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
