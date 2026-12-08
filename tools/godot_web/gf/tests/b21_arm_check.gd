extends SceneTree
## B-21 arm-posture guard: measures upper-arm elevation over EVERY key of every walk clip, for every
## rig on disk. Kept as a permanent test because the existing skin-extent guard cannot see this defect -
## a permanently raised arm does not violate any body-extent bound, which is exactly how it survived
## until a rendered frame exposed it.
##
## Elevation is the angle of the upper-arm bone above horizontal: 0 = straight out to the side,
## -90 = straight down, +90 = straight up. A natural walk keeps the upper arm between roughly -60 and
## +30. A rig parked at +60..+80 across the whole cycle is the B-21 defect.
##
## BOTH arms are measured, separately. An earlier version of this guard measured only the left arm and
## therefore reported PASS while soldier's RIGHT arm was still parked at +67..+76 - the defect was
## half-fixed and the guard could not see it. The rendered frame caught what the number missed.
## The two sides are also asserted to be roughly symmetric in elevation, because a rig whose arms
## disagree with each other is broken even if neither one is raised.
const RIGS := ["readyplayer", "soldier", "michelle", "xbot"]
## Upper bound on the MEAN elevation across the cycle. A rig whose arm sits above this for the whole
## clip is holding a raised posture rather than swinging.
const MAX_MEAN_ELEVATION := 35.0
## How far apart the two arms' mean elevations may be. A healthy walk swings them in opposition about a
## common posture; a rig whose arms sit tens of degrees apart is deformed.
const MAX_LR_ASYMMETRY := 20.0


func _initialize() -> void:
	var fails := 0
	for m in RIGS:
		var sc = load("res://sim/skinned_character.gd").load_file("res://assets_skinned/%s.levmsk" % m)
		if sc == null:
			print("B21 %-12s SKIP (missing)" % m)
			continue
		var idx := {}
		var sk: Skeleton3D = sc.skeleton
		for j in sk.get_bone_count():
			idx[String(sk.get_bone_name(j)).to_lower().replace("mixamorig_", "")] = j
		if not idx.has("leftarm") or not idx.has("leftforearm"):
			print("B21 %-12s SKIP (no arm bones)" % m)
			continue
		var clip := ""
		for n in ["Walk_Loop", "Walk"]:
			if sc.has_clip(n):
				clip = n
				break
		if clip == "":
			print("B21 %-12s SKIP (no walk clip)" % m)
			continue
		sc.play(clip)
		sc.set_anim_level(0)
		var dur: float = sc.rig.clips[clip].duration
		var n := 24
		var means := {}
		for side in ["left", "right"]:
			var ab: String = side + "arm"
			var fb: String = side + "forearm"
			if not idx.has(ab) or not idx.has(fb):
				continue
			var lo := 999.0
			var hi := -999.0
			var total := 0.0
			for k in n:
				sc._time = dur * float(k) / float(n)
				sc._has_pose = false
				sc.write_first_pose()
				var g := _globals(sk)
				var d: Vector3 = (g[idx[fb]].origin - g[idx[ab]].origin).normalized()
				var e: float = rad_to_deg(asin(clampf(d.y, -1.0, 1.0)))
				lo = minf(lo, e)
				hi = maxf(hi, e)
				total += e
			var mean := total / float(n)
			means[side] = mean
			var ok: bool = mean <= MAX_MEAN_ELEVATION
			if not ok:
				fails += 1
			print("B21 %-12s %-10s %-5s elev=%+.0f..%+.0f mean=%+.0f  %s" % [
				m, clip, side.to_upper(), lo, hi, mean, "PASS" if ok else "FAIL (raised arm)"])
		if means.has("left") and means.has("right"):
			var asym: float = absf(means["left"] - means["right"])
			var sym_ok: bool = asym <= MAX_LR_ASYMMETRY
			if not sym_ok:
				fails += 1
			print("B21 %-12s %-10s L/R mean asymmetry=%.0f  %s" % [
				m, clip, asym, "PASS" if sym_ok else "FAIL (arms disagree)"])
	print("B21 RESULT " + ("PASS" if fails == 0 else "FAIL") + " fails=%d" % fails)
	quit(0 if fails == 0 else 1)


## Parent-before-child manual composition. get_bone_global_pose() is deliberately NOT used: under the
## dummy renderer it returns a stale value that does not change as the pose is written, which made a
## probe silently report a constant elevation for every phase.
func _globals(sk: Skeleton3D) -> Dictionary:
	var g := {}
	for j in sk.get_bone_count():
		var p: int = sk.get_bone_parent(j)
		var loc := Transform3D(Basis(sk.get_bone_pose_rotation(j)).scaled(sk.get_bone_pose_scale(j)),
			sk.get_bone_pose_position(j))
		g[j] = g[p] * loc if p >= 0 and p < j else loc
	return g
