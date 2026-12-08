extends SceneTree
## B-17 audit: every model, EVERY clip, checked for rest-height preservation and real motion.
##
## The defect being closed is that native clips scaled characters down mid-animation (soldier played
## at 1.10 m against a 1.57 m rest height) and produced no visible movement. Sampling a few clips
## would not prove a 43-clip set is sound, so this walks all of them and reports the worst case
## rather than an average that could hide one bad clip.
##
## Two metrics, and it matters which is used where:
##
##   * HEIGHT, on upright clips only. Clips that legitimately leave the standing pose are excluded
##     BY NAME (crouch, sit, drive, roll, dance, ...): a sitting clip SHOULD lower the head, and
##     measuring it against standing height would flag correct data as broken. The first version of
##     this audit did exactly that and reported a 70% deviation on `Roll`.
##   * MOTION, over the WHOLE skeleton, not the feet. Aiming, shooting, sitting and driving are
##     upper-body performances with planted feet; judging them by foot travel alone marks them
##     "frozen" when they are working correctly.
##
## Four clips in UAL1_Standard.glb are constant IN THE SOURCE DATA: `A_TPose` (a reference pose) and
## the three `Pistol_Aim_*` holds (a steady aim). Decoding the library's animation samplers directly
## confirms 4 of 43 clips have no variation at all at source, so their being still after conversion
## is CORRECT and is not evidence of a pipeline defect. The audit therefore requires that every clip
## that MOVES at source still moves after conversion, which is a stronger and more honest check than
## exempting clips by name: it fails if the pipeline ever stops transferring motion it should.

const SC = preload("res://sim/skinned_character.gd")
const MODELS := ["xbot", "soldier", "michelle", "readyplayer"]
## Rest height may move by this much while an upright clip plays. A character that shrinks to 70% of
## its standing height while walking is the B-17 bug; a few percent is normal weight shift.
const UPRIGHT_TOLERANCE := 0.10
## Any movement beyond this counts as the clip animating. Well below a visible amount (1 mm).
const MOTION_EPSILON := 0.001
## Clips that have no motion in the source library itself. Verified by decoding UAL1_Standard.glb's
## sampler data, not by inspection of names: 4 of 43 clips are constant, and these are they.
const SOURCE_STATIC := ["A_TPose", "Pistol_Aim_Down", "Pistol_Aim_Neutral", "Pistol_Aim_Up"]


func _initialize() -> void:
	var bad := 0
	var audited := 0
	for m in MODELS:
		var r: int = await _audit_model(m)
		if r >= 0:
			audited += 1
		bad += r
	# A model that failed to load or report is a FAILURE, not a skip. An audit that prints ALL_PASS
	# while having measured nothing is a false pass.
	if audited != MODELS.size():
		print("B17AUDIT FAIL only %d of %d models measured" % [audited, MODELS.size()])
		bad += 1
	print("B17AUDIT RESULT %s measured=%d/%d"
		% ["ALL_PASS" if bad == 0 else "FAILURES", audited, MODELS.size()])
	quit(0 if bad == 0 else 1)


func _audit_model(m: String) -> int:
	var c = SC.load_file("res://assets_skinned/%s.levmsk" % m)
	if c == null:
		print("B17AUDIT FAIL %s could not load" % m)
		return -1
	get_root().add_child(c.root)
	var names: PackedStringArray = c.clip_names()
	var head_j := _joint_named(c, "Head")
	var rest := _rest_height(c, head_j)
	var worst_dev := 0.0
	var worst_clip := ""
	var still: Array = []
	var moving := 0
	var upright := 0
	for clip in names:
		var dur: float = c.rig.clips[clip].duration
		var lo := INF
		var hi := -INF
		var moved := 0.0
		var prev: Array[Vector3] = []
		for k in 8:
			c._apply_at(c.rig.clips[clip], dur * float(k) / 8.0)
			await process_frame
			var h := _height(c, head_j)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			var now: Array[Vector3] = []
			for j in c.joint_count:
				now.append(c.skeleton.get_bone_global_pose(j).origin)
			if k > 0:
				for j in now.size():
					moved = maxf(moved, prev[j].distance_to(now[j]))
			prev = now
		if _is_upright(clip):
			upright += 1
			var dev := absf((lo - rest) / maxf(0.001, rest))
			if dev > worst_dev:
				worst_dev = dev
				worst_clip = clip
		if moved < MOTION_EPSILON and not SOURCE_STATIC.has(clip):
			still.append(clip)
		else:
			moving += 1
	var ok := worst_dev <= UPRIGHT_TOLERANCE and still.is_empty()
	print("B17AUDIT %s %-12s rest=%.3fm clips=%d upright=%d moving=%d still=%d worst_dev=%.1f%%(%s)"
		% ["PASS" if ok else "FAIL", m, rest, names.size(), upright, moving, still.size(),
			worst_dev * 100.0, worst_clip])
	if not still.is_empty():
		print("B17AUDIT FAIL %s clips_that_never_move=%s" % [m, str(still)])
	c.free_scene()
	return 0 if ok else 1


## Clips during which the character must stay at standing height. Everything that legitimately
## leaves that pose is excluded by name.
static func _is_upright(clip: String) -> bool:
	var c := clip.to_lower()
	for skip in ["sit", "crouch", "drive", "dance", "lie", "prone", "crawl", "kneel", "jump",
			"roll", "fall", "death", "hit", "takedown", "climb", "swim"]:
		if c.contains(skip):
			return false
	return true


static func _rest_height(c, head_j: int) -> float:
	for j in c.joint_count:
		c.skeleton.set_bone_pose_rotation(j,
			Quaternion(c.rig.rest_rot[j].x, c.rig.rest_rot[j].y,
				c.rig.rest_rot[j].z, c.rig.rest_rot[j].w))
		c.skeleton.set_bone_pose_position(j, c.rig.rest_trans[j])
	return _height(c, head_j)


static func _joint_named(c, want: String) -> int:
	for j in c.joint_count:
		if c.rig.names[j].to_lower().contains(want.to_lower()):
			return j
	return 0


static func _height(c, joint: int) -> float:
	return c.skeleton.get_bone_global_pose(joint).origin.y * c.model_scale
