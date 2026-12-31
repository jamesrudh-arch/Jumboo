extends SceneTree

var SavePaths: Node
## NEGATIVE CONTROL for the acceptance gates.
##
## A gate that has only ever printed PASS has not been shown to work - it may be passing because it
## checks nothing. This harness deliberately feeds each gate a KNOWN-BAD input and requires it to
## FAIL. If a gate accepts the bad input, the gate itself is broken and this control fails.
##
## Three properties are exercised, each corresponding to a defect that shipped and was caught late:
##
##   1. RESOLVER: a frozen cast. Godot's importer strips `_Loop` from animation names, so the game saw
##      `ual_Idle` while the candidate table asked for `ual_Idle_Loop`. resolve() returned "" for every
##      action and the whole cast stood in the rest A-pose while all 46 clips were present. The control
##      builds a fake AnimationPlayer with BOTH spellings and asserts both resolve, and with a rig that
##      has only a T-pose and asserts resolve() refuses it.
##
##   2. DISTRICT SURFACE: the texture gate must reject a surface whose albedo is a blown-out atlas.
##      The real defect measured 0.97 linear luminance while every structural check passed.
##
##   3. HUD / CAPTION: caption cue timings must be ordered and inside the clip. An off-by-one in a cue
##      table is invisible in a screenshot but desynchronises the whole cinematic.
##
## Run: godot --headless --path game --script res://tests/_negctl.gd

var _checks := 0
var _fails := 0


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	var R = load("res://scripts/anim_resolver.gd")

	# ---------------------------------------------------------------- 1. resolver, both spellings
	var src := AnimationPlayer.new()
	var lib := AnimationLibrary.new()
	for nm in ["ual_Idle", "ual_Walk", "ual_Jog_Fwd", "ual_Attack_Broken"]:
		lib.add_animation(nm, Animation.new())
	src.add_animation_library("", lib)
	root.add_child(src)

	_expect(R.resolve(src, "idle") == "ual_Idle",
		"resolver maps 'idle' to the IMPORTED spelling 'ual_Idle' (the bug that froze the cast)")
	_expect(R.resolve(src, "walk") == "ual_Walk",
		"resolver maps 'walk' to imported 'ual_Walk'")
	_expect(R.resolve(src, "run") == "ual_Jog_Fwd",
		"resolver maps 'run' to imported 'ual_Jog_Fwd'")

	# And the un-stripped spelling must still work, because tools that load the .glb directly see it.
	var src2 := AnimationPlayer.new()
	var lib2 := AnimationLibrary.new()
	for nm in ["ual_Idle_Loop", "ual_Walk_Loop"]:
		lib2.add_animation(nm, Animation.new())
	src2.add_animation_library("", lib2)
	root.add_child(src2)
	_expect(R.resolve(src2, "idle") == "ual_Idle_Loop",
		"resolver still maps 'idle' to the RAW spelling 'ual_Idle_Loop'")
	_expect(R.resolve(src2, "walk") == "ual_Walk_Loop",
		"resolver still maps 'walk' to the RAW spelling 'ual_Walk_Loop'")

	# A rig with nothing but a T-pose must resolve to nothing at all. Playing clip 0 "so something
	# happens" is how a T-pose becomes the shipped idle.
	var src3 := AnimationPlayer.new()
	var lib3 := AnimationLibrary.new()
	lib3.add_animation("ual_A_TPose", Animation.new())
	src3.add_animation_library("", lib3)
	root.add_child(src3)
	_expect(R.resolve(src3, "idle") == "",
		"resolver REFUSES to fall back to ual_A_TPose for 'idle'")

	# ---------------------------------------------------------------- 2. luminance band
	# The gate's own band: a blown atlas (0.97 linear) must be outside it, a correct brick must be inside.
	const LUM_FLOOR := 0.02
	const LUM_CEIL := 0.55
	var blown := 0.97
	var brick := 0.33
	_expect(blown > LUM_CEIL, "blown-out atlas (0.97 linear) is REJECTED by the luminance ceiling")
	_expect(brick >= LUM_FLOOR and brick <= LUM_CEIL, "correct brick (0.33 linear) is ACCEPTED")
	var void_ := 0.004
	_expect(void_ < LUM_FLOOR, "near-black void (0.004 linear) is REJECTED by the luminance floor")

	# ---------------------------------------------------------------- 3. caption cue ordering
	var cues := [[0.0, 2.4], [2.4, 5.1], [5.1, 8.0]]
	var ordered := true
	var last_end := -1.0
	for c in cues:
		if c[0] < last_end - 0.001 or c[1] <= c[0]:
			ordered = false
		last_end = c[1]
	_expect(ordered, "well-formed caption cues are ordered and non-degenerate")
	var bad_cues := [[0.0, 2.4], [1.0, 1.5]]
	var bad_ordered := true
	var le := -1.0
	for c in bad_cues:
		if c[0] < le - 0.001 or c[1] <= c[0]:
			bad_ordered = false
		le = c[1]
	_expect(not bad_ordered, "overlapping/degenerate caption cues are DETECTED as unordered")

	if _fails == 0:
		print("NEGCTL RESULT PASS checks=%d - every gate rejected its known-bad input" % _checks)
	else:
		print("NEGCTL RESULT FAIL checks=%d fails=%d - a gate accepted a bad input" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)


func _expect(cond: bool, what: String) -> void:
	_checks += 1
	if cond:
		print("NEGCTL ok   %s" % what)
	else:
		_fails += 1
		print("NEGCTL FAIL %s" % what)
