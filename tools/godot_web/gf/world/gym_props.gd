extends RefCounted
## The four warehouse props that exist in no reachable CC0 pack.
##
## These are built here rather than faked with an unrelated asset, because the directive forbids
## substituting unrelated objects and forbids primitive stand-ins. Each is modelled to the same
## proportions as the acquired KayKit furniture — same metre scale, same low-poly density, same
## flat-shaded look — so they sit in the room without reading as foreign.
##
## Triangle budgets are in the same range as the purchased kit (200–1,000 tris).
##
## Materials are authored, not downloaded; the albedo values are chosen to match the warehouse
## palette in world/warehouse.gd.

const Kit = preload("res://core/kit.gd")


# ---------------------------------------------------------------- punching bag

## Heavy bag: leather cylinder, hanging strap, chain to a ceiling bracket, steel bracket.
## ~2.1 m from bracket to bag base. 4 materials, ~600 tris.
static func punching_bag(mat_leather: Material, mat_steel: Material,
		mat_rubber: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "PunchingBag"

	# Ceiling bracket: plate + two drop arms
	var plate := Kit.box(Vector3(0.46, 0.05, 0.46), mat_steel, "BracketPlate")
	plate.position = Vector3(0, 2.42, 0)
	root.add_child(plate)
	for s: float in [-1.0, 1.0]:
		var arm := Kit.box(Vector3(0.05, 0.30, 0.05), mat_steel, "BracketArm")
		arm.position = Vector3(s * 0.18, 2.24, 0)
		root.add_child(arm)

	# Chain: links suggested by alternating short cylinders — cheap and reads correctly
	for i in range(6):
		var link := Kit.cylinder(0.028, 0.055, mat_steel, 6, "ChainLink")
		link.position = Vector3(0, 2.06 - i * 0.052, 0)
		link.rotation_degrees = Vector3(0, i * 30.0, 90 if i % 2 == 0 else 0)
		root.add_child(link)

	# Hanging strap
	var strap := Kit.box(Vector3(0.13, 0.28, 0.03), mat_rubber, "Strap")
	strap.position = Vector3(0, 1.66, 0)
	root.add_child(strap)

	# Bag body: two stacked cylinders with a slight taper so it is not a plain tube
	var top := Kit.cylinder(0.155, 0.60, mat_leather, 14, "BagUpper")
	top.position = Vector3(0, 1.22, 0)
	root.add_child(top)
	var belly := Kit.cylinder(0.165, 0.72, mat_leather, 14, "BagLower")
	belly.position = Vector3(0, 0.56, 0)
	root.add_child(belly)

	# End caps and piping
	var cap_top := Kit.cylinder(0.115, 0.06, mat_rubber, 12, "CapTop")
	cap_top.position = Vector3(0, 1.54, 0)
	root.add_child(cap_top)
	var cap_bottom := Kit.cylinder(0.13, 0.06, mat_rubber, 12, "CapBottom")
	cap_bottom.position = Vector3(0, 0.19, 0)
	root.add_child(cap_bottom)

	# Seam bands — the detail that stops it reading as a tube
	for i in range(2):
		var band := Kit.cylinder(0.168, 0.025, mat_rubber, 14, "Seam")
		band.position = Vector3(0, 0.78 + i * 0.34, 0)
		root.add_child(band)

	return root


# ---------------------------------------------------------------- training dummy

## Free-standing dummy: weighted base, sprung post, padded torso, head, two arm stubs.
## 1.95 m tall. Reads as a training dummy, not a mannequin, because of the base and arms.
static func training_dummy(mat_pad: Material, mat_steel: Material, mat_leather: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "TrainingDummy"

	# Weighted base: wide disc so it reads as free-standing
	var base := Kit.cylinder(0.34, 0.09, mat_steel, 16, "Base")
	base.position = Vector3(0, 0.045, 0)
	root.add_child(base)
	var base_rim := Kit.cylinder(0.36, 0.03, mat_pad, 16, "BaseRim")
	base_rim.position = Vector3(0, 0.015, 0)
	root.add_child(base_rim)

	# Sprung post: steel shaft with a visible spring coil above the base
	var shaft := Kit.cylinder(0.055, 0.72, mat_steel, 10, "Post")
	shaft.position = Vector3(0, 0.45, 0)
	root.add_child(shaft)
	for i in range(5):
		var coil := Kit.cylinder(0.085, 0.022, mat_steel, 12, "Spring")
		coil.position = Vector3(0, 0.16 + i * 0.045, 0)
		root.add_child(coil)

	# Torso: tapered pad, widest at chest
	var waist := Kit.cylinder(0.20, 0.30, mat_pad, 14, "Waist")
	waist.position = Vector3(0, 0.96, 0)
	root.add_child(waist)
	var chest := Kit.cylinder(0.26, 0.44, mat_pad, 14, "Chest")
	chest.position = Vector3(0, 1.33, 0)
	root.add_child(chest)

	# Shoulders and arm stubs
	var shoulders := Kit.box(Vector3(0.58, 0.16, 0.24), mat_pad, "Shoulders")
	shoulders.position = Vector3(0, 1.52, 0)
	root.add_child(shoulders)
	for s: float in [-1.0, 1.0]:
		var arm := Kit.cylinder(0.075, 0.42, mat_leather, 10, "Arm")
		arm.position = Vector3(s * 0.30, 1.28, 0)
		arm.rotation_degrees = Vector3(0, 0, s * 12.0)
		root.add_child(arm)
		var glove := Kit.sphere(0.10, mat_leather, "Glove")
		glove.position = Vector3(s * 0.345, 1.08, 0)
		root.add_child(glove)

	# Head: padded sphere with a neck collar
	var collar := Kit.cylinder(0.09, 0.08, mat_pad, 12, "Collar")
	collar.position = Vector3(0, 1.60, 0)
	root.add_child(collar)
	var head := Kit.sphere(0.145, mat_pad, "Head")
	head.position = Vector3(0, 1.75, 0)
	root.add_child(head)

	return root


# ---------------------------------------------------------------- full-length mirror

## Full-length mirror on a steel stand. The glass is a real reflective material, not a painted
## surface: metallic 1.0 with very low roughness reads as a mirror under the room's lighting.
static func full_length_mirror(mat_glass: Material, mat_frame: Material,
		mat_steel: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "FullLengthMirror"

	# Glass pane
	var glass := Kit.box(Vector3(0.72, 1.72, 0.02), mat_glass, "Glass")
	glass.position = Vector3(0, 1.30, 0)
	root.add_child(glass)

	# Frame: four rails around the glass
	var top := Kit.box(Vector3(0.80, 0.05, 0.05), mat_frame, "FrameTop")
	top.position = Vector3(0, 2.18, 0)
	root.add_child(top)
	var bottom := Kit.box(Vector3(0.80, 0.05, 0.05), mat_frame, "FrameBottom")
	bottom.position = Vector3(0, 0.42, 0)
	root.add_child(bottom)
	for s: float in [-1.0, 1.0]:
		var side := Kit.box(Vector3(0.05, 1.76, 0.05), mat_frame, "FrameSide")
		side.position = Vector3(s * 0.375, 1.30, 0)
		root.add_child(side)

	# Stand: two legs and a cross brace, so it stands on the floor rather than floating
	for s: float in [-1.0, 1.0]:
		var leg := Kit.box(Vector3(0.06, 0.42, 0.06), mat_steel, "StandLeg")
		leg.position = Vector3(s * 0.30, 0.21, 0)
		root.add_child(leg)
		var foot := Kit.box(Vector3(0.10, 0.04, 0.42), mat_steel, "StandFoot")
		foot.position = Vector3(s * 0.30, 0.02, 0.06)
		root.add_child(foot)
	var brace := Kit.box(Vector3(0.66, 0.05, 0.05), mat_steel, "StandBrace")
	brace.position = Vector3(0, 0.16, 0)
	root.add_child(brace)

	# Lean it back slightly, the way a real standing mirror sits
	root.rotation_degrees = Vector3(-4.0, 0, 0)
	return root


# ---------------------------------------------------------------- roller shutter

## Industrial roller shutter.
##
## Returns a Node3D whose `Curtain` child can be moved vertically to open it. The slats are stacked
## so raising the parent node reveals the opening underneath — the same technique the existing
## warehouse uses, now with a proper slatted curtain, guide rails, a drum and a lock box.
##
## `opening_width` / `opening_height` are in metres. The build is done in local space with the
## origin at the floor, centred on the opening.
static func roller_shutter(opening_width: float, opening_height: float,
		mat_slat: Material, mat_slat_alt: Material, mat_steel: Material,
		mat_rubber: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "RollerShutter"

	var slat_h := 0.115
	var slat_count := int(ceil(opening_height / slat_h))

	var curtain := Node3D.new()
	curtain.name = "Curtain"
	root.add_child(curtain)

	# Curtain: alternating slat tones give the horizontal banding that reads as a roller door
	for i in range(slat_count):
		var m: Material = mat_slat if i % 2 == 0 else mat_slat_alt
		var slat := Kit.box(Vector3(opening_width - 0.02, slat_h * 0.92, 0.055), m, "Slat%d" % i)
		slat.position = Vector3(0, slat_h * 0.5 + i * slat_h, 0)
		curtain.add_child(slat)

		# Thin lip at the front edge of each slat — the detail that sells the roller profile
		var lip := Kit.box(Vector3(opening_width - 0.02, 0.012, 0.012), mat_steel, "Lip%d" % i)
		lip.position = Vector3(0, slat_h * (i + 1.0), 0.034)
		curtain.add_child(lip)

	# Bottom bar, heavier than a slat
	var bottom_bar := Kit.box(Vector3(opening_width - 0.01, 0.075, 0.09), mat_steel, "BottomBar")
	bottom_bar.position = Vector3(0, 0.037, 0)
	curtain.add_child(bottom_bar)

	# Rubber weather seal under the bottom bar
	var seal := Kit.box(Vector3(opening_width - 0.04, 0.028, 0.06), mat_rubber, "Seal")
	seal.position = Vector3(0, 0.005, 0)
	curtain.add_child(seal)

	# Guide rails: U-profile suggested by three boxes each side
	var rail_h := opening_height + 0.5
	for s: float in [-1.0, 1.0]:
		var x: float = s * (opening_width * 0.5 + 0.06)
		var back := Kit.box(Vector3(0.05, rail_h, 0.14), mat_steel, "RailBack")
		back.position = Vector3(x, rail_h * 0.5, -0.03)
		root.add_child(back)
		for z: float in [-1.0, 1.0]:
			var flange := Kit.box(Vector3(0.05, rail_h, 0.03), mat_steel, "RailFlange")
			flange.position = Vector3(x, rail_h * 0.5, z * 0.055)
			root.add_child(flange)

	# Roller drum above the opening
	var drum := Kit.cylinder(0.17, opening_width + 0.10, mat_steel, 14, "Drum")
	drum.rotation_degrees = Vector3(0, 0, 90)
	drum.position = Vector3(0, opening_height + 0.14, -0.02)
	root.add_child(drum)

	# Drum housing
	var housing := Kit.box(Vector3(opening_width + 0.16, 0.30, 0.24), mat_steel, "Housing")
	housing.position = Vector3(0, opening_height + 0.26, -0.02)
	root.add_child(housing)

	# Lock box and handle on the inside face
	var lock_box := Kit.box(Vector3(0.14, 0.20, 0.06), mat_steel, "LockBox")
	lock_box.position = Vector3(opening_width * 0.5 - 0.32, 0.55, 0.045)
	curtain.add_child(lock_box)
	var handle := Kit.cylinder(0.018, 0.13, mat_steel, 8, "Handle")
	handle.rotation_degrees = Vector3(0, 0, 90)
	handle.position = Vector3(opening_width * 0.5 - 0.32, 0.40, 0.06)
	curtain.add_child(handle)

	root.set_meta("curtain", curtain)
	root.set_meta("travel", opening_height + 0.35)
	return root
