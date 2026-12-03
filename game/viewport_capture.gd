extends Node

## Periodic viewport capture, driven by `_process` on its own node.
##
## This exists because the browser cannot screenshot the running city: once the street is
## live, `Page.captureScreenshot` fails with "Internal error" and `canvas.toDataURL` hangs.
## The engine reading its own framebuffer is the only route that works, and it lets the
## city be *looked at* instead of inferred from log lines.
##
## A separate node rather than a method on `main.gd`, because `_process` on the main script
## stopped being called after a single frame once the opening was skipped, and a Timer
## added there never fired either. Every other system in the game - mission, player, HUD -
## runs on a node like this one, so this is the mechanism that is known to work.
## Inert unless `--capture-viewport` is on the command line.

var owner_main: Node
var elapsed := 0.0
# Frames are expensive under a software rasteriser, so the interval is a budget, not a
# preference: a shorter gap costs frames-per-capture and buys nothing.
#
# Measured against the wall clock, not against accumulated `delta`. `delta` is clamped per
# frame, so under a software rasteriser running at roughly one frame a minute the gate took
# a quarter of an hour of real time to open, and looked exactly like a capture that never
# armed. The clock the operator experiences is the one that matters.
var gap_ms := 4000
# Each readback costs minutes under the software rasteriser, so a run produces one or two
# frames total. The first one must therefore be taken *after* the camera has settled on the
# street: a frame grabbed while the intro dolly is still moving shows a wall and a wedge of
# pavement, which is worse than no frame because it looks like a broken scene.
## `--tour` runs a scripted sequence, so its frames are the deliverable rather than a look at
## the street: settle long enough for the camera to park, then take one every second or so of
## wall clock. Outside a tour the default stands.
var settle_ms := 30000
var next_at := 0
var shots := 0
var calls := 0
## Raised for `--tour`, which has more stops than a look-at-the-street run needs.
var max_shots := 60



func _ready() -> void:
	# Keep capturing while the game is paused. The pause menu sets `get_tree().paused`, which
	# stops `_process` on every node not marked otherwise - so a paused run produced no frames
	# at all, and the menu looked like it never drew when in fact nothing was photographing
	# the screen it was drawn on.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	calls += 1
	# A run of the opening needs pictures from the first frame - the studio mark and the title
	# are over before a 30 s settle would take its first shot.
	if OS.get_cmdline_args().has("--opening"):
		settle_ms = 1500
		gap_ms = 1200
	if OS.get_cmdline_args().has("--tour"):
		settle_ms = 30000
		gap_ms = 2600
		# A mission run needs minutes of wall clock, and each readback costs 8-12 s of it.
		# Thinning the rate buys simulation time at the cost of frames - which is the right
		# trade for a run that has to outlast a fight.
		if OS.get_cmdline_args().has("--tour-mission"):
			gap_ms = 6000
		# The tour has sixteen stops; sixty frames ran out before the menu and the city views.
		max_shots = 160
	if next_at == 0:
		next_at = Time.get_ticks_msec() + settle_ms
		print("CAPTURE settle: first shot at %d ms" % next_at)
	if owner_main == null or shots >= max_shots:
		# Say so. A capture that silently stops is indistinguishable from a capture that
		# never started, and both have cost real time diagnosing a game that was fine.
		print("CAPTURE stopping: owner=%s shots=%d" % [str(owner_main != null), shots])
		set_process(false)
		return
	var now := Time.get_ticks_msec()
	if now < next_at:
		return
	next_at = now + gap_ms
	shots += 1
	print("CAPTURE shot %d at %.1fs (%d frames)" % [shots, now / 1000.0, calls])
	owner_main.call("_capture_frame")
