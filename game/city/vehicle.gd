extends Node3D

## A street car, built from real proportions and real parts.
##
## This replaces a builder whose geometry was wrong in ways no amount of lighting could
## fix: the body was 1.14 m wide (a real car is ~1.8 m), the cabin sections floated 18 cm
## above the belt line so the glass sat on stilts, and the roof covered half the cabin. The
## result read as loose boxes stacked near a car, which is exactly what "they look fake and
## floppy" meant.
##
## The rules this file follows, and which the rest of the game has to follow too:
##   * dimensions come from a real vehicle, not from numbers that merely look plausible;
##   * nothing floats - every part is anchored to a surface it belongs to;
##   * silhouette does the work: the roofline, the shoulder, the wheel arches and the
##     overhangs are what make a car read as a car at a glance;
##   * details are real parts (glass, lamps, mirrors, shut lines, arch lips, rims), not
##     boxes stuck on to suggest them.
##
## Lengths are half-extents in metres: `hl` is half the length, section `half_w` is half the
## width, `y0`/`y1` are absolute heights off the road.

const SIDES := 24

## Brand families. The user asked for different car brands rather than one shape recoloured,
## so a car is a (kind, brand) pair: the kind sets the body, the brand sets the front end,
## the lamps, the roofline trim and the badge. The names are fictional, deliberately, so
## nothing here claims to be a licensed marque.
const BRANDS := ["Kestrel", "Vantor", "Hollis", "Norva"]

## Per-brand front-end character. `grille` is the grille aperture as
## (half_width, height, corner_radius). `lamp` is (half_width, height) of one headlamp.
## `rake` tilts the grille back, which is most of what distinguishes one marque from another
## at a distance.
const BRAND_STYLE := {
	"Kestrel": {"grille": [0.36, 0.17, 0.03], "lamp": [0.17, 0.055], "rake": 0.10, "chrome": 0.95},
	"Vantor": {"grille": [0.30, 0.22, 0.06], "lamp": [0.14, 0.075], "rake": 0.02, "chrome": 0.80},
	"Hollis": {"grille": [0.42, 0.13, 0.02], "lamp": [0.20, 0.045], "rake": 0.16, "chrome": 0.70},
	"Norva": {"grille": [0.24, 0.19, 0.09], "lamp": [0.12, 0.065], "rake": 0.0, "chrome": 0.88},
}


## Builds one car into `parent` at `at`, facing `yaw`. Returns the root node.
##
## `collide_body` is a StaticBody3D to hang the collider on (traffic passes null);
## `lights_on` drives the lamp emission. `brand` picks the front-end family and defaults to
## a stable choice per kind so a street does not look like one car repeated.
static func build(parent: Node3D, at: Vector3, yaw: float, paint: Color, kind: String,
		collide_body: StaticBody3D = null, lights_on: bool = true,
		brand: String = "") -> Node3D:
	var spec := _spec(kind)
	if brand == "":
		brand = BRANDS[absi(int(at.z * 7.0 + at.x * 3.0)) % BRANDS.size()]
	var style: Dictionary = BRAND_STYLE.get(brand, BRAND_STYLE["Kestrel"])
	var half_len: float = spec["hl"]
	var half_w: float = spec["hw"]
	var wheel_r: float = spec["wr"]
	var wheel_z: float = spec["wb"]
	var track: float = spec["track"]
	var belt: float = _body_top(spec)
	var nose_z: float = half_len
	var tail_z: float = -half_len

	var car := Node3D.new()
	car.name = "Vehicle"
	car.position = at
	car.rotation.y = yaw
	parent.add_child(car)

	# ---- materials -------------------------------------------------------------
	# Clearcoat is the difference between car paint and coloured plastic in daylight, and
	# metallic flake is what makes a white car look like paint rather than paper.
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = paint
	body_mat.metallic = 0.55
	body_mat.roughness = 0.26
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 0.9
	body_mat.clearcoat_roughness = 0.10

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.05, 0.07, 0.09, 0.92)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.5
	glass_mat.roughness = 0.03
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.74, 0.76, 0.78)
	chrome.metallic = float(style["chrome"])
	chrome.roughness = 0.14

	var dark_trim := StandardMaterial3D.new()
	dark_trim.albedo_color = Color(0.045, 0.05, 0.055)
	dark_trim.roughness = 0.72

	var tyre_mat := StandardMaterial3D.new()
	tyre_mat.albedo_color = Color(0.032, 0.034, 0.038)
	tyre_mat.roughness = 0.95

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.62, 0.65, 0.68)
	rim_mat.metallic = 0.94
	rim_mat.roughness = 0.24

	var lamp_mat := StandardMaterial3D.new()
	var lamp_colour := Color(0.96, 0.94, 0.87) if lights_on else Color(0.30, 0.31, 0.32)
	lamp_mat.albedo_color = lamp_colour
	lamp_mat.metallic = 0.4
	lamp_mat.roughness = 0.12
	if lights_on:
		lamp_mat.emission_enabled = true
		lamp_mat.emission = lamp_colour
		lamp_mat.emission_energy_multiplier = 1.4

	var tail_mat := StandardMaterial3D.new()
	var tail_colour := Color(0.72, 0.07, 0.05) if lights_on else Color(0.24, 0.05, 0.04)
	tail_mat.albedo_color = tail_colour
	tail_mat.roughness = 0.18
	if lights_on:
		tail_mat.emission_enabled = true
		tail_mat.emission = tail_colour
		tail_mat.emission_energy_multiplier = 1.1

	# ---- body shell ------------------------------------------------------------
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sections: Array = []
	for s in (spec["body"] as Array):
		sections.append(_section(float(s[0]), float(s[1]), float(s[2]), float(s[3]), float(s[4])))
	_loft(shell, sections, true, true)
	shell.generate_normals()
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = shell.commit()
	body.material_override = body_mat
	car.add_child(body)

	# ---- greenhouse ------------------------------------------------------------
	# The cabin is a lofted shell that *grows out of* the belt line: every section starts at
	# or below `belt`, so there is no gap for the glass to hover over. It is painted, and
	# the glass is laid onto its flanks and its front and back rakes - which is how a real
	# car is put together: painted pillars and roof, glass filling the apertures between.
	var cab := SurfaceTool.new()
	cab.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cab_sections: Array = []
	var cab_top := belt
	for s in (spec["cab"] as Array):
		cab_sections.append(_section(float(s[0]), float(s[1]), float(s[2]), float(s[3]), float(s[4])))
		cab_top = maxf(cab_top, float(s[3]))
	_loft(cab, cab_sections, true, true)
	cab.generate_normals()
	var greenhouse := MeshInstance3D.new()
	greenhouse.name = "Greenhouse"
	greenhouse.mesh = cab.commit()
	greenhouse.material_override = body_mat
	car.add_child(greenhouse)

	var cab_z_front: float = float((spec["cab"] as Array)[(spec["cab"] as Array).size() - 1][0])
	var cab_z_back: float = float((spec["cab"] as Array)[0][0])
	var cab_hw: float = 0.0
	for s in (spec["cab"] as Array):
		cab_hw = maxf(cab_hw, float(s[1]))

	# Side glass: a band of window between a painted sill and a painted roof, with a painted
	# B-pillar between the two panes. Sizing the glass to most of the cabin turned the whole
	# greenhouse black; a real car is mostly painted, with the glass as an aperture.
	var glass_h := cab_top - belt
	# No separate roof panel: the greenhouse loft is already painted in body colour, so a
	# panel on top of it was a plate floating above the roof - very obviously so on the van.

	for side in [-1.0, 1.0]:
		for pane in 2:
			var pane_len := (cab_z_front - cab_z_back) * 0.36
			var centre_z := 0.0
			if pane == 0:
				centre_z = cab_z_back + glass_h * 0.0 + pane_len * 0.62
			else:
				centre_z = cab_z_front - pane_len * 0.62
			var pane_mesh := BoxMesh.new()
			pane_mesh.size = Vector3(0.010, glass_h * 0.46, pane_len)
			var pane_node := MeshInstance3D.new()
			pane_node.name = "SideGlass"
			pane_node.mesh = pane_mesh
			pane_node.position = Vector3(float(side) * (cab_hw * 1.004),
				belt + glass_h * 0.58, centre_z)
			pane_node.material_override = glass_mat
			car.add_child(pane_node)
		# Chrome window surround along the belt, which lifts the whole flank.
		var trim := MeshInstance3D.new()
		var trim_mesh := BoxMesh.new()
		trim_mesh.size = Vector3(0.014, 0.018, (cab_z_front - cab_z_back) * 0.94)
		trim.mesh = trim_mesh
		trim.position = Vector3(float(side) * (cab_hw * 1.008), belt + glass_h * 0.32,
			(cab_z_front + cab_z_back) * 0.5)
		trim.material_override = chrome
		car.add_child(trim)

	# Windscreen and rear screen, raked to match the roof ends.
	var screen_len := 0.30
	var windscreen := MeshInstance3D.new()
	var w_mesh := BoxMesh.new()
	w_mesh.size = Vector3(cab_hw * 1.62, glass_h * 0.60, 0.016)
	windscreen.mesh = w_mesh
	windscreen.position = Vector3(0.0, belt + glass_h * 0.58, cab_z_front - screen_len * 0.5)
	windscreen.rotation.x = -deg_to_rad(26.0)
	windscreen.material_override = glass_mat
	car.add_child(windscreen)

	var rearscreen := MeshInstance3D.new()
	var r_mesh := BoxMesh.new()
	r_mesh.size = Vector3(cab_hw * 1.58, glass_h * 0.56, 0.016)
	rearscreen.mesh = r_mesh
	rearscreen.position = Vector3(0.0, belt + glass_h * 0.56, cab_z_back + screen_len * 0.5)
	rearscreen.rotation.x = deg_to_rad(30.0)
	rearscreen.material_override = glass_mat
	car.add_child(rearscreen)

	# ---- wheels ----------------------------------------------------------------
	# The tyre is the volume; the rim is inset into it; spokes sit inside the rim. A flat
	# disc of rim at the same radius as the tyre is the single most common "toy car" tell.
	var tyre := _tyre_mesh(wheel_r, 0.235)
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var hub := Node3D.new()
			hub.name = "Wheel"
			hub.position = Vector3(float(side) * track, wheel_r, float(end) * wheel_z)
			car.add_child(hub)
			var wheel := MeshInstance3D.new()
			wheel.mesh = tyre
			wheel.material_override = tyre_mat
			hub.add_child(wheel)
			# Everything in the wheel sits proud of the tyre's outer sidewall. The first
			# version put the rim and spokes *inside* the tyre volume, so from the side all
			# that was visible was a flat black disc - a wheel with nothing in it.
			var outer := float(side) * 0.125
			var dish := MeshInstance3D.new()
			var dish_mesh := CylinderMesh.new()
			dish_mesh.top_radius = wheel_r * 0.66
			dish_mesh.bottom_radius = wheel_r * 0.66
			dish_mesh.height = 0.26
			dish_mesh.radial_segments = 20
			dish.mesh = dish_mesh
			dish.rotation.z = PI * 0.5
			dish.position = Vector3(float(side) * 0.01, 0.0, 0.0)
			dish.material_override = rim_mat
			hub.add_child(dish)
			# Five spokes, on the outer face, so the wheel reads as a wheel side-on.
			for spoke in 5:
				var s_node := MeshInstance3D.new()
				var s_mesh := BoxMesh.new()
				s_mesh.size = Vector3(0.035, wheel_r * 1.10, 0.075)
				s_node.mesh = s_mesh
				s_node.material_override = rim_mat
				s_node.rotation.x = TAU * float(spoke) / 5.0
				s_node.position = Vector3(outer, 0.0, 0.0)
				hub.add_child(s_node)
			# Centre cap over the spokes.
			var hub_cap := MeshInstance3D.new()
			var cap_mesh := CylinderMesh.new()
			cap_mesh.top_radius = wheel_r * 0.22
			cap_mesh.bottom_radius = wheel_r * 0.20
			cap_mesh.height = 0.30
			cap_mesh.radial_segments = 14
			hub_cap.mesh = cap_mesh
			hub_cap.rotation.z = PI * 0.5
			hub_cap.material_override = chrome
			hub.add_child(hub_cap)
			# Brake disc behind the spokes, so the gaps between them are not see-through.
			var disc := MeshInstance3D.new()
			var disc_mesh := CylinderMesh.new()
			disc_mesh.top_radius = wheel_r * 0.52
			disc_mesh.bottom_radius = wheel_r * 0.52
			disc_mesh.height = 0.03
			disc_mesh.radial_segments = 16
			disc.mesh = disc_mesh
			disc.rotation.z = PI * 0.5
			disc.position = Vector3(-outer * 0.4, 0.0, 0.0)
			disc.material_override = dark_trim
			hub.add_child(disc)

	# ---- wheel arch lips -------------------------------------------------------
	# A body-coloured lip around each opening. Without it the wheel sits in a flat wall and
	# the flank reads as a slab with circles painted on it.
	# The inside of each wheel well, in flat black. The arch is a cutaway in the flank, so
	# what shows through it is the well - not a ring drawn around the tyre, which is what
	# the previous version produced and why the wheels looked like hoops.
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var well := MeshInstance3D.new()
			var well_mesh := CylinderMesh.new()
			well_mesh.top_radius = wheel_r * 1.16
			well_mesh.bottom_radius = wheel_r * 1.16
			well_mesh.height = 0.22
			well_mesh.radial_segments = 18
			well.mesh = well_mesh
			well.rotation.z = PI * 0.5
			well.position = Vector3(float(side) * (track - 0.20), wheel_r + 0.02,
				float(end) * wheel_z)
			well.material_override = dark_trim
			car.add_child(well)

	# Underbody: a dark slab closing the gap between the sills and the road. Without it the
	# car is see-through underneath, which reads as a cardboard cut-out from any low angle.
	var under := MeshInstance3D.new()
	var under_mesh := BoxMesh.new()
	under_mesh.size = Vector3(half_w * 1.86, 0.10, half_len * 1.80)
	under.mesh = under_mesh
	under.position = Vector3(0.0, 0.20, 0.0)
	under.material_override = dark_trim
	car.add_child(under)

	# ---- front end -------------------------------------------------------------
	var grille_w: float = float(style["grille"][0])
	var grille_h: float = float(style["grille"][1])
	var grille_r: float = float(style["grille"][2])
	var nose_half: float = 0.0
	for s in (spec["body"] as Array):
		if absf(float(s[0]) - nose_z) < 0.001:
			nose_half = float(s[1])
	var nose_bottom: float = 0.0
	var nose_top: float = 0.0
	for s in (spec["body"] as Array):
		if absf(float(s[0]) - nose_z) < 0.001:
			nose_bottom = float(s[2])
			nose_top = float(s[3])
	var grille_z := nose_z - 0.02
	var grille_centre := nose_bottom + (nose_top - nose_bottom) * 0.52

	var aperture := MeshInstance3D.new()
	var ap_mesh := BoxMesh.new()
	ap_mesh.size = Vector3(grille_w * 2.0, grille_h * 2.0, 0.05)
	aperture.mesh = ap_mesh
	aperture.position = Vector3(0.0, grille_centre, grille_z)
	aperture.rotation.x = -float(style["rake"])
	aperture.material_override = dark_trim
	car.add_child(aperture)

	# Horizontal bars inside the aperture: slats are what stop a grille reading as a hole.
	var slats := 3 if grille_h > 0.16 else 2
	for b in slats:
		var bar := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(grille_w * 1.98, 0.016, 0.035)
		bar.mesh = bar_mesh
		var frac := (float(b) + 0.5) / float(slats)
		bar.position = Vector3(0.0, grille_centre - grille_h * 0.9 + grille_h * 1.8 * frac, grille_z - 0.01)
		bar.rotation.x = -float(style["rake"])
		bar.material_override = chrome
		car.add_child(bar)

	# Grille surround, in the brand's chrome weight.
	var surround := MeshInstance3D.new()
	var surr_mesh := BoxMesh.new()
	surr_mesh.size = Vector3(grille_w * 2.0 + 0.035, grille_h * 2.0 + 0.035, 0.02)
	surround.mesh = surr_mesh
	surround.position = Vector3(0.0, grille_centre, grille_z + 0.018)
	surround.rotation.x = -float(style["rake"])
	surround.material_override = chrome
	car.add_child(surround)

	# Badge on the grille.
	var badge := MeshInstance3D.new()
	var badge_mesh := CylinderMesh.new()
	badge_mesh.top_radius = 0.055
	badge_mesh.bottom_radius = 0.055
	badge_mesh.height = 0.022
	badge_mesh.radial_segments = 16
	badge.mesh = badge_mesh
	badge.rotation.x = PI * 0.5
	badge.position = Vector3(0.0, grille_centre + grille_h * 0.35, grille_z - 0.03)
	badge.material_override = chrome
	car.add_child(badge)

	# Headlamps: wrapped to the corner, angled back with the nose.
	var lamp_hw: float = float(style["lamp"][0])
	var lamp_h: float = float(style["lamp"][1])
	for side in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		var lamp_mesh := BoxMesh.new()
		lamp_mesh.size = Vector3(lamp_hw * 2.0, lamp_h * 2.0, 0.05)
		lamp.mesh = lamp_mesh
		lamp.position = Vector3(float(side) * (nose_half - lamp_hw - 0.09), grille_centre + 0.10, grille_z)
		lamp.rotation.y = float(side) * deg_to_rad(7.0)
		lamp.rotation.x = -float(style["rake"])
		lamp.material_override = lamp_mat
		car.add_child(lamp)
		# Reflector bowl behind the lens, so the lamp has depth rather than being a sticker.
		var bowl := MeshInstance3D.new()
		var bowl_mesh := CylinderMesh.new()
		bowl_mesh.top_radius = lamp_hw * 0.55
		bowl_mesh.bottom_radius = lamp_hw * 0.35
		bowl_mesh.height = 0.05
		bowl_mesh.radial_segments = 12
		bowl.mesh = bowl_mesh
		bowl.rotation.x = PI * 0.5
		bowl.position = Vector3(float(side) * (nose_half - lamp_hw - 0.09), grille_centre + 0.10, grille_z + 0.035)
		bowl.material_override = chrome
		car.add_child(bowl)

	# Front bumper: a dark valance under the grille with a painted upper section.
	var bumper := MeshInstance3D.new()
	var bump_mesh := BoxMesh.new()
	bump_mesh.size = Vector3(nose_half * 1.96, 0.16, 0.10)
	bumper.mesh = bump_mesh
	bumper.position = Vector3(0.0, nose_bottom + 0.10, nose_z - 0.03)
	bumper.material_override = dark_trim
	car.add_child(bumper)
	# Number plate recess.
	var plate := MeshInstance3D.new()
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(0.34, 0.09, 0.012)
	plate.mesh = plate_mesh
	plate.position = Vector3(0.0, nose_bottom + 0.10, nose_z + 0.03)
	plate.material_override = chrome
	car.add_child(plate)

	# ---- rear end --------------------------------------------------------------
	var tail_half: float = 0.0
	for s in (spec["body"] as Array):
		if absf(float(s[0]) - tail_z) < 0.001:
			tail_half = float(s[1])
	var tail_bottom: float = 0.0
	var tail_top: float = 0.0
	for s in (spec["body"] as Array):
		if absf(float(s[0]) - tail_z) < 0.001:
			tail_bottom = float(s[2])
			tail_top = float(s[3])
	for side in [-1.0, 1.0]:
		var tail := MeshInstance3D.new()
		var tail_mesh := BoxMesh.new()
		tail_mesh.size = Vector3(0.26, 0.15, 0.05)
		tail.mesh = tail_mesh
		tail.position = Vector3(float(side) * (tail_half - 0.16), tail_bottom + (tail_top - tail_bottom) * 0.62, tail_z + 0.02)
		tail.material_override = tail_mat
		car.add_child(tail)
	# Rear bumper and exhaust.
	var r_bumper := MeshInstance3D.new()
	var rb_mesh := BoxMesh.new()
	rb_mesh.size = Vector3(tail_half * 1.94, 0.15, 0.09)
	r_bumper.mesh = rb_mesh
	r_bumper.position = Vector3(0.0, tail_bottom + 0.11, tail_z + 0.03)
	r_bumper.material_override = dark_trim
	car.add_child(r_bumper)
	var pipe := MeshInstance3D.new()
	var pipe_mesh := CylinderMesh.new()
	pipe_mesh.top_radius = 0.035
	pipe_mesh.bottom_radius = 0.035
	pipe_mesh.height = 0.12
	pipe_mesh.radial_segments = 10
	pipe.mesh = pipe_mesh
	pipe.rotation.x = PI * 0.5
	pipe.position = Vector3(tail_half * 0.55, tail_bottom + 0.09, tail_z - 0.02)
	pipe.material_override = chrome
	car.add_child(pipe)

	# ---- flank detail ----------------------------------------------------------
	# Shut lines between the doors, handles, mirrors on stalks, and a rocker sill. These are
	# the lines the eye uses to judge a car's length, so their absence makes any car read as
	# a single moulded lump.
	for side in [-1.0, 1.0]:
		for z_at in [cab_z_back + 0.10, cab_z_front - 0.42]:
			var line := MeshInstance3D.new()
			var line_mesh := BoxMesh.new()
			line_mesh.size = Vector3(0.008, belt - 0.30, 0.014)
			line.mesh = line_mesh
			line.position = Vector3(float(side) * (half_w * 0.995), 0.30 + (belt - 0.30) * 0.5, z_at)
			line.material_override = dark_trim
			car.add_child(line)
		for z_at in [cab_z_back + 0.24, cab_z_front - 0.56]:
			var handle := MeshInstance3D.new()
			var handle_mesh := BoxMesh.new()
			handle_mesh.size = Vector3(0.022, 0.035, 0.15)
			handle.mesh = handle_mesh
			handle.position = Vector3(float(side) * (half_w * 0.998), belt - 0.12, z_at)
			handle.material_override = chrome
			car.add_child(handle)
		# Mirror: head on a stalk, angled back, at the base of the A-pillar.
		var mirror := MeshInstance3D.new()
		var mirror_mesh := BoxMesh.new()
		mirror_mesh.size = Vector3(0.075, 0.085, 0.17)
		mirror.mesh = mirror_mesh
		mirror.position = Vector3(float(side) * (half_w + 0.10), belt + 0.06, cab_z_front - 0.20)
		mirror.rotation.y = float(side) * deg_to_rad(8.0)
		mirror.material_override = body_mat
		car.add_child(mirror)
		var mirror_glass := MeshInstance3D.new()
		var mg_mesh := BoxMesh.new()
		mg_mesh.size = Vector3(0.012, 0.065, 0.14)
		mirror_glass.mesh = mg_mesh
		mirror_glass.position = Vector3(float(side) * (half_w + 0.135), belt + 0.06, cab_z_front - 0.20)
		mirror_glass.material_override = glass_mat
		car.add_child(mirror_glass)
		var stalk := MeshInstance3D.new()
		var stalk_mesh := BoxMesh.new()
		stalk_mesh.size = Vector3(0.07, 0.022, 0.03)
		stalk.mesh = stalk_mesh
		stalk.position = Vector3(float(side) * (half_w + 0.045), belt + 0.02, cab_z_front - 0.14)
		stalk.material_override = dark_trim
		car.add_child(stalk)
		# Rocker sill.
		var sill := MeshInstance3D.new()
		var sill_mesh := BoxMesh.new()
		sill_mesh.size = Vector3(0.045, 0.07, maxf(wheel_z * 2.0 - 1.05, 1.2))
		sill.mesh = sill_mesh
		sill.position = Vector3(float(side) * (half_w * 0.99), 0.255, 0.0)
		sill.material_override = dark_trim
		car.add_child(sill)

	# Roof aerial, because a completely bare roof reads as unfinished.
	var aerial := MeshInstance3D.new()
	var aerial_mesh := CylinderMesh.new()
	aerial_mesh.top_radius = 0.004
	aerial_mesh.bottom_radius = 0.012
	aerial_mesh.height = 0.22
	aerial_mesh.radial_segments = 8
	aerial.mesh = aerial_mesh
	aerial.position = Vector3(0.0, cab_top + 0.11, cab_z_back + 0.35)
	aerial.rotation.x = deg_to_rad(14.0)
	aerial.material_override = dark_trim
	car.add_child(aerial)

	if collide_body:
		# The collider is a box around the *body*, not the roof: a collider that includes the
		# glass makes the car feel taller than it looks when the player walks past it.
		var shape := CollisionShape3D.new()
		shape.name = "Car"
		var box := BoxShape3D.new()
		box.size = Vector3(half_w * 2.0 + 0.06, cab_top, half_len * 2.0)
		shape.shape = box
		shape.position = at + Vector3(0.0, cab_top * 0.5, 0.0)
		shape.rotation.y = yaw
		collide_body.add_child(shape)

	return car


# ---------------------------------------------------------------- specs

## Real-vehicle proportions. `hl` half length, `hw` half width, `wr` tyre radius,
## `wb` half wheelbase, `track` half track - all metres off the road.
static func _spec(kind: String) -> Dictionary:
	if kind == "van":
		return {
			"hl": 2.62, "hw": 0.98, "wr": 0.36, "wb": 1.72, "track": 0.86,
			"body": [
				[-2.62, 0.74, 0.30, 0.92, 0.08],
				[-2.46, 0.90, 0.26, 1.02, 0.08],
				[-2.10, 0.97, 0.24, 1.06, 0.08],
				[-2.02, 0.97, 0.50, 1.06, 0.08],
				[-1.42, 0.97, 0.50, 1.08, 0.08],
				[-1.34, 0.98, 0.24, 1.10, 0.08],
				[0.00, 0.98, 0.24, 1.10, 0.08],
				[1.34, 0.98, 0.24, 1.10, 0.08],
				[1.42, 0.97, 0.50, 1.08, 0.08],
				[2.02, 0.97, 0.50, 1.06, 0.08],
				[2.10, 0.97, 0.24, 1.06, 0.08],
				[2.46, 0.88, 0.26, 0.96, 0.08],
				[2.62, 0.72, 0.30, 0.84, 0.08],
			],
			# A van is a tall box: the cabin runs the length of the load bay and closes
			# sharply at the windscreen, with a nearly vertical rear door.
			"cab": [
				[-2.42, 0.93, 0.92, 1.28, 0.05],
				[-2.22, 0.96, 0.92, 2.14, 0.07],
				[-1.60, 0.97, 0.92, 2.22, 0.07],
				[1.10, 0.97, 0.92, 2.22, 0.07],
				[1.70, 0.95, 0.92, 2.14, 0.07],
				[2.04, 0.90, 0.92, 1.70, 0.05],
				[2.18, 0.82, 0.92, 1.28, 0.05],
			],
		}
	if kind == "hatch":
		return {
			"hl": 2.02, "hw": 0.88, "wr": 0.31, "wb": 1.26, "track": 0.75,
			"body": [
				[-2.02, 0.70, 0.28, 0.94, 0.08],
				[-1.90, 0.82, 0.24, 1.00, 0.08],
				[-1.64, 0.87, 0.22, 1.02, 0.08],
				[-1.58, 0.87, 0.44, 1.02, 0.08],
				[-0.94, 0.87, 0.44, 1.02, 0.08],
				[-0.88, 0.88, 0.21, 1.02, 0.08],
				[0.00, 0.88, 0.21, 1.02, 0.08],
				[0.88, 0.88, 0.21, 1.02, 0.08],
				[0.94, 0.87, 0.44, 1.02, 0.08],
				[1.58, 0.87, 0.44, 1.02, 0.08],
				[1.64, 0.87, 0.22, 1.00, 0.08],
				[1.92, 0.80, 0.24, 0.94, 0.08],
				[2.02, 0.68, 0.28, 0.86, 0.08],
			],
			# Hatchback: steep rear screen close behind the back axle, tall roof that runs
			# well forward, short bonnet.
			"cab": [
				[-1.68, 0.79, 0.84, 1.16, 0.05],
				[-1.50, 0.85, 0.84, 1.36, 0.06],
				[-1.10, 0.87, 0.84, 1.45, 0.06],
				[-0.20, 0.87, 0.84, 1.46, 0.06],
				[0.70, 0.86, 0.84, 1.39, 0.06],
				[1.08, 0.83, 0.84, 1.18, 0.05],
				[1.26, 0.76, 0.84, 1.04, 0.05],
			],
		}
	# sedan: 4.6 m long, 1.82 m wide, 1.46 m tall.
	return {
		"hl": 2.30, "hw": 0.91, "wr": 0.33, "wb": 1.40, "track": 0.78,
		"body": [
			[-2.30, 0.76, 0.30, 0.96, 0.04],
			[-2.16, 0.87, 0.25, 1.00, 0.05],
			[-1.80, 0.90, 0.23, 1.03, 0.08],
			[-1.72, 0.90, 0.46, 1.03, 0.08],
			[-1.08, 0.90, 0.46, 1.03, 0.08],
			[-1.00, 0.91, 0.22, 1.04, 0.08],
			[0.00, 0.91, 0.22, 1.04, 0.08],
			[1.00, 0.91, 0.22, 1.04, 0.08],
			[1.08, 0.90, 0.46, 1.03, 0.08],
			[1.72, 0.90, 0.46, 1.03, 0.08],
			[1.80, 0.90, 0.23, 1.01, 0.06],
			[2.16, 0.87, 0.24, 0.99, 0.05],
			[2.30, 0.76, 0.26, 0.93, 0.04],
		],
		# Saloon: the cabin starts behind the rear axle line and the boot carries on past it.
		# Roofline peaks just behind the B-pillar and falls to both ends.
		"cab": [
			[-1.40, 0.66, 0.98, 1.06, 0.05],
			[-1.22, 0.72, 0.98, 1.26, 0.05],
			[-0.92, 0.76, 0.98, 1.42, 0.06],
			[-0.30, 0.78, 0.98, 1.46, 0.06],
			[0.55, 0.77, 0.98, 1.42, 0.06],
			[1.02, 0.72, 0.98, 1.24, 0.05],
			[1.24, 0.66, 0.98, 1.06, 0.05],
		],
	}


# ---------------------------------------------------------------- geometry

## One cross-section of the body: a rounded rectangle in the X/Y plane at depth `z`.
static func _section(z: float, half_w: float, y0: float, y1: float, corner: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var mid_y := (y0 + y1) * 0.5
	var half_h := maxf((y1 - y0) * 0.5, 0.02)
	var r: float = minf(corner, minf(half_w, half_h) * 0.92)
	var sw := half_w - r
	var sh := half_h - r
	for i in SIDES:
		var a := TAU * float(i) / float(SIDES)
		var ca := cos(a)
		var sa := sin(a)
		# Cast the sample ray to the rounded-rect boundary, then round the corner.
		var tx: float = 1.0e9 if absf(ca) < 0.0001 else sw / absf(ca)
		var ty: float = 1.0e9 if absf(sa) < 0.0001 else sh / absf(sa)
		var t: float = minf(tx, ty)
		var x := ca * t
		var y := sa * t
		var cx: float = clampf(x, -sw, sw)
		var cy: float = clampf(y, -sh, sh)
		var dx := x - cx
		var dy := y - cy
		var d: float = sqrt(maxf(dx * dx + dy * dy, 0.000001))
		pts.append(Vector3(cx + dx / d * r, mid_y + cy + dy / d * r, z))
	return pts


## Skins sections into a closed shell.
static func _loft(surface: SurfaceTool, sections: Array, cap_start: bool, cap_end: bool) -> void:
	for i in sections.size() - 1:
		var a_ring: PackedVector3Array = sections[i]
		var b_ring: PackedVector3Array = sections[i + 1]
		for j in SIDES:
			var j2 := (j + 1) % SIDES
			var a0 := a_ring[j]
			var a1 := a_ring[j2]
			var b0 := b_ring[j]
			var b1 := b_ring[j2]
			surface.add_vertex(a0)
			surface.add_vertex(b0)
			surface.add_vertex(b1)
			surface.add_vertex(a0)
			surface.add_vertex(b1)
			surface.add_vertex(a1)
	if cap_start and sections.size() > 0:
		_cap(surface, sections[0], false)
	if cap_end and sections.size() > 0:
		_cap(surface, sections[sections.size() - 1], true)


static func _cap(surface: SurfaceTool, ring: PackedVector3Array, at_front: bool) -> void:
	var centre := Vector3.ZERO
	for p in ring:
		centre += p
	centre /= float(ring.size())
	for j in SIDES:
		var j2 := (j + 1) % SIDES
		surface.add_vertex(centre)
		if at_front:
			surface.add_vertex(ring[j])
			surface.add_vertex(ring[j2])
		else:
			surface.add_vertex(ring[j2])
			surface.add_vertex(ring[j])


## A tyre: a tread band, two rounded shoulders and two walls. `width` is the full tread
## width; the wheel sits with its axis along X.
static func _tyre_mesh(radius: float, width: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := width * 0.5
	var shoulder := radius * 0.16
	var wall_r := radius - shoulder
	var steps := SIDES
	# Tread band.
	for i in steps:
		var a0 := TAU * float(i) / float(steps)
		var a1 := TAU * float(i + 1) / float(steps)
		var y0 := cos(a0) * radius
		var z0 := sin(a0) * radius
		var y1 := cos(a1) * radius
		var z1 := sin(a1) * radius
		surface.add_vertex(Vector3(-half, y0, z0))
		surface.add_vertex(Vector3(half, y0, z0))
		surface.add_vertex(Vector3(half, y1, z1))
		surface.add_vertex(Vector3(-half, y0, z0))
		surface.add_vertex(Vector3(half, y1, z1))
		surface.add_vertex(Vector3(-half, y1, z1))
	# Rounded shoulders and the side walls, for both sides.
	for side in [-1.0, 1.0]:
		var x_out := float(side) * half
		var x_in := float(side) * (half - shoulder * 0.9)
		for i in steps:
			var a0 := TAU * float(i) / float(steps)
			var a1 := TAU * float(i + 1) / float(steps)
			# Shoulder: from the tread edge in to the wall radius.
			surface.add_vertex(Vector3(x_out, cos(a0) * radius, sin(a0) * radius))
			surface.add_vertex(Vector3(x_in, cos(a0) * wall_r, sin(a0) * wall_r))
			surface.add_vertex(Vector3(x_in, cos(a1) * wall_r, sin(a1) * wall_r))
			surface.add_vertex(Vector3(x_out, cos(a0) * radius, sin(a0) * radius))
			surface.add_vertex(Vector3(x_in, cos(a1) * wall_r, sin(a1) * wall_r))
			surface.add_vertex(Vector3(x_out, cos(a1) * radius, sin(a1) * radius))
	surface.generate_normals()
	return surface.commit()


static func _body_top(spec: Dictionary) -> float:
	var top := 0.0
	for s in (spec["body"] as Array):
		top = maxf(top, float(s[3]))
	return top
