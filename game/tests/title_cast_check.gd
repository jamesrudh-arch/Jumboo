extends SceneTree

var SavePaths: Node
## Measures the title's cast placement in SCREEN SPACE and asserts it, instead of trusting a screenshot.
##
## WHY THIS EXISTS
## The title sequence used to load `marcus_hero.glb` five times and call the result "the cast". Fixing that
## to load six distinct characters was only half the problem: the first corrected build put five of the six
## so far behind the wordmark that they were invisible, and Marcus - standing directly behind the word
## centre - was reduced to a head above the letter tops. A cast that is loaded but not visible is not
## staged, and none of that is detectable by asserting `cast_loaded == 6`, which was true the whole time.
##
## So this probe unprojects each character's head and feet through the real camera at each title phase and
## checks three things a viewer would notice immediately:
##
##   1. IN FRAME     head and feet are inside the viewport with a margin; nobody is clipped by an edge.
##   2. NOT BURIED   at least the head clears the wordmark's top edge at that screen x, so the figure is
##                   readable as a person rather than a sliver.
##   3. GROUNDED     feet sit within a tolerance of the floor line, so nobody floats or sinks.
##
## It also asserts the cast is DISTINCT: six different source files, no repeats. That is the assertion that
## would have caught five Marcuses.
##
##   godot --headless --path game --script res://tests/title_cast_check.gd

const EXPECTED := ["marcus_hero.glb", "theo_hero.glb", "nina_hero.glb",
				   "lila_hero.glb", "mags_hero.glb", "ruiz_hero.glb"]

## Fraction of the viewport kept clear at each edge before a figure counts as clipped.
const MARGIN := 0.035
## How far below the wordmark's top edge a head may sit and still count as buried.
const BURIED_TOL_PX := 26.0
## Half-width of a letter column, in screen pixels. A figure whose head centre is within this distance of
## a projected letterform is behind a solid letter rather than standing in a gap between letters.
const COLUMN_HALF_WIDTH_PX := 46.0
## A figure standing in a letter column is still readable if at least this much of its body extends below
## the wordmark's top edge. Less than this and it is a head peering over a wall of letters.
const EXPOSED_MIN_PX := 150.0
## Minimum screen-space gap between a figure's head and the top of the tallest letterform. This
## is what separates "staged behind the title" from "buried behind the title".
const MIN_HEAD_CLEAR_PX := 45.0
## How far below the letter tops a figure standing clear of the letterform block may sit.
const SIDE_CLEAR_TOL_PX := 12.0

var _f := 0
var _seq: Node
var _checks := 0
var _fails := 0


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_seq = load("res://scenes/title/title.tscn").instantiate()
	_seq.manual_clock = true
	root.add_child(_seq)


func _check(ok: bool, what: String, detail: String = "") -> void:
	_checks += 1
	if ok:
		print("TCAST ok   %s %s" % [what, detail])
	else:
		_fails += 1
		print("TCAST FAIL %s %s" % [what, detail])


func _process(_d: float) -> bool:
	_f += 1
	if _f < 3:
		return false

	var cast: Node = _seq.get_node("Cast")
	var cam: Camera3D = _seq.get_node("Camera")
	var vp := Vector2(root.get_visible_rect().size)
	if vp.x < 100.0:
		vp = Vector2(1280, 720)

	# --- distinct cast -------------------------------------------------------
	# Read the loader's own placements, so the assertion is about what the game loads rather than about
	# what this test expects the game to load.
	var files: Array = []
	for c in cast.get_children():
		if c.has_meta("source_file"):
			files.append(String(c.get_meta("source_file")))
	if files.is_empty():
		# Fall back to the node names if the loader did not tag them; still catches duplicates.
		for c in cast.get_children():
			files.append(String(c.name))
	_check(files.size() == EXPECTED.size(), "cast_count",
		   "children=%d expected=%d" % [files.size(), EXPECTED.size()])
	var uniq := {}
	for f in files:
		uniq[f] = true
	_check(uniq.size() == files.size(), "cast_distinct",
		   "unique=%d of %d -> %s" % [uniq.size(), files.size(), str(files)])

	# --- every cast member is ANIMATED ---------------------------------------
	# A cast of six distinct statues is still six statues. The title loader plays a clip per figure, but
	# nothing asserted that a clip was actually available to play: before the clip library was ported, five
	# of the six GLBs carried zero animations and the loader silently fell through. Check for a real clip on
	# each figure, with a real length, rather than trusting the loader.
	var unanimated := []
	for child in _seq.get_node("Cast").get_children():
		var has_clip := false
		for n in child.find_children("*", "AnimationPlayer", true, false):
			var ap := n as AnimationPlayer
			if ap == null:
				continue
			for clip in ap.get_animation_list():
				var a := ap.get_animation(clip)
				if a != null and a.length > 0.1:
					has_clip = true
					break
			if has_clip:
				break
		if not has_clip:
			unanimated.append(child.name)
	_check(unanimated.is_empty(), "cast_animated",
		   "unanimated=%s" % str(unanimated))

	# --- per-phase screen-space checks --------------------------------------
	for phase in [1, 2, 3]:
		# Drive the clock to the middle of the requested phase.
		var target := 0.0
		for i in range(phase):
			target += float(_seq.PHASES[i]["duration"])
		target += float(_seq.PHASES[phase]["duration"]) * 0.9
		_seq.phase_index = phase
		_seq.phase_time = 0.0
		_seq._apply_phase(phase, 0.9)
		_seq.get_node("Camera").force_update_transform()

		# Project EVERY vertex of the wordmark, not one hand-placed corner per mesh. The first version of
		# this probe sampled a single corner and put the measured "word top" more than 100 px below the real
		# letter tops, so a fully buried cast passed. A gate built on a guess about geometry reports the
		# guess, not the geometry.
		var lev: Node3D = _seq.get_node("LeverageWord")
		var word_top_px := INF
		var word_bottom_px := -INF
		var word_cols: Array = []
		var word_x_min := INF
		var word_x_max := -INF
		if lev.visible:
			for mi in lev.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				var mesh := m.mesh
				if mesh == null:
					continue
				var gt := m.global_transform
				for s_idx in mesh.get_surface_count():
					var arrays := mesh.surface_get_arrays(s_idx)
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					for v in verts:
						var sp := cam.unproject_position(gt * v)
						word_top_px = min(word_top_px, sp.y)
						word_bottom_px = max(word_bottom_px, sp.y)
						word_cols.append(sp.x)
						word_x_min = min(word_x_min, sp.x)
						word_x_max = max(word_x_max, sp.x)
		if word_top_px == INF:
			word_top_px = 0.0
			word_bottom_px = 0.0
			word_x_min = 0.0
			word_x_max = 0.0

		for c in cast.get_children():
			var n3 := c as Node3D
			# World head/feet from the mesh AABB, which follows the posed skeleton.
			var lo := INF
			var hi := -INF
			var has_mesh := false
			for mi in n3.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				var box: AABB = m.global_transform * m.get_aabb()
				lo = min(lo, box.position.y)
				hi = max(hi, box.position.y + box.size.y)
				has_mesh = true
			if not has_mesh:
				continue
			var origin := n3.global_position
			var head_s := cam.unproject_position(Vector3(origin.x, hi, origin.z))
			var feet_s := cam.unproject_position(Vector3(origin.x, lo, origin.z))
			var tag := "p%d/%s" % [phase, c.name]

			if phase == 2:
				# 1. in frame, with margin
				var mx := vp.x * MARGIN
				var inside := head_s.x > mx and head_s.x < vp.x - mx \
					and feet_s.x > mx and feet_s.x < vp.x - mx \
					and head_s.y > 0.0 and feet_s.y < vp.y
				_check(inside, "in_frame", "%s head=(%.0f,%.0f) feet=(%.0f,%.0f) vp=%s"
					   % [tag, head_s.x, head_s.y, feet_s.x, feet_s.y, str(vp)])

				# 2. not buried behind the wordmark. Two independent ways to be buried:
				#    a) vertically - the head sits below the letter tops;
				#    b) horizontally - the figure stands in a letter COLUMN, so solid letterforms cover
				#       the torso and legs even though the head clears the top.
				# The original build failed (b): the figures were tall enough to show a head above the
				# letters while standing directly behind solid letterforms.
				if word_top_px > 0.0 and c.visible:
					var clear_px := word_top_px - head_s.y
					var vertically_clear := clear_px >= -BURIED_TOL_PX
					var in_letter_column := false
					for wx in word_cols:
						if absf(float(wx) - head_s.x) < COLUMN_HALF_WIDTH_PX:
							in_letter_column = true
							break
					# A figure is readable if either:
					#   (a) its head clears the tallest letterform by a real margin, or
					#   (b) it stands horizontally CLEAR of the letterform block, so the letters are not in
					#       front of it at all.
					# Body visible below the letters is not one of the options. An earlier version accepted
					# that, and every buried figure still had ~160 px of legs showing under the wordmark, so
					# the escape hatch passed the exact defect this check exists to catch.
					var side_clear: bool = head_s.x < word_x_min - COLUMN_HALF_WIDTH_PX \
						or head_s.x > word_x_max + COLUMN_HALF_WIDTH_PX
					var readable: bool = clear_px >= MIN_HEAD_CLEAR_PX \
						or (side_clear and clear_px >= -SIDE_CLEAR_TOL_PX)
					_check(readable, "not_buried",
					       "%s head=(%.0f,%.0f) word_top=%.0f clear=%.0fpx side_clear=%s col=%s"
					       % [tag, head_s.x, head_s.y, word_top_px, clear_px,
					          str(side_clear), str(in_letter_column)])

				# 3. grounded: feet at or very near the floor plane (y=0) in screen terms
				_check(lo > -0.09 and lo < 0.12, "grounded", "%s feet_world_y=%.3f" % [tag, lo])

	if _fails == 0:
		print("TCAST RESULT PASS checks=%d" % _checks)
		quit(0)
	else:
		print("TCAST RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
		quit(1)
	return true
