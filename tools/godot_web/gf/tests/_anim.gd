extends SceneTree
## Compare per-bone animated pose against rest for each rig: joint count, root motion, and how far the
## animated bone extent departs from the rest bone extent. Isolates skinning from skeleton animation.
func _initialize() -> void:
	for m in ["readyplayer", "soldier", "michelle", "xbot"]:
		var sc = load("res://sim/skinned_character.gd").load_file("res://assets_skinned/%s.levmsk" % m)
		var sk: Skeleton3D = sc.skeleton
		var clip: String = "Walk_Loop" if sc.has_clip("Walk_Loop") else sc.clip_names()[0]
		sc.play(clip)
		for i in 30:
			sc.advance(0.016)
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for j in sk.get_bone_count():
			var p := sk.get_bone_global_pose(j).origin
			lo = lo.min(p)
			hi = hi.max(p)
		print("ANIM %-12s clip=%s bones=%d root=%s pose_extent=%s" % [m, clip,
			sk.get_bone_count(), str(sk.get_bone_global_pose(0).origin.snappedf(0.01)).replace(" ", ""),
			str((hi - lo).snappedf(0.01)).replace(" ", "")])
	quit()
