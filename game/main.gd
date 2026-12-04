extends Node3D

## Emitted when the opening sequence is over and control should move to gameplay.
signal call_completed

## Boot.
##
## The rule this file now follows: **something is always on screen, and it is always
## skippable.** The previous version hard-`preload`ed the opening script, so if anything in
## that script's own dependency chain failed to compile - a missing cooked record, an API the
## device's engine build does not have, a project opened before imports finished - `main.gd`
## itself failed, the scene tree stayed empty, and the app showed the engine's clear colour.
## That is a grey screen, and grey with no text is indistinguishable from a crash.
##
## So:
##   1. a brand screen goes up on the first frame, before any other work
##   2. everything downstream is loaded at runtime, guarded, and reported on that screen
##   3. any tap or key skips straight into the street
##   4. if a stage fails, the street still loads - a cold open is never a dead end

var shot: Node3D = null
var call_scene: Node3D = null
## Stage lengths are in **frames**, not seconds.
##
## They were seconds, and under the software rasteriser three seconds is less than one frame,
## so the studio mark and the title each got torn down before a single picture of them was
## taken - the opening flashed past and the run landed in the street. A logo gets a fixed
## number of pictures and the pacing is whatever the device can afford: on a real GPU at
## 60 fps these numbers are 1.6 s and 1.7 s, close to what was intended.
var studio_frames := 96
var title_frames := 100
var establishing_duration := 6.0
var capture_clock := false
var _capture_wanted := false
var _capture_index := 0
const _capture_gap := 2.0
var street_started := false

var _boot_layer: CanvasLayer = null
var _boot_status: Label = null
var _boot_hint: Label = null
var _skipped := false


func _ready() -> void:
	# 1. The screen, first, before anything that can fail.
	_build_boot_screen()
	# Let one frame draw before the heavy work. Without this the brand screen is built and
	# then immediately blocked on by city generation, so the player still sees nothing for
	# several seconds - which is the same complaint arriving by a different route.
	await get_tree().process_frame
	capture_clock = FileAccess.file_exists("res://.capture")
	# A hard budget on the whole opening. The 3D identity models are large, and on a phone
	# the first thing that must happen is that the player is playing - not watching a logo
	# for a minute. Whatever stage has not finished by then is dropped.
	# `--skip-opening` goes straight to the city. This is for looking at the street: under
	# SwiftShader the opening takes minutes, which made seeing the city nearly impossible
	# and meant every claim about it rested on log lines.
	if OS.get_cmdline_args().has("--skip-opening"):
		# Arm the capture *before* entering the street: `_enter_street` awaits, so anything
		# after the call does not run until the street is built, and the arming never
		# happened at all.
		_start_viewport_capture()
		_enter_street()
		return
	# The budget scales with how fast this device actually draws.
	#
	# It is a guard against a hung dependency, not a stopwatch on the art: 14 seconds is
	# generous on a real GPU, where the whole opening is ~13 s of deliberately paced logo and
	# title. Under the software rasteriser in CI one frame costs 2-5 s, so 14 s expired while
	# the studio mark was still being composed - the log said "Opening exceeded its 14s
	# budget; entering the street", the opening was torn down, and every capture run in this
	# session showed exactly what that warning predicts: a dark room, one frame of Marcus, and
	# then the street. The logo was never on screen in any frame I showed.
	_budget(14.0, 400)
	_start_opening()
	_start_viewport_capture()


## Everything the opening needs, loaded at runtime and individually guarded.
func _start_opening() -> void:
	_set_status("LOADING")
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("10171d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("8b9b9b")
	environment.ambient_light_energy = 0.7
	world.environment = environment
	add_child(world)
	world.name = "BootEnvironment"

	var intro_script := load("res://studio_intro_3d.gd")
	if intro_script == null or not (intro_script is Script):
		_bail("opening script unavailable")
		return
	shot = (intro_script as Script).new()
	if shot == null:
		_bail("opening script could not be created")
		return
	shot.capture_clock = capture_clock
	add_child(shot)
	# `load_error` is set during the script's own `_ready`, which `add_child` has now run.
	var problem := String(shot.get("load_error"))
	if problem != "":
		_bail(problem)
		return
	# The logo is now on screen. The boot card has done its job, and leaving it up would hide
	# the very thing it was covering for - which is exactly what happened: the card stayed
	# opaque over the studio mark and the wordmark for seven seconds, so the opening read as
	# "no DeYoung logo and no 3D".
	_set_status("")
	_hide_boot_screen(0.35)
	await _frames(studio_frames)
	if _skipped or street_started:
		return
	if is_instance_valid(shot):
		shot.reveal_title()
	await _frames(title_frames)
	if _skipped or street_started:
		return
	_clear_opening()
	_set_status("LOADING CITY")
	await get_tree().process_frame
	_start_call()


## The phone call, guarded the same way.
func _start_call() -> void:
	var packed = load("res://provisional_call.tscn")
	if packed == null:
		_bail("call scene unavailable")
		return
	call_scene = (packed as PackedScene).instantiate()
	if call_scene == null:
		_bail("call scene could not be created")
		return
	call_scene.establishing_duration = establishing_duration
	if not call_scene.call_completed.is_connected(_on_call_completed):
		call_scene.call_completed.connect(_on_call_completed, CONNECT_ONE_SHOT)
	add_child(call_scene)
	# The card comes back for the wait, because a 6-second establishing shot over a black
	# screen looks like a hang. It sits *behind* the call scene's own layer so the 3D is
	# never covered once the call starts drawing.
	_show_boot_screen()
	_set_status("THE CALL")
	await get_tree().create_timer(1.2, false).timeout
	if call_scene != null and is_instance_valid(call_scene):
		_hide_boot_screen(0.5)
		_set_status("")
	_watchdog(establishing_duration + 20.0)


## Removes whatever part of the opening is on screen, and the environment it created.
func _clear_opening() -> void:
	if is_instance_valid(shot):
		remove_child(shot)
		shot.queue_free()
	shot = null
	if is_instance_valid(call_scene):
		remove_child(call_scene)
		call_scene.queue_free()
	call_scene = null
	for child in get_children():
		if child is WorldEnvironment:
			remove_child(child)
			child.queue_free()


## A stage failed. Say so, then go to the game anyway.
func _bail(reason: String) -> void:
	push_warning("Opening skipped: " + reason)
	_set_status("SKIPPING OPENING")
	skip_opening()


## Enforces the opening's total time budget.
## Wait `n` rendered frames. The only unit that means anything when one frame can cost
## several seconds: it is a picture count, and a picture is what the opening is made of.
func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


## A hang guard, not a stopwatch on the art. It gives up only when the opening has had *both*
## a generous wall-clock window and a real number of drawn frames - so a fast device still sees
## a 14 s opening, and a slow one gets however long 400 pictures take rather than being cut off
## mid-logo because three of its frames happened to be slow.
func _budget(seconds: float, frames: int) -> void:
	var start := Time.get_ticks_msec()
	var drawn := 0
	while not street_started:
		await get_tree().process_frame
		if street_started:
			return
		drawn += 1
		if drawn >= frames and (Time.get_ticks_msec() - start) >= int(seconds * 1000.0):
			break
	if street_started:
		return
	push_warning("Opening exceeded its %.0fs / %d-frame budget; entering the street." % [seconds, frames])
	_skipped = true
	skip_opening()


## A tap or a key during the opening goes straight to the street. The opening is a cold
## open, not a toll booth: on a phone the first thing a player does is touch the screen.
func _input(event: InputEvent) -> void:
	# `_input`, not `_unhandled_input`. The boot screen is a full-rect ColorRect in a
	# CanvasLayer, and a Control consumes mouse and touch before unhandled input ever runs -
	# so the first version's "tap anywhere to skip" was a label that lied. Input this early
	# in the chain is the only place that is guaranteed to see the tap.
	if _skipped or street_started:
		return
	var pressed_now := false
	if event is InputEventScreenTouch:
		pressed_now = (event as InputEventScreenTouch).pressed
	elif event is InputEventMouseButton:
		pressed_now = (event as InputEventMouseButton).pressed
	elif event is InputEventKey:
		pressed_now = (event as InputEventKey).pressed
	elif event is InputEventScreenDrag:
		pressed_now = true
	if pressed_now:
		_skipped = true
		skip_opening()


func skip_opening() -> void:
	if street_started:
		return
	_clear_opening()
	_enter_street()


func _watchdog(limit: float) -> void:
	await get_tree().create_timer(limit, false).timeout
	if call_scene != null and is_instance_valid(call_scene):
		push_warning("Call scene did not complete in %.0fs; skipping to the street." % limit)
		_on_call_completed()


func _on_call_completed() -> void:
	call_completed.emit()
	if is_instance_valid(call_scene):
		remove_child(call_scene)
		call_scene.queue_free()
	call_scene = null
	_enter_street()


## The street, whatever route got here. One place, so the intro, the skip and the fallback
## cannot drift apart.
func _enter_street() -> void:
	if street_started:
		return
	street_started = true
	# The city takes a few seconds to generate on a phone. Say so on the card rather than
	# showing black, and free the card as soon as the street is in the tree.
	_show_boot_screen()
	_set_status("BUILDING THE CITY")
	var street_script := load("res://street_scene.gd")
	if street_script == null:
		_set_status("CITY FAILED TO LOAD")
		return
	var street: Node3D = (street_script as Script).new()
	if street == null:
		_set_status("CITY FAILED TO LOAD")
		return
	street.name = "CinderCityStreet"
	add_child(street)
	# `--tour` drives a scripted play-through so the frames show the game being played
	# rather than a camera parked at the spawn point. Diagnostics only.
	if OS.get_cmdline_args().has("--tour"):
		var tour_script := load("res://tour.gd")
		if tour_script != null:
			var tour: Node = (tour_script as Script).new()
			tour.name = "Tour"
			add_child(tour)
			tour.call("begin", street)
	_free_boot_screen()
	# The street builds in `_ready`, which `add_child` has now run.
	await get_tree().process_frame
	_set_status("")
	_hide_boot_screen()


# ------------------------------------------------------------- viewport self-capture

## Streams the rendered frame out as base64 through stdout.
##
## The harness's browser screenshot is useless exactly where it matters: once the city is
## live `Page.captureScreenshot` fails with "Internal error" and `canvas.toDataURL` hangs,
## so every claim about the street has had to be made from log lines. The engine can read
## its own framebuffer, which is the one thing a software rasteriser in a headless browser
## cannot interfere with. Off by default; `--capture-viewport` turns it on, and nothing in
## a normal session ever prints megabytes of base64.
func _start_viewport_capture() -> void:
	if not OS.get_cmdline_args().has("--capture-viewport"):
		return
	# `get_cmdline_args`, not `get_cmdline_user_args`: the latter only returns what follows
	# a bare `--`, and the harness passes the flag as an ordinary argument.
	_capture_wanted = true
	print("CAPTURE armed: 4s wall-clock interval, 60 frame budget")
	# A Timer node, not `_process`: this node's `_process` stopped being called after a
	# single frame on the skip path while the engine kept rendering, and awaiting a
	# SceneTreeTimer inside a coroutine resumed only once. A Timer is driven by the scene
	# tree and fires regardless of what the main script is doing.
	# A dedicated always-on node, not this script and not a Timer. `_process` on this node
	# stopped being called after one frame on the skip path, and a `Timer` added here never
	# fired either - while every other system in the game (mission, player, HUD) kept
	# running. So the capture lives in the same kind of node everything else uses.
	var ticker := Node.new()
	ticker.name = "ViewportCapture"
	ticker.set_script(load("res://viewport_capture.gd"))
	ticker.set("owner_main", self)
	add_child(ticker)


func _capture_frame() -> void:
	if not _capture_wanted:
		return
	var image := get_viewport().get_texture().get_image()
	if image == null:
		print("VIEWPORT frame %d unavailable" % _capture_index)
		return
	var png := image.save_png_to_buffer()
	print("VIEWPORT name=c%d bytes=%d b64=%s" % [_capture_index, png.size(),
		Marshalls.raw_to_base64(png)])
	# The cap is the file's own budget (`viewport_capture.gd` stops calling at MAX_SHOTS).
	# A second, smaller cap here silently truncated every run to eight frames - which is
	# how the boot could be "captured" for minutes and still never photographed the street.


# ---------------------------------------------------------------- the boot screen

## Brand-token screen that exists from the first frame. Deliberately built from nothing but
## a ColorRect and two Labels, so there is no way for it to fail.
func _build_boot_screen() -> void:
	_boot_layer = CanvasLayer.new()
	_boot_layer.name = "BootScreen"
	# The card is the bottom of the stack: everything real - the call captions at layer 3 and
	# the gameplay HUD at layer 2 - draws over it. It stays visible only while the 3D behind
	# it is black, and it is freed the moment the street is up.
	_boot_layer.layer = 1
	add_child(_boot_layer)

	var background := ColorRect.new()
	background.color = Color("10171d")
	background.name = "Backdrop"
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boot_layer.add_child(background)

	# A centred stack rather than four full-rect labels: anchors and offsets on a full-rect
	# label centre the *label*, and a negative offset moved the text off the top edge. This
	# uses a VBox in the middle of the screen so the block is centred as a block, which is
	# also how the title card needs to read.
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boot_layer.add_child(column)

	var title := Label.new()
	title.text = "LEVERAGE"
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color("F0EDE5"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "C I N D E R   C I T Y"
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color("8EBAB6"))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(subtitle)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 44)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)

	_boot_status = Label.new()
	_boot_status.text = ""
	_boot_status.add_theme_font_size_override("font_size", 14)
	_boot_status.add_theme_color_override("font_color", Color("E0B77E"))
	_boot_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boot_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_boot_status)

	_boot_hint = Label.new()
	_boot_hint.text = "tap anywhere to skip"
	_boot_hint.add_theme_font_size_override("font_size", 12)
	_boot_hint.add_theme_color_override("font_color", Color("8B9B9B"))
	_boot_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boot_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_boot_hint)


func _set_status(text: String) -> void:
	if _boot_status != null and is_instance_valid(_boot_status):
		_boot_status.text = text


## Fades the whole overlay out and frees it. The street has its own HUD in a lower layer, so
## this layer has to go or it sits on top of the game forever.
func _show_boot_screen() -> void:
	if _boot_layer == null or not is_instance_valid(_boot_layer):
		return
	_boot_layer.visible = true
	if _boot_layer.get_child_count() > 0:
		(_boot_layer.get_child(0) as CanvasItem).modulate.a = 1.0


## Fades the card out. It stays in the tree, hidden and transparent, so a later stage can
## bring it back without rebuilding it - and it is dropped for good once the street is up.
func _hide_boot_screen(duration: float = 0.6) -> void:
	if _boot_layer == null or not is_instance_valid(_boot_layer):
		return
	var tween := create_tween()
	tween.tween_property(_boot_layer.get_child(0), "modulate:a", 0.0, duration)
	await tween.finished
	if _boot_layer != null and is_instance_valid(_boot_layer):
		_boot_layer.visible = false


func _free_boot_screen() -> void:
	if _boot_layer == null or not is_instance_valid(_boot_layer):
		return
	var layer := _boot_layer
	_boot_layer = null
	remove_child(layer)
	layer.queue_free()
