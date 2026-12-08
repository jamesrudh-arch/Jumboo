extends SceneTree
## Per-rig unit and axis facts. A rig can be wrong BEFORE any animation: michelle and xbot measure
## 2 cm tall at rest, and soldier measures 0.42 m tall with a 1.81 m horizontal span - a Z-up body.
func _initialize() -> void:
	for m in ["readyplayer", "soldier", "michelle", "xbot"]:
		var sc = load("res://sim/skinned_character.gd").load_file(
			"res://assets_skinned/%s.levmsk" % m)
		if sc == null:
			continue
		var skel: Skeleton3D = sc.skeleton
		# bone chain extent in RIG UNITS (global rest)
		var blo := Vector3(1e9, 1e9, 1e9)
		var bhi := Vector3(-1e9, -1e9, -1e9)
		for b in skel.get_bone_count():
			var o: Vector3 = skel.get_bone_global_rest(b).origin
			blo = Vector3(minf(blo.x, o.x), minf(blo.y, o.y), minf(blo.z, o.z))
			bhi = Vector3(maxf(bhi.x, o.x), maxf(bhi.y, o.y), maxf(bhi.z, o.z))
		# mesh extent in RAW VERTEX units
		var mlo := Vector3(1e9, 1e9, 1e9)
		var mhi := Vector3(-1e9, -1e9, -1e9)
		for si in sc.rig.ameshes.size():
			var am: ArrayMesh = sc.rig.ameshes[si]
			if am == null:
				continue
			var arr: Array = am.surface_get_arrays(0)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v in verts:
				mlo = Vector3(minf(mlo.x, v.x), minf(mlo.y, v.y), minf(mlo.z, v.z))
				mhi = Vector3(maxf(mhi.x, v.x), maxf(mhi.y, v.y), maxf(mhi.z, v.z))
		var be := bhi - blo
		var me := mhi - mlo
		var ratio := Vector3(me.x / maxf(be.x, 1e-6), me.y / maxf(be.y, 1e-6),
			me.z / maxf(be.z, 1e-6))
		print("UNITS %-12s scale=%.3f bones=[%.1f %.1f %.1f] mesh=[%.2f %.2f %.2f] ratio=[%.2f %.2f %.2f]"
			% [m, sc.model_scale, be.x, be.y, be.z, me.x, me.y, me.z, ratio.x, ratio.y, ratio.z])
		# which axis is "tall" for each?
		print("UNITS %-12s tall: bones=%s mesh=%s" % [m, _axis(be), _axis(me)])
	quit()


func _axis(e: Vector3) -> String:
	if e.y >= e.x and e.y >= e.z:
		return "Y"
	if e.z >= e.x and e.z >= e.y:
		return "Z"
	return "X"
