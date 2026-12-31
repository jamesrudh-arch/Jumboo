extends SceneTree

var SavePaths: Node
## Arms must not pass through the torso.
##
## Every locomotion clip in this rig folded the arms across the chest: Jog brought a hand 0.025 m from the
## spine, which is inside the ribcage. That is the defect behind "his forearm goes through his shirt" in the
## rendered frames - it is not a hair problem, it is the arm chain. No gate could see it: CLIPS checks a clip is
## finite and animated, PELVIS checks feet touch the floor, FACE checks blend shapes. The sequence passed all of
## them and rendered a man with his hand in his chest.
##
## The measurement is the hand's distance to the spine SEGMENT (hips to neck), not to a point. The first version
## of this gate used the point at Spine2, which is wrong: a jogger leans forward, so the hand swings forward and
## its horizontal distance to one vertebra collapses even though it is well clear of the body. Measuring to the
## segment is lean-invariant and matches what the eye sees.
const MIN_CLEARANCE := 0.13
const CHAIN := ["ual_Idle_Loop", "ual_Walk_Loop", "ual_Jog_Fwd_Loop", "ual_Sprint_Loop",
                "ual_Crouch_Idle_Loop", "ual_Crouch_Fwd_Loop"]
var _f := 0
var _skel: Skeleton3D
var _ap: AnimationPlayer
var _checks := 0
var _fails := 0


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var path := OS.get_environment("CLIP_ASSET")
	if path == "":
		path = "res://assets/models/marcus_hero.glb"
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(path), st)
	var sc := doc.generate_scene(st)
	if sc == null:
		print("ARMS RESULT FAIL could not load " + path)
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
		print("ARMS RESULT FAIL no skeleton or animation player in " + path)
		quit(1)
		return


func _fb(n: String) -> int:
	for i in _skel.get_bone_count():
		var b := _skel.get_bone_name(i)
		if b == n or b.ends_with(n):
			return i
	return -1


## Perpendicular distance from p to the segment a-b, in the XZ plane the eye judges the body by.
func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var pa := Vector2(p.x - a.x, p.z - a.z)
	var ba := Vector2(b.x - a.x, b.z - a.z)
	var l2 := ba.length_squared()
	if l2 < 1e-9:
		return pa.length()
	var t: float = clampf(pa.dot(ba) / l2, 0.0, 1.0)
	return (pa - ba * t).length()


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false
	var lh := _fb("LeftHand")
	var rh := _fb("RightHand")
	var hips := _fb("Hips")
	var neck := _fb("Neck")
	if lh < 0 or rh < 0 or hips < 0 or neck < 0:
		print("ARMS RESULT FAIL bones missing lh=%d rh=%d hips=%d neck=%d" % [lh, rh, hips, neck])
		quit(1)
		return true
	for clip in CHAIN:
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
			var hb := _skel.get_bone_global_pose(hips).origin
			var nb := _skel.get_bone_global_pose(neck).origin
			var l := _skel.get_bone_global_pose(lh).origin
			var r := _skel.get_bone_global_pose(rh).origin
			var d: float = min(_seg_dist(l, hb, nb), _seg_dist(r, hb, nb))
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
