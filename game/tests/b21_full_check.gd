extends SceneTree
## B-21 acceptance instrument. Measures BOTH arms independently across the whole cycle, then also runs
## the rig's OWN native walk with no retargeting involved, so a retarget-only fix cannot hide a rig
## that is still broken on its own terms.
##
## Manual parent-before-child composition throughout: get_bone_global_pose() returns a stale value
## under the dummy renderer and produced a false PASS in an early version of this guard.
const RIGS := ["readyplayer", "soldier", "michelle", "xbot"]
const MAX_MEAN_ELEVATION := 35.0
const MAX_LR_ASYMMETRY := 20.0
const SAMPLES := 24


func _initialize() -> void:
	var fails := 0
	for m in RIGS:
		var sc = load("res://sim/skinned_character.gd").load_file("res://assets_skinned/%s.levmsk" % m)
		if sc == null:
			print("B21F %-12s SKIP (missing)" % m)
			continue
		var clips := []
		for n in ["Walk_Loop", "Walk"]:
			if sc.has_clip(n):
				clips.append(n)
		if clips.is_empty():
			print("B21F %-12s SKIP (no walk clip)" % m)
			continue
		var means_by_clip := {}
		for clip in clips:
			var r: Dictionary = _measure(sc, clip)
			if r.is_empty():
				print("B21F %-12s %-10s SKIP (no arm bones)" % [m, clip])
				continue
			var ok: bool = true
			for side in ["left", "right"]:
				if r[side]["mean"] > MAX_MEAN_ELEVATION:
					ok = false
					fails += 1
				print("B21F %-12s %-10s %-5s elev=%+.0f..%+.0f mean=%+.0f %s" % [
					m, clip, String(side).to_upper(), r[side]["lo"], r[side]["hi"], r[side]["mean"],
					"PASS" if r[side]["mean"] <= MAX_MEAN_ELEVATION else "FAIL raised"])
			var asym: float = absf(r["left"]["mean"] - r["right"]["mean"])
			if asym > MAX_LR_ASYMMETRY:
				ok = false
				fails += 1
			print("B21F %-12s %-10s asym=%.0f %s" % [
				m, clip, asym, "PASS" if asym <= MAX_LR_ASYMMETRY else "FAIL arms disagree"])
		# The rig's own authored walk must also be sane. Skipped when the rig has only the retargeted
		# clip, which is the normal case for rigs with no native animation.
		if sc.has_clip("Walk") and sc.has_clip("Walk_Loop"):
			var native: Dictionary = _measure(sc, "Walk")
			if not native.is_empty():
				var nm: float = maxf(native["left"]["mean"], native["right"]["mean"])
				var n_ok: bool = nm <= MAX_MEAN_ELEVATION
				if not n_ok:
					fails += 1
				print("B21F %-12s NATIVE     both arms mean<=%+.0f  %s" % [
					m, nm, "PASS" if n_ok else "FAIL"])
	print("B21F RESULT " + ("PASS" if fails == 0 else "FAIL") + " fails=%d" % fails)
	quit(0 if fails == 0 else 1)


func _measure(sc, clip: String) -> Dictionary:
	var sk: Skeleton3D = sc.skeleton
	var idx := {}
	for j in sk.get_bone_count():
		idx[String(sk.get_bone_name(j)).to_lower().replace("mixamorig_", "")] = j
	if not idx.has("leftarm") or not idx.has("rightarm"):
		return {}
	sc.play(clip)
	sc.set_anim_level(0)
	var dur: float = sc.rig.clips[clip].duration
	var out := {}
	for side in ["left", "right"]:
		var ab: String = side + "arm"
		var fb: String = side + "forearm"
		if not idx.has(fb):
			return {}
		var lo := 999.0
		var hi := -999.0
		var total := 0.0
		var foreaft_lo := 9e9
		var foreaft_hi := -9e9
		for k in SAMPLES:
			sc._time = dur * float(k) / float(SAMPLES)
			sc._has_pose = false
			sc.write_first_pose()
			var g := _globals(sk)
			var d: Vector3 = (g[idx[fb]].origin - g[idx[ab]].origin).normalized()
			var e: float = rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))
			lo = minf(lo, e)
			hi = maxf(hi, e)
			total += e
			foreaft_lo = minf(foreaft_lo, d.z)
			foreaft_hi = maxf(foreaft_hi, d.z)
		out[side] = {
			"lo": lo, "hi": hi, "mean": total / float(SAMPLES),
			"swing": foreaft_hi - foreaft_lo,
		}
	return out


func _globals(sk: Skeleton3D) -> Dictionary:
	var g := {}
	for j in sk.get_bone_count():
		var p: int = sk.get_bone_parent(j)
		var loc := Transform3D(Basis(sk.get_bone_pose_rotation(j)).scaled(sk.get_bone_pose_scale(j)),
			sk.get_bone_pose_position(j))
		g[j] = g[p] * loc if p >= 0 and p < j else loc
	return g
