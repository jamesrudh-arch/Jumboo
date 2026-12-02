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
var gap := 6.0
var shots := 0
const MAX_SHOTS := 60



func _process(delta: float) -> void:
	if owner_main == null or shots >= MAX_SHOTS:
		# Say so. A capture that silently stops is indistinguishable from a capture that
		# never started, and both have cost real time diagnosing a game that was fine.
		print("CAPTURE stopping: owner=%s shots=%d" % [str(owner_main != null), shots])
		set_process(false)
		return
	elapsed += delta
	if elapsed < gap:
		return
	elapsed = 0.0
	shots += 1
	owner_main.call("_capture_frame")
