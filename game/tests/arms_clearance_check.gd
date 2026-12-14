extends SceneTree
## Arms must not occupy the torso.
##
## Every locomotion clip in this rig folds the arms across the chest: Jog brings a hand within 0.025 m of the
## spine axis, which is inside the ribcage. That is the defect behind "his forearm goes through his shirt" and
## "his hair is a black plate impaled by a limb" in the rendered frames - it is not a hair problem, it is the
## arm chain. A body gate that only checks feet on the floor cannot see it, so this checks the one relation the
## eye notices first: hand to spine.
##
## Threshold is generous. A real jogger's hand passes 0.15-0.25 m from the spine axis at the closest point of
## the swing; 0.12 m is comfortably inside any real pose and comfortably outside this rig's failure.
const MIN_CLEARANCE := 0.12
const LOCOMOTION := ["ual_Idle_Loop", "ual_Walk_Loop", "ual_Jog_Fwd_Loop", "ual_Sprint_Loop",
                     "ual_Crouch_Idle_Loop", "ual_Crouch_Fwd_Loop"]
var _f := 0
var _skel: Skeleton3D
var _ap: AnimationPlayer
var _checks := 0
var _fails := 0


func _initialize() -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path("res://assets/models/marcus_hero.glb"), st)
	var sc := doc.generate_scene(st)
	if sc == null:
		print("ARMS RESULT FAIL could not load marcus_hero.glb")
		quit(1)
		return
	root.add_child(sc)
	for n in sc.find_children("*", "Skeleton3D", true, false):
		_skel = n
		break
	for n in sc.find_children("*", "AnimationPlayer", true, false):
		_ap = n
		break
	if _skel == null or _ap == null:
		print("ARMS RESULT FAIL no skeleton or animation player")
		quit(1)
		return


func _fb(n: String) -> int:
	for i in _skel.get_bone_count():
		var b := _skel.get_bone_name(i)
		if b == n or b.ends_with(n):
			return i
	return -1


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	var lh := _fb("LeftHand")
	var rh := _fb("RightHand")
	var sp := _fb("Spine2")
	if lh < 0 or rh < 0 or sp < 0:
		print("ARMS RESULT FAIL bones missing lh=%d rh=%d sp=%d" % [lh, rh, sp])
		quit(1)
		return true
	for clip in LOCOMOTION:
		if not _ap.has_animation(clip):
			print("ARMS FAIL clip_missing %s" % clip)
			_fails += 1
			_checks += 1
			continue
		var a := _ap.get_animation(clip)
		_ap.play(clip)
		var worst := 1e9
		var at := 0.0
		var t := 0.0
		while t < a.length:
			_ap.seek(t, true)
			_skel.force_update_all_bone_transforms()
			var c := _skel.get_bone_global_pose(sp).origin
			var l := _skel.get_bone_global_pose(lh).origin
			var r := _skel.get_bone_global_pose(rh).origin
			var d: float = min(Vector2(l.x - c.x, l.z - c.z).length(), Vector2(r.x - c.x, r.z - c.z).length())
			if d < worst:
				worst = d
				at = t
			t += 0.05
		_checks += 1
		var ok := worst >= MIN_CLEARANCE
		if not ok:
			_fails += 1
		print("ARMS %s %-22s clearance=%.3f m at t=%.2f" % ["ok  " if ok else "FAIL", clip, worst, at])
	if _fails == 0:
		print("ARMS RESULT PASS checks=%d" % _checks)
	else:
		print("ARMS RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)
	return true
