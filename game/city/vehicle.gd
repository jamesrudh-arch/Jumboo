extends RefCounted

## Vehicles, lofted as continuous bodies.
##
## The first attempt at this was wrong in a way worth writing down: it built each
## cross-section as a horizontal ring and stacked them vertically, which produces a
## squashed column at the origin rather than a car. A vehicle body is lofted *along its
## length* - each cross-section is a rounded rectangle in the XY plane (width and height)
## at a given Z, and the shell is the skin between consecutive sections.
##
## That is what makes the shape read as a car at all: the nose is narrow and low, the
## bonnet rises to the shoulder, the flank is full width and full height, and the tail
## tapers back in. A stack of boxes cannot do that, which is why the parked cars looked
## like shipping containers.
##
## On top of the body:
## - a greenhouse lofted separately: narrower, set back, raked at the screen and falling at
##   the rear screen, so the daylight opening has a real silhouette
## - glass as its own surface with low roughness, so it reflects the sky
## - wheels as 16-sided cylinders, sunk into arches
## - a grille, badge, chrome bars, door shut lines, handles and mirrors: the details that
##   are most of what identifies one car from another
## - lamp clusters at the corners, emissive at night
##
## Deterministic, no assets, a few thousand triangles per car.

const SIDES := 16


# ---------------------------------------------------------------- geometry

## A closed outline in the XY plane at depth `z`: a rounded rectangle `half_w` wide and
## spanning `y0`..`y1`, sampled at `SIDES` points counter-clockwise.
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


## Skins sections into a closed shell with smoothed normals.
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


static func _wheel_mesh(radius: float, width: float, sides: int = SIDES) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := width * 0.5
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var y0 := cos(a0) * radius
		var z0 := sin(a0) * radius
		var y1 := cos(a1) * radius
		var z1 := sin(a1) * radius
		# Tyre wall.
		surface.add_vertex(Vector3(-half, y0, z0))
		surface.add_vertex(Vector3(half, y0, z0))
		surface.add_vertex(Vector3(half, y1, z1))
		surface.add_vertex(Vector3(-half, y0, z0))
		surface.add_vertex(Vector3(half, y1, z1))
		surface.add_vertex(Vector3(-half, y1, z1))
		# Hub faces.
		for hx in [-half, half]:
			var f := Vector3(float(hx), 0.0, 0.0)
			if float(hx) < 0.0:
				surface.add_vertex(f)
				surface.add_vertex(Vector3(hx, y1, z1))
				surface.add_vertex(Vector3(hx, y0, z0))
			else:
				surface.add_vertex(f)
				surface.add_vertex(Vector3(hx, y0, z0))
				surface.add_vertex(Vector3(hx, y1, z1))
	surface.generate_normals()
	return surface.commit()


# ---------------------------------------------------------------- profiles

## Wheel radius, wheelbase, and the two section stacks.
static func _spec(kind: String) -> Dictionary:
	if kind == "van":
		return {
			"wr": 0.40, "wb": 1.80, "hl": 2.55,
			"body": [
				[-2.55, 0.78, 0.52, 1.30, 0.14],
				[-2.42, 0.96, 0.40, 1.46, 0.18],
				[-1.90, 1.00, 0.34, 1.56, 0.20],
				[0.00, 1.00, 0.34, 1.60, 0.20],
				[1.60, 1.00, 0.34, 1.56, 0.20],
				[2.24, 0.98, 0.38, 1.36, 0.18],
				[2.42, 0.86, 0.44, 1.10, 0.16],
				[2.55, 0.72, 0.54, 0.90, 0.12],
			],
			"cab": [
				[-2.35, 0.86, 1.46, 1.72, 0.12],
				[-1.60, 0.94, 1.50, 2.14, 0.14],
				[1.40, 0.94, 1.50, 2.14, 0.14],
				[1.86, 0.88, 1.48, 1.96, 0.12],
				[2.10, 0.80, 1.44, 1.58, 0.10],
			],
		}
	if kind == "hatch":
		return {
			"wr": 0.32, "wb": 1.30, "hl": 1.94,
			"body": [
				[-1.94, 0.72, 0.50, 1.00, 0.12],
				[-1.80, 0.84, 0.42, 1.06, 0.14],
				[-1.30, 0.88, 0.38, 1.08, 0.16],
				[0.00, 0.88, 0.38, 1.08, 0.16],
				[1.20, 0.88, 0.40, 1.06, 0.16],
				[1.70, 0.84, 0.44, 1.00, 0.14],
				[1.88, 0.70, 0.52, 0.92, 0.12],
				[1.94, 0.58, 0.58, 0.84, 0.10],
			],
			"cab": [
				[-1.86, 0.74, 1.02, 1.30, 0.10],
				[-1.55, 0.80, 1.04, 1.46, 0.12],
				[0.20, 0.80, 1.04, 1.50, 0.12],
				[0.62, 0.74, 1.02, 1.36, 0.10],
				[0.94, 0.66, 1.00, 1.12, 0.08],
			],
		}
	# saloon
	return {
		"wr": 0.34, "wb": 1.42, "hl": 2.28,
		"body": [
			[-2.28, 0.74, 0.54, 1.00, 0.12],
			[-2.10, 0.88, 0.44, 1.08, 0.15],
			[-1.60, 0.92, 0.38, 1.12, 0.18],
			[-0.70, 0.92, 0.38, 1.14, 0.18],
			[0.30, 0.92, 0.38, 1.14, 0.18],
			[1.40, 0.92, 0.38, 1.10, 0.18],
			[1.92, 0.88, 0.42, 1.02, 0.15],
			[2.18, 0.82, 0.48, 0.94, 0.13],
			[2.28, 0.70, 0.56, 0.86, 0.11],
		],
		"cab": [
			[-1.70, 0.70, 1.10, 1.18, 0.08],
			[-1.48, 0.80, 1.12, 1.40, 0.10],
			[0.10, 0.82, 1.12, 1.46, 0.10],
			[0.58, 0.78, 1.10, 1.34, 0.09],
			[0.98, 0.66, 1.08, 1.14, 0.07],
		],
	}


# ---------------------------------------------------------------- the car

## Builds one car into `parent` at `at`, facing `yaw`. Returns the root node.
##
## Materials are made here so a car is self-contained; `collide_body` is a StaticBody3D to
## hang the collider on (traffic passes null). `lights_on` drives the lamp emission.
static func build(parent: Node3D, at: Vector3, yaw: float, paint: Color, kind: String,
		collide_body: StaticBody3D = null, lights_on: bool = true) -> Node3D:
	var spec := _spec(kind)
	var wr: float = spec["wr"]
	var wb: float = spec["wb"]
	var hl: float = spec["hl"]

	var car := Node3D.new()
	car.name = "Vehicle"
	car.position = at
	car.rotation.y = yaw
	parent.add_child(car)

	# --- body shell
	var body_surface := SurfaceTool.new()
	body_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body_sections: Array = []
	for s in (spec["body"] as Array):
		body_sections.append(_section(float(s[0]), float(s[1]), float(s[2]), float(s[3]), float(s[4])))
	_loft(body_surface, body_sections, true, true)
	body_surface.generate_normals()

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = paint
	body_mat.metallic = 0.62
	body_mat.roughness = 0.28
	# Clearcoat is the difference between car paint and coloured plastic in daylight.
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 0.85
	body_mat.clearcoat_roughness = 0.12
	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "Body"
	body_mesh.mesh = body_surface.commit()
	body_mesh.material_override = body_mat
	car.add_child(body_mesh)

	# --- greenhouse
	var cab_surface := SurfaceTool.new()
	cab_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cab_sections: Array = []
	for s in (spec["cab"] as Array):
		cab_sections.append(_section(float(s[0]), float(s[1]), float(s[2]), float(s[3]), float(s[4])))
	_loft(cab_surface, cab_sections, true, true)
	cab_surface.generate_normals()

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.07, 0.09, 0.11, 0.85)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic = 0.45
	glass_mat.roughness = 0.045
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cab_mesh := MeshInstance3D.new()
	cab_mesh.name = "Greenhouse"
	cab_mesh.mesh = cab_surface.commit()
	cab_mesh.material_override = glass_mat
	car.add_child(cab_mesh)

	# Painted roof and pillars over the glass: a cabin that is glass all the way over the
	# top reads as a bubble car rather than a saloon.
	var roof_top := 0.0
	var roof_front := 0.0
	var roof_back := 0.0
	var cab_hw := 0.0
	for s in (spec["cab"] as Array):
		roof_top = maxf(roof_top, float(s[3]))
		roof_front = maxf(roof_front, float(s[0]))
		roof_back = minf(roof_back, float(s[0])) if roof_back != 0.0 else float(s[0])
		cab_hw = maxf(cab_hw, float(s[1]))
	var roof_box := MeshInstance3D.new()
	var roof_mesh := BoxMesh.new()
	roof_mesh.size = Vector3(cab_hw * 2.0 * 0.94, 0.05, (roof_front - roof_back) * 0.52)
	roof_box.mesh = roof_mesh
	roof_box.position = Vector3(0.0, roof_top + 0.005, (roof_front + roof_back) * 0.5 - 0.12)
	roof_box.material_override = body_mat
	car.add_child(roof_box)
	# A-pillars and B-pillars, at the rake angles.
	for side in [-1.0, 1.0]:
		for pillar_z in [roof_front - 0.24, (roof_front + roof_back) * 0.5 - 0.1, roof_back + 0.22]:
			var pillar := MeshInstance3D.new()
			var p_mesh := BoxMesh.new()
			p_mesh.size = Vector3(0.055, 0.36, 0.075)
			pillar.mesh = p_mesh
			pillar.position = Vector3(side * cab_hw * 0.95, roof_top - 0.17, pillar_z)
			pillar.rotation.x = 0.0
			pillar.material_override = body_mat
			car.add_child(pillar)

	# --- wheels, sunk into the arches
	var tyre_mat := StandardMaterial3D.new()
	tyre_mat.albedo_color = Color(0.035, 0.038, 0.042)
	tyre_mat.roughness = 0.94
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.55, 0.58, 0.60)
	rim_mat.metallic = 0.92
	rim_mat.roughness = 0.30
	var wheel_mesh := _wheel_mesh(wr, 0.22)
	var rim_mesh := _wheel_mesh(wr * 0.58, 0.235, 12)
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var wheel := MeshInstance3D.new()
			wheel.name = "Wheel"
			wheel.mesh = wheel_mesh
			wheel.position = Vector3(float(side) * (0.92 * _body_width(spec) - 0.06), wr, float(end) * wb)
			wheel.material_override = tyre_mat
			car.add_child(wheel)
			var rim := MeshInstance3D.new()
			rim.mesh = rim_mesh
			rim.position = wheel.position
			rim.material_override = rim_mat
			car.add_child(rim)

	# --- front end
	var front_z: float = float((spec["body"] as Array)[(spec["body"] as Array).size() - 1][0])
	var nose_w: float = _body_width(spec)
	var belt: float = _body_top(spec)
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.70, 0.73, 0.75)
	chrome.metallic = 0.98
	chrome.roughness = 0.16
	var grille := MeshInstance3D.new()
	var grille_mesh := BoxMesh.new()
	grille_mesh.size = Vector3(nose_w * 1.05, 0.22, 0.06)
	grille.mesh = grille_mesh
	grille.position = Vector3(0.0, belt - 0.22, front_z - 0.02)
	var grille_mat := StandardMaterial3D.new()
	grille_mat.albedo_color = Color(0.025, 0.028, 0.032)
	grille_mat.metallic = 0.6
	grille_mat.roughness = 0.35
	grille.material_override = grille_mat
	car.add_child(grille)
	for b in 2:
		var bar := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(nose_w * 1.0, 0.028, 0.035)
		bar.mesh = bar_mesh
		bar.position = Vector3(0.0, belt - 0.16 - float(b) * 0.11, front_z + 0.01)
		bar.material_override = chrome
		car.add_child(bar)
	var badge := MeshInstance3D.new()
	var badge_mesh := CylinderMesh.new()
	badge_mesh.top_radius = 0.07
	badge_mesh.bottom_radius = 0.07
	badge_mesh.height = 0.02
	badge_mesh.radial_segments = 14
	badge.mesh = badge_mesh
	badge.rotation.x = PI * 0.5
	badge.position = Vector3(0.0, belt - 0.03, front_z + 0.015)
	badge.material_override = chrome
	car.add_child(badge)

	# --- lamps
	var head_colour := Color(0.95, 0.93, 0.86) if lights_on else Color(0.22, 0.22, 0.22)
	var tail_colour := Color(0.75, 0.09, 0.06) if lights_on else Color(0.20, 0.05, 0.05)
	for side in [-1.0, 1.0]:
		var head := MeshInstance3D.new()
		var head_mesh := BoxMesh.new()
		head_mesh.size = Vector3(0.40, 0.13, 0.05)
		head.mesh = head_mesh
		head.position = Vector3(float(side) * (nose_w * 0.5 - 0.26), belt - 0.05, front_z - 0.03)
		var head_mat := StandardMaterial3D.new()
		head_mat.albedo_color = head_colour
		head_mat.emission_enabled = lights_on
		head_mat.emission = head_colour
		head_mat.emission_energy_multiplier = 1.6
		head.material_override = head_mat
		car.add_child(head)
		var tail := MeshInstance3D.new()
		var tail_mesh := BoxMesh.new()
		tail_mesh.size = Vector3(0.38, 0.14, 0.05)
		tail.mesh = tail_mesh
		tail.position = Vector3(float(side) * (nose_w * 0.5 - 0.24), belt - 0.10, -front_z + 0.03)
		var tail_mat := StandardMaterial3D.new()
		tail_mat.albedo_color = tail_colour
		tail_mat.emission_enabled = lights_on
		tail_mat.emission = tail_colour
		tail_mat.emission_energy_multiplier = 1.2
		tail.material_override = tail_mat
		car.add_child(tail)

	# --- shut lines, handles, mirrors
	var shut_mat := StandardMaterial3D.new()
	shut_mat.albedo_color = Color(0.03, 0.034, 0.038)
	shut_mat.roughness = 0.85
	for side in [-1.0, 1.0]:
		for z_at in [-0.55, 0.62]:
			var line := MeshInstance3D.new()
			var line_mesh := BoxMesh.new()
			line_mesh.size = Vector3(0.012, (belt - 0.46) * 0.9, 0.02)
			line.mesh = line_mesh
			line.position = Vector3(float(side) * (nose_w * 0.5 + 0.002),
				0.46 + (belt - 0.46) * 0.45, z_at)
			line.material_override = shut_mat
			car.add_child(line)
			var handle := MeshInstance3D.new()
			var handle_mesh := BoxMesh.new()
			handle_mesh.size = Vector3(0.025, 0.045, 0.16)
			handle.mesh = handle_mesh
			handle.position = Vector3(float(side) * (nose_w * 0.5 + 0.012), belt - 0.17, z_at + 0.16)
			handle.material_override = chrome
			car.add_child(handle)
		var mirror := MeshInstance3D.new()
		var mirror_mesh := BoxMesh.new()
		mirror_mesh.size = Vector3(0.14, 0.09, 0.05)
		mirror.mesh = mirror_mesh
		mirror.position = Vector3(float(side) * (nose_w * 0.5 + 0.08), belt - 0.02, 0.86)
		mirror.material_override = body_mat
		car.add_child(mirror)
		var stalk := MeshInstance3D.new()
		var stalk_mesh := BoxMesh.new()
		stalk_mesh.size = Vector3(0.07, 0.03, 0.03)
		stalk.mesh = stalk_mesh
		stalk.position = Vector3(float(side) * (nose_w * 0.5 + 0.035), belt - 0.05, 0.86)
		stalk.material_override = shut_mat
		car.add_child(stalk)

	# --- wheel arches: a dark recessed panel behind each wheel. Without this the wheels
	# --- read as discs stuck to the side of a smooth body, which is the giveaway on every
	# --- low-effort car model ever made.
	var arch_mat := StandardMaterial3D.new()
	arch_mat.albedo_color = Color(0.018, 0.020, 0.024)
	arch_mat.roughness = 0.95
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var arch := MeshInstance3D.new()
			var arch_mesh := BoxMesh.new()
			arch_mesh.size = Vector3(0.06, wr * 2.2, wr * 2.4)
			arch.mesh = arch_mesh
			arch.position = Vector3(float(side) * (_body_width(spec) - 0.01), wr,
				float(end) * wb)
			arch.material_override = arch_mat
			car.add_child(arch)

	# --- a dark seam at the sill line, which breaks the flank.
	var seam := MeshInstance3D.new()
	var seam_mesh := BoxMesh.new()
	seam_mesh.size = Vector3(nose_w * 2.0 - 0.02, 0.045, hl * 1.35)
	seam.mesh = seam_mesh
	seam.position = Vector3(0.0, 0.40, 0.0)
	var seam_mat := StandardMaterial3D.new()
	seam_mat.albedo_color = Color(0.02, 0.024, 0.028)
	seam_mat.roughness = 0.9
	seam.material_override = seam_mat
	car.add_child(seam)

	if collide_body:
		var shape := CollisionShape3D.new()
		shape.name = "Car"
		var box := BoxShape3D.new()
		box.size = Vector3(nose_w * 2.0 + 0.1, roof_top + 0.1, hl * 2.0)
		shape.shape = box
		shape.position = Vector3(0.0, (roof_top + 0.1) * 0.5, 0.0)
		# The collider is added to a body that lives in world space, so it carries the car's
		# own placement. Added to the body, not the car: a collider on a moving child would
		# follow the child, and the body is the thing that never moves.
		shape.position = at + shape.position
		shape.rotation.y = yaw
		collide_body.add_child(shape)

	return car


static func _body_width(spec: Dictionary) -> float:
	var widest := 0.0
	for s in (spec["body"] as Array):
		widest = maxf(widest, float(s[1]))
	return widest


static func _body_top(spec: Dictionary) -> float:
	var top := 0.0
	for s in (spec["body"] as Array):
		top = maxf(top, float(s[3]))
	return top
