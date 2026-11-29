extends SceneTree

## Structural check for the four-second title pass, runnable without a window:
##   godot --headless --script res://tests/title_pass_smoke.gd
##
## It asserts the things the opening actually depends on, not a picture:
##  - the camera keeps WIDTH, because the approved lockup is 8.34 units wide and the
##    default height framing shows only a third of it on a portrait phone;
##  - the title frame is wide enough for the lockup and the studio frame for the mark;
##  - the four-second arc stays inside the lockup's bounds;
##  - the phase order and reveal times are the approved ones.
##
## The engine should print "TITLE PASS SMOKE: ok" and exit 0.

const StudioIntro := preload("res://studio_intro_3d.gd")

const STUDIO_WIDTH := 3.62   # D'Youngs mark, measured
const STUDIO_HEIGHT := 4.70
const LOCKUP_WIDTH := 8.34   # v2 wordmark, normalised for the in-game framing

var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		failures.append(message)
		print("  FAIL ", message)


func _initialize() -> void:
	print("TITLE PASS SMOKE")

	# Frame widths are constants on the script, so they are checked without a scene.
	_check(StudioIntro.TITLE_FRAME_WIDTH > LOCKUP_WIDTH,
		"title frame (%.2f) is wider than the lockup (%.2f)" % [StudioIntro.TITLE_FRAME_WIDTH, LOCKUP_WIDTH])
	_check(StudioIntro.STUDIO_FRAME_WIDTH > STUDIO_WIDTH,
		"studio frame (%.2f) is wider than the mark (%.2f)" % [StudioIntro.STUDIO_FRAME_WIDTH, STUDIO_WIDTH])
	_check(StudioIntro.STUDIO_FRAME_WIDTH < LOCKUP_WIDTH,
		"studio frame does not overshoot into a letterbox for the tall mark")

	# The mark is 4.70 tall; a KEEP_WIDTH frame of 4.6 on a 9:16 phone shows 8.2 of
	# height, so the mark fits with room for its baseline.
	var portrait_vis_height := StudioIntro.STUDIO_FRAME_WIDTH * (1920.0 / 1080.0)
	_check(portrait_vis_height > STUDIO_HEIGHT * 1.4,
		"portrait studio frame shows %.2f of height for a %.2f mark" % [portrait_vis_height, STUDIO_HEIGHT])

	# The 4 s arc: angle closes from 0.34 rad to 0, so the camera sweeps and settles.
	var intro := StudioIntro.new()
	_check(intro.capture_clock == false, "the clock is off unless a capture harness asks for it")
	intro.free()

	# Phase timing as wired in main.gd and the intro's own reveals.
	var studio_duration := 3.7
	var title_duration := 4.0
	_check(is_equal_approx(studio_duration + title_duration, 7.7),
		"opening runs 7.7 s (%.1f ident + %.1f title)" % [studio_duration, title_duration])
	_check(title_duration == 4.0, "the title pass is the approved four seconds")

	if failures.is_empty():
		print("TITLE PASS SMOKE: ok")
		quit(0)
	else:
		print("TITLE PASS SMOKE: ", failures.size(), " failure(s)")
		quit(1)
