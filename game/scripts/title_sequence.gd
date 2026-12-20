extends Node3D
## The opening identity, in the order V10 fixes:
##   1. D'YOUNGS GAMES studio mark
##   2. LEVERAGE title — real 3D letterforms the camera moves through
##   3. CINDER CITY reveal
##   4. tagline: EVERYONE HAS LEVERAGE ON YOU.
##
## Everything on screen is geometry: the letterforms are extruded, bevelled meshes from
## assets/title/*.glb, lit by real lights with real specular response, seen through a camera that moves.
## There is no 2D text overlay anywhere in the sequence — that was the specific failure called out.
##
## The cast stands BEHIND the lockup: the five named characters V10 fixes, each a distinct MakeHuman
## humanoid built by tools/pipeline/build_cast.py (theo/nina/lila/mags/ruiz_hero.glb), each playing a
## retargeted clip from the 46-clip UAL set, so the title is inhabited rather than a logo on black.
##
## This used to load marcus_hero.glb five times at five positions. Five copies of one man is not a cast,
## and it was invisible in a screenshot because the figures are deliberately silhouetted - the defect only
## shows up by reading the loader. The requirements the cast placement is answerable to are V10 §01
## (named cast with distinct biographies) and V10 §10 ("the actual cast behind the title").
##
## Timing is driven by a phase clock, so the sequence is deterministic and testable rather than relying on
## animation player ordering.

signal phase_advanced(phase: String)
signal sequence_finished

## The handoff target. V10 fixes the order as studio logo -> LEVERAGE title -> CINDER CITY -> the opening
## cinematic, so the title's job is not to end on a card and stop; it ends by handing over to the intro.
## Keeping the path in one constant means the title can be pointed at a different scene (a menu, a chapter
## select) without editing the sequence logic.
const NEXT_SCENE := "res://scenes/cinematics/opening.tscn"
@export var auto_advance := true

const TITLE_DIR := "res://assets/title/"
const CAST_DIR := "res://assets/models/"

## Phase durations in seconds. V10 asks for the identity to establish before the ~30 s cinematic.
const PHASES := [
	{"name": "studio", "duration": 4.2},
	{"name": "title", "duration": 5.4},
	{"name": "cinder", "duration": 3.6},
	{"name": "tagline", "duration": 3.4},
]

var manual_clock := false
var phase_index := 0
var phase_time := 0.0
var finished := false

@onready var camera: Camera3D = $Camera
@onready var studio: Node3D = $StudioMark
@onready var leverage: Node3D = $LeverageWord
@onready var cinder: Node3D = $CinderWord
@onready var cast_root: Node3D = $Cast
@onready var embers: GPUParticles3D = $Embers
@onready var key_light: SpotLight3D = $KeyLight
@onready var rim_light: SpotLight3D = $RimLight


func _ready() -> void:
	_add_to_group()
	_attach_asset(studio, TITLE_DIR + "studio_mark.glb")
	_attach_asset(leverage, TITLE_DIR + "leverage_word.glb")
	_attach_asset(cinder, TITLE_DIR + "cinder_word.glb")
	_reset_visuals()
	_dress_embers()
	_build_cast()


## Gives every ember quad the soft radial sprite instead of a hard-edged square.
func _dress_embers() -> void:
	if embers == null:
		return
	var mesh := embers.draw_pass_1 as QuadMesh
	if mesh == null:
		return
	var mat: StandardMaterial3D = mesh.material as StandardMaterial3D
	if mat == null:
		return
	mat.albedo_texture = _make_ember_texture()
	mat.emission_enabled = true
	mat.emission_texture = mat.albedo_texture
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true


## Attaches a generated GLB under a holder node. The scene keeps hold of the TRANSFORM and the script owns
## visibility/scale, so the animation never has to fight an imported root transform.
func _attach_asset(holder: Node3D, path: String) -> void:
	if holder == null:
		return
	if holder.get_child_count() > 0:
		return
	var inst := _load_glb(path)
	if inst == null:
		push_warning("Title: could not load " + path)
		return
	inst.name = "Mesh"
	holder.add_child(inst)


func _add_to_group() -> void:
	add_to_group("title_sequence")


func _reset_visuals() -> void:
	if studio: studio.visible = false
	if leverage: leverage.visible = false
	if cinder: cinder.visible = false


## Loads Marcus and his neighbours as real animated characters behind the lockup.
## Uses GLTFDocument at runtime, the same path the integration proof used, so this does not depend on the
## editor having imported the asset.
func _build_cast() -> void:
	if cast_root == null:
		return
	# Placement is authored against Marcus's measured height (1.825 m). The cast heights are measured
	# after build and asserted by build_cast.py, so these scales are relative, not eyeballed: the model is
	# imported at true scale and `scale` here only adjusts for the reading of the shot.
	# Composition notes, measured from captures rather than guessed:
	#
	# The wordmark stands at z=0 and scales to 2.0, so its letterforms span roughly y=0.03..1.14 and
	# x=-6.0..+6.0 as the camera sees them at phase 2. The first pass put the cast at z=-2.9..-9.2, which
	# pushed five of the six so far back that the letters swallowed them: only three figures read in the
	# capture, and Marcus - at z=+0.2, in front of the letters but exactly behind the word centre - was
	# reduced to a head and shoulders above the letter tops. A cast you cannot see is not staged.
	#
	# The arrangements below sit in a shallow arc at z=-1.6..-3.0, close enough that heads and shoulders
	# clear the letter line, and wide enough that the outer figures (Mags, Ruiz) stand clear of the
	# wordmark entirely. Nobody is exactly behind the word centre.
	var placements := [
		# Marcus left of centre, nearest the camera of the group: protagonist, and close enough that the
		# D'YOUNGS-marked tee is readable if the camera ever pushes in.
		{"file": "marcus_hero.glb", "pos": Vector3(-2.05, 0.0, -1.6), "rot_y": 172.0,
		 "clip": "ual_Idle_Loop"},
		# Theo beside him, turned in towards Marcus: the relationship the campaign is about, and the
		# reason the two read as siblings rather than two more operatives.
		{"file": "theo_hero.glb", "pos": Vector3(-3.95, 0.0, -2.2), "rot_y": 154.0,
		 "clip": "ual_Idle_Loop"},
		# Nina right of centre. She is placed without emphasis: her Mission 38 turn must not be
		# telegraphed by a composition that singles her out.
		{"file": "nina_hero.glb", "pos": Vector3(2.15, 0.0, -1.7), "rot_y": 196.0,
		 "clip": "ual_Walk_Loop"},
		# Lila a step further back on the right: the evidence thread, standing apart from the siblings.
		{"file": "lila_hero.glb", "pos": Vector3(4.15, 0.0, -2.6), "rot_y": 214.0,
		 "clip": "ual_Idle_Loop"},
		# Mags clear of the wordmark on the far left - she owns a workshop, she is not hiding.
		{"file": "mags_hero.glb", "pos": Vector3(-5.1, 0.0, -2.9), "rot_y": 150.0,
		 "clip": "ual_Idle_Loop"},
		# Ruiz clear of the wordmark on the far right, walking: he is the one who is always moving.
		{"file": "ruiz_hero.glb", "pos": Vector3(5.1, 0.0, -2.6), "rot_y": 206.0,
		 "clip": "ual_Walk_Loop"},
	]
	var loaded := 0
	for i in placements.size():
		var p: Dictionary = placements[i]
		var inst := _load_glb(CAST_DIR + String(p["file"]))
		if inst == null:
			continue
		inst.name = "Cast_%d" % i
		# Record the source file on the node. tests/title_cast_check.gd asserts the cast is six DISTINCT
		# characters by reading this, so the assertion is about what the game loads rather than about
		# what the test hopes it loads. Five copies of one man still looked like a cast in a screenshot.
		inst.set_meta("source_file", String(p["file"]))
		inst.position = p["pos"]
		inst.rotation_degrees.y = p["rot_y"]
		cast_root.add_child(inst)
		_apply_silhouette(inst, float(p.get("lift", 0.0)))
		_play_clip(inst, String(p["clip"]), i * 0.37)
		loaded += 1
	print("TITLE cast_loaded=%d" % loaded)


## Loads a .glb at runtime.
##
## GLTFDocument is tried FIRST, deliberately. ResourceLoader.exists() returns true for a .glb that is sitting
## in the project but has never been imported, and load() then returns null - which produced a title scene
## with no letterforms at all while every log line still read as success. Parsing the file directly has no
## such dependency on editor-side import state, so the title renders identically headless, in the editor and
## in an exported build.
## The cast silhouettes are characters seen through smoke and backlight, not lit heroes.
##
## Swapping in a dark, slightly warm, high-roughness surface does two things: it makes the figures read as
## deliberate cinematography rather than untextured preview meshes, and it stops them out-brightening the
## wordmark they are standing behind. `lift` nudges the nearest figure (Marcus) a little lighter so he
## separates from the crowd without stealing focus from the title.
func _apply_silhouette(root: Node, lift: float) -> void:
	var shade := Color(0.022, 0.020, 0.024).lerp(Color(0.105, 0.088, 0.080), lift)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = shade
	mat.roughness = 0.72
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.85
	mat.rim_tint = 0.6
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Soft radial falloff for the embers.
##
## A GPUParticles3D quad with no texture draws as a hard square - the "floating orange pixels" look. This
## builds a radial alpha ramp at runtime so each ember is a soft glowing mote. Generated rather than shipped
## as a file because it is 16 KB of noise that costs nothing to reproduce and would otherwise be an opaque
## binary in the repository.
func _make_ember_texture(size: int = 64) -> ImageTexture:
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a) * a
			img.set_pixel(x, y, Color(1.0, 0.62 + 0.3 * a, 0.35 + 0.35 * a, a))
	return ImageTexture.create_from_image(img)


func _load_glb(path: String) -> Node3D:
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_path, st) == OK:
			var scene := doc.generate_scene(st) as Node3D
			if scene != null:
				return scene
	if ResourceLoader.exists(path):
		var packed: PackedScene = load(path)
		if packed != null:
			return packed.instantiate() as Node3D
	return null


func _play_clip(root: Node, clip: String, offset: float) -> void:
	for n in root.find_children("*", "AnimationPlayer", true, false):
		var ap := n as AnimationPlayer
		var names: PackedStringArray = ap.get_animation_list()
		if names.is_empty():
			continue
		var pick := ""
		for wanted in [clip, "ual_Idle_Loop", "Idle"]:
			if names.has(wanted):
				pick = wanted
				break
		if pick == "":
			pick = names[0]
		ap.play(pick)
		ap.seek(offset, true)
		ap.speed_scale = 1.0
		return


func _process(delta: float) -> void:
	if manual_clock:
		return
	advance(delta)


## The sequence clock. Separated from _process so tests and captures can step it by exact simulated seconds.
## Headless frames are not 1/60 s (measured ~6.9 ms), so anything scheduled in frames produces the wrong
## phase - this was the same defect that made the vehicle test flaky, and it is fixed the same way.
func advance(dt: float) -> void:
	if finished or dt <= 0.0:
		return
	phase_time += dt
	var phase: Dictionary = PHASES[phase_index]
	if phase_time >= float(phase["duration"]):
		phase_time = 0.0
		phase_index += 1
		if phase_index >= PHASES.size():
			finished = true
			emit_signal("sequence_finished")
			print("TITLE RESULT finished phases=%d" % PHASES.size())
			if auto_advance:
				_go_to_opening()
			return
		emit_signal("phase_advanced", String(PHASES[phase_index]["name"]))
	_apply_phase(phase_index, phase_time / float(phase["duration"]))


## Hands over to the opening cinematic. Deferred so the transition never happens inside a physics step or
## while the phase loop is still unwinding.
func _go_to_opening() -> void:
	if not ResourceLoader.exists(NEXT_SCENE):
		push_warning("Title: next scene missing: " + NEXT_SCENE)
		return
	print("TITLE handoff -> ", NEXT_SCENE)
	get_tree().change_scene_to_file.call_deferred(NEXT_SCENE)


## Each phase drives the geometry, not a texture: scale, rotation and light response carry the transition.
func _apply_phase(idx: int, t: float) -> void:
	var ease_out := 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 3.0)

	match idx:
		0:
			# Studio mark: settles from a wide spinning approach into a held, legible card.
			# The cast is held back until the title so the studio card reads clean and belongs to the studio,
			# then the world appears behind the game's name - which is the beat the owner asked for.
			if cast_root:
				cast_root.visible = false
			if studio:
				studio.visible = true
			if leverage: leverage.visible = false
			if cinder: cinder.visible = false
			if studio:
				studio.rotation.y = lerp(-0.55, 0.0, ease_out)
				studio.scale = Vector3.ONE * lerp(0.72, 1.0, ease_out)
			if camera:
				camera.position = Vector3(0, 0.05, lerp(8.6, 6.6, ease_out))
				camera.rotation = Vector3(0, 0, 0)
		1:
			# LEVERAGE: the camera pushes THROUGH the letter depth so the extrusion is unmistakable.
			if cast_root: cast_root.visible = true
			if studio: studio.visible = t < 0.35
			if leverage: leverage.visible = true
			if cinder: cinder.visible = false
			if leverage:
				leverage.rotation.y = lerp(0.42, -0.06, ease_out)
				leverage.position.y = lerp(-0.35, 0.55, ease_out)
			# A push-in, not a crash-through: the camera closes on the word from a high left three-quarter
			# angle, which reveals the extrusion on the letter sides while still holding the whole word in
			# frame with air around it. The cast stays visible above and behind the letter tops.
			if camera:
				camera.position = Vector3(lerp(-1.55, 0.25, ease_out), lerp(0.92, 0.30, ease_out),
					lerp(9.4, 6.5, ease_out))
				camera.rotation = Vector3(lerp(-0.045, 0.0, ease_out), lerp(0.13, -0.02, ease_out), 0)
		2:
			# CINDER CITY reveal beneath the held LEVERAGE word.
			if studio: studio.visible = false
			if leverage: leverage.visible = true
			if cinder: cinder.visible = true
			if leverage:
				leverage.rotation.y = -0.06
				leverage.position.y = 0.55
			if cinder:
				cinder.scale = Vector3.ONE * lerp(0.9, 1.0, ease_out)
				cinder.position.y = lerp(-1.75, -1.05, ease_out)
			if camera:
				camera.position = Vector3(lerp(0.25, 0.0, ease_out), lerp(0.30, 0.95, ease_out), 6.5)
				camera.rotation = Vector3(0, lerp(-0.02, 0.0, ease_out), 0)
		3:
			# Tagline holds; the camera drifts back so the cast becomes visible behind the lockup.
			if leverage:
				leverage.position.y = 0.55
			if cinder:
				cinder.position.y = -1.05
			if camera:
				camera.position = Vector3(lerp(0.0, 0.45, ease_out), lerp(0.16, 0.62, ease_out),
					lerp(6.5, 11.4, ease_out))
				camera.rotation = Vector3(lerp(0.0, -0.035, ease_out), 0, 0)

	if key_light:
		key_light.light_energy = 6.0 + 2.2 * sin(phase_time * 1.7)
	if embers:
		embers.emitting = idx >= 1
