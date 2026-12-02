extends Node3D

## The life in the street: birds on the wires, bats circling the lamps, insects around the
## sodium light, and traffic in the carriageway.
##
## A city at night with nothing moving in it reads as a model, which is exactly how the
## street was described. None of this is gameplay - it is the difference between a set and
## a place. Everything is generated, so it costs no disk and no assets.
##
## Deliberately cheap: birds and insects are MultiMeshes of one small mesh, bats are quads,
## and traffic is a handful of box-built cars on a loop. On a phone that is a rounding
## error next to a 200k-triangle scanned body.

const Vehicle := preload("res://city/vehicle.gd")
const ModelLibrary := preload("res://model_library.gd")
const CAR_COLOURS := [
	Color("2a3138"), Color("3d4650"), Color("6b5a4a"), Color("4a5a52"),
	Color("5b3a3a"), Color("8a8f92"),
]

var _birds: MultiMeshInstance3D = null
var _bird_count := 0
var _bird_seed: Array = []
var _bats: MultiMeshInstance3D = null
var _bat_seed: Array = []
var _insects: MultiMeshInstance3D = null
var _insect_seed: Array = []
var _cars: Array = []
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 90210
	_build_birds()
	_build_bats()
	_build_insects()
	_build_traffic()


func _process(dt: float) -> void:
	_time += dt
	_move_birds()
	_move_bats()
	_move_insects()
	_move_traffic(dt)


## A bird: a body and two wings, as one mesh so a flock is one draw call.
## A pigeon. Built from ellipsoids and flat panels with coherent proportions rather than
## ad-hoc triangle soup: a spindle body, a distinct head, a wedge tail, and two wings that
## are proper swept panels with a stepped trailing edge.
##
## Facing +Z. 35 cm long, 60 cm across the wings.
func _bird_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Body: one spindle, fattest at the breast.
	_ellipsoid(surface, Vector3(0.0, 0.0, 0.0), Vector3(0.036, 0.040, 0.090), 12)
	# Neck and head, stepped up and forward.
	_ellipsoid(surface, Vector3(0.0, 0.026, 0.070), Vector3(0.024, 0.026, 0.026), 10)
	_ellipsoid(surface, Vector3(0.0, 0.046, 0.092), Vector3(0.021, 0.021, 0.022), 10)
	# Beak: a short cone off the front of the head.
	_cone(surface, Vector3(0.0, 0.044, 0.112), Vector3(0.0, 0.040, 0.134), 0.008, 8)
	# Tail: a flat wedge, splayed, with a shallow notch.
	_quad(surface, Vector3(-0.030, 0.004, -0.078), Vector3(0.030, 0.004, -0.078),
		Vector3(0.052, 0.000, -0.170), Vector3(-0.052, 0.000, -0.170), true)
	# Wings: a swept panel each side, shoulder at the body, tip well out and slightly back.
	# The trailing edge steps twice, which is what gives a bird wing its shape.
	for side in [-1.0, 1.0]:
		var sgn := float(side)
		var shoulder := Vector3(sgn * 0.030, 0.014, 0.048)
		var mid := Vector3(sgn * 0.145, 0.010, -0.010)
		var tip := Vector3(sgn * 0.255, 0.004, -0.062)
		var inner_back := Vector3(sgn * 0.055, 0.010, -0.060)
		var mid_back := Vector3(sgn * 0.150, 0.006, -0.105)
		_quad(surface, shoulder, mid, mid_back, inner_back, false)
		_quad(surface, mid, tip, Vector3(sgn * 0.205, 0.004, -0.135), mid_back, false)
		# Primaries: three narrow fingers off the tip, so the wing ends in feathers.
		for f in 3:
			var t := float(f) / 3.0
			var base := mid.lerp(tip, 0.6 + t * 0.35)
			var back := Vector3(sgn * (0.215 + t * 0.030), 0.003, -0.120 - t * 0.030)
			_quad(surface, base, Vector3(sgn * (0.275 + t * 0.020), 0.002, -0.075 - t * 0.035),
				back, Vector3(sgn * (0.180 + t * 0.020), 0.004, -0.100 - t * 0.020), false)
	surface.generate_normals()
	return surface.commit()


## A bat. Membrane wings with scalloped trailing edges held between finger bones - the
## scallops are what make a bat read as a bat and not as a small bird.
func _bat_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ellipsoid(surface, Vector3(0.0, 0.0, 0.0), Vector3(0.024, 0.022, 0.040), 10)
	_ellipsoid(surface, Vector3(0.0, 0.016, 0.044), Vector3(0.018, 0.017, 0.019), 8)
	# Ears: two flat triangles standing above the head.
	for side in [-1.0, 1.0]:
		var sgn := float(side)
		surface.add_vertex(Vector3(sgn * 0.006, 0.026, 0.046))
		surface.add_vertex(Vector3(sgn * 0.020, 0.048, 0.040))
		surface.add_vertex(Vector3(sgn * 0.022, 0.026, 0.058))
		surface.add_vertex(Vector3(sgn * 0.006, 0.026, 0.046))
		surface.add_vertex(Vector3(sgn * 0.022, 0.026, 0.058))
		surface.add_vertex(Vector3(sgn * 0.016, 0.048, 0.044))
	# Wings: three membrane panels a side, each scalloped between the finger bones.
	for side in [-1.0, 1.0]:
		var sgn := float(side)
		var bone_x := [0.022, 0.105, 0.190, 0.255]
		var bone_z := [0.030, 0.020, -0.010, -0.048]
		for k in 3:
			var root := Vector3(sgn * bone_x[k], 0.004, bone_z[k])
			var nxt := Vector3(sgn * bone_x[k + 1], 0.004, bone_z[k + 1])
			# The scallop dips back between the bones.
			var dip := Vector3(sgn * (bone_x[k] + bone_x[k + 1]) * 0.5, 0.002,
				(bone_z[k] + bone_z[k + 1]) * 0.5 - 0.055)
			surface.add_vertex(root)
			surface.add_vertex(nxt)
			surface.add_vertex(dip)
			surface.add_vertex(nxt)
			surface.add_vertex(root)
			surface.add_vertex(dip)
	surface.generate_normals()
	return surface.commit()


## A moth: furry body, two fore wings and two hind wings, feathered antennae. Ninety flat
## quads at head height is not a moth, it is a cloud of pixels.
func _moth_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ellipsoid(surface, Vector3(0.0, 0.0, 0.0), Vector3(0.006, 0.006, 0.020), 8)
	_ellipsoid(surface, Vector3(0.0, 0.004, 0.020), Vector3(0.005, 0.005, 0.007), 6)
	for side in [-1.0, 1.0]:
		var sgn := float(side)
		# Fore wing: a rounded blade angled forward.
		_quad(surface, Vector3(sgn * 0.004, 0.002, 0.010), Vector3(sgn * 0.034, 0.004, 0.026),
			Vector3(sgn * 0.030, 0.002, -0.004), Vector3(sgn * 0.004, 0.002, -0.002), true)
		# Hind wing, smaller, further back.
		_quad(surface, Vector3(sgn * 0.004, 0.001, -0.002), Vector3(sgn * 0.026, 0.003, -0.012),
			Vector3(sgn * 0.016, 0.001, -0.026), Vector3(sgn * 0.004, 0.001, -0.018), true)
		# Feathered antenna: a thin swept blade.
		_quad(surface, Vector3(sgn * 0.002, 0.009, 0.024), Vector3(sgn * 0.014, 0.016, 0.038),
			Vector3(sgn * 0.011, 0.015, 0.040), Vector3(sgn * 0.003, 0.009, 0.026), true)
	surface.generate_normals()
	return surface.commit()


## A rat: spindle body, pointed snout, round ears, four legs and a long naked tail that
## trails behind. The tail is what makes it a rat rather than a mouse-shaped blob, so it is
## built as a chain of tapering segments that curls away from the body.
func _rat_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Body: one spindle, 22 cm nose to rump.
	_ellipsoid(surface, Vector3(0.0, 0.0, 0.0), Vector3(0.032, 0.030, 0.075), 12)
	# Haunch, slightly fuller than the shoulders.
	_ellipsoid(surface, Vector3(0.0, -0.004, -0.040), Vector3(0.034, 0.032, 0.045), 10)
	# Head and pointed snout.
	_ellipsoid(surface, Vector3(0.0, 0.006, 0.072), Vector3(0.023, 0.022, 0.026), 10)
	_cone(surface, Vector3(0.0, 0.004, 0.090), Vector3(0.0, 0.000, 0.118), 0.011, 8)
	# Ears: small rounded discs, not hemispheres.
	for side in [-1.0, 1.0]:
		var sgn := float(side)
		_ellipsoid(surface, Vector3(sgn * 0.019, 0.020, 0.078), Vector3(0.011, 0.012, 0.004), 8)
	# Legs: four short stubs under the body.
	for side in [-1.0, 1.0]:
		for end in [1.0, -1.0]:
			var x := float(side) * 0.022
			var z := 0.040 * float(end)
			_ellipsoid(surface, Vector3(x, -0.026, z), Vector3(0.007, 0.014, 0.008), 6)
	# Tail: tapering segments curling back and down.
	var segs := 8
	var tz := -0.078
	var ty := -0.002
	for k in segs:
		var t := float(k) / float(segs)
		var r := 0.0065 * (1.0 - t * 0.78)
		tz -= 0.020 + t * 0.008
		ty += t * 0.004
		_ellipsoid(surface, Vector3(0.0, ty, tz), Vector3(r, r, 0.017), 6)
	surface.generate_normals()
	return surface.commit()


## A flat quad from four corners. `two_sided` emits both windings so the panel is visible
## from underneath, which matters for wings seen from below against a sky.
func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		two_sided: bool) -> void:
	surface.add_vertex(a); surface.add_vertex(b); surface.add_vertex(c)
	surface.add_vertex(a); surface.add_vertex(c); surface.add_vertex(d)
	if two_sided:
		surface.add_vertex(a); surface.add_vertex(c); surface.add_vertex(b)
		surface.add_vertex(a); surface.add_vertex(d); surface.add_vertex(c)


## A cone from `base` to `tip`, for beaks and snouts.
func _cone(surface: SurfaceTool, base: Vector3, tip: Vector3, radius: float, steps: int) -> void:
	var axis := (tip - base).normalized()
	var up := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
	var u := axis.cross(up).normalized()
	var v := axis.cross(u).normalized()
	for i in steps:
		var a0 := TAU * float(i) / float(steps)
		var a1 := TAU * float(i + 1) / float(steps)
		var p0 := base + (u * cos(a0) + v * sin(a0)) * radius
		var p1 := base + (u * cos(a1) + v * sin(a1)) * radius
		surface.add_vertex(p0); surface.add_vertex(tip); surface.add_vertex(p1)
		surface.add_vertex(base); surface.add_vertex(p0); surface.add_vertex(p1)
## Lofts elliptical rings along Z. Sections are [z, radius_x, radius_y].
func _loft_ellipse(surface: SurfaceTool, sections: Array, steps: int) -> void:
	for i in sections.size() - 1:
		var a: Array = sections[i]
		var b: Array = sections[i + 1]
		for j in steps:
			var t0 := TAU * float(j) / float(steps)
			var t1 := TAU * float(j + 1) / float(steps)
			var a0 := Vector3(cos(t0) * float(a[1]), sin(t0) * float(a[2]), float(a[0]))
			var a1 := Vector3(cos(t1) * float(a[1]), sin(t1) * float(a[2]), float(a[0]))
			var b0 := Vector3(cos(t0) * float(b[1]), sin(t0) * float(b[2]), float(b[0]))
			var b1 := Vector3(cos(t1) * float(b[1]), sin(t1) * float(b[2]), float(b[0]))
			surface.add_vertex(a0); surface.add_vertex(b0); surface.add_vertex(b1)
			surface.add_vertex(a0); surface.add_vertex(b1); surface.add_vertex(a1)


## A low-poly ellipsoid, built as latitude rings so it is smooth enough to read as organic
## at the sizes these animals are seen.
func _ellipsoid(surface: SurfaceTool, centre: Vector3, radii: Vector3, steps: int) -> void:
	var rings := maxi(steps / 2, 3)
	for i in rings:
		var v0 := PI * float(i) / float(rings)
		var v1 := PI * float(i + 1) / float(rings)
		for j in steps:
			var u0 := TAU * float(j) / float(steps)
			var u1 := TAU * float(j + 1) / float(steps)
			var p00 := centre + Vector3(sin(v0) * cos(u0) * radii.x, cos(v0) * radii.y, sin(v0) * sin(u0) * radii.z)
			var p01 := centre + Vector3(sin(v0) * cos(u1) * radii.x, cos(v0) * radii.y, sin(v0) * sin(u1) * radii.z)
			var p10 := centre + Vector3(sin(v1) * cos(u0) * radii.x, cos(v1) * radii.y, sin(v1) * sin(u0) * radii.z)
			var p11 := centre + Vector3(sin(v1) * cos(u1) * radii.x, cos(v1) * radii.y, sin(v1) * sin(u1) * radii.z)
			surface.add_vertex(p00); surface.add_vertex(p10); surface.add_vertex(p11)
			surface.add_vertex(p00); surface.add_vertex(p11); surface.add_vertex(p01)


## A cooked Blender model, as a mesh, scaled to the size the game wants.
##
## The animals are modelled at their real size - 35 cm pigeon, 4.5 cm bat - and the flock
## draws them larger so they are legible from thirty metres. Scaling the mesh rather than the
## instances keeps the MultiMesh transforms meaningful for movement.
##
## Returns null when the record was not cooked, and the caller falls back to the procedural
## mesh, so a checkout without a Blender run still has birds in the sky.
func _cooked(prop: String, scale_to: float, real_size: float) -> ArrayMesh:
	if not ModelLibrary.exists(prop):
		return null
	var mesh := ModelLibrary.build_mesh(prop)
	if mesh == null:
		return null
	var factor := scale_to / maxf(real_size, 0.001)
	var scaled := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for v in verts.size():
			verts[v] *= factor
		arrays[Mesh.ARRAY_VERTEX] = verts
		scaled.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		scaled.surface_set_material(i, mesh.surface_get_material(i))
	return scaled


func _build_birds() -> void:
	var count := 14
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("2b2f33")
	mat.roughness = 0.85
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	# A pigeon is 0.35 m nose to tail. At flock distance that is a pixel, so the flock is
	# drawn at 0.9 m - about the size a bird looks at 40 m.
	var pigeon := _cooked("pigeon", 0.9, 0.35)
	mm.mesh = pigeon if pigeon != null else _bird_mesh()
	mm.instance_count = count
	_birds = MultiMeshInstance3D.new()
	_birds.name = "Birds"
	_birds.multimesh = mm
	_birds.material_override = mat
	_birds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_birds)
	_bird_count = count
	for i in count:
		# A flock is a cloud around one point: birds sit on the wires, then move together.
		_bird_seed.append({
			"centre": Vector3(_rng.randf_range(-30.0, 30.0), _rng.randf_range(7.0, 11.0), _rng.randf_range(-150.0, -110.0)),
			"radius": _rng.randf_range(1.5, 7.0),
			"speed": _rng.randf_range(0.25, 0.7),
			"phase": _rng.randf_range(0.0, TAU),
			"bob": _rng.randf_range(0.4, 1.4),
		})


func _build_bats() -> void:
	var count := 18
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("14181c")
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bat := _cooked("bat", 0.55, 0.22)
	mm.mesh = bat if bat != null else _bat_mesh()
	mm.instance_count = count
	_bats = MultiMeshInstance3D.new()
	_bats.name = "Bats"
	_bats.multimesh = mm
	_bats.material_override = mat
	_bats.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bats)
	for i in count:
		# Bats orbit the lamps, where the insects are. That is what they do.
		_bat_seed.append({
			"centre": Vector3(_rng.randf_range(-20.0, 24.0), _rng.randf_range(4.0, 7.0), _rng.randf_range(-140.0, -108.0)),
			"radius": _rng.randf_range(1.2, 4.5),
			"speed": _rng.randf_range(0.9, 1.9),
			"phase": _rng.randf_range(0.0, TAU),
			"tilt": _rng.randf_range(-0.4, 0.4),
		})


func _build_insects() -> void:
	var count := 90
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.92, 0.72, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var moth := _cooked("moth", 0.09, 0.030)
	mm.mesh = moth if moth != null else _moth_mesh()
	mm.instance_count = count
	_insects = MultiMeshInstance3D.new()
	_insects.name = "Insects"
	_insects.multimesh = mm
	_insects.material_override = mat
	_insects.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_insects)
	for i in count:
		_insect_seed.append({
			"centre": Vector3(_rng.randf_range(-18.0, 22.0), _rng.randf_range(2.4, 6.4), _rng.randf_range(-142.0, -106.0)),
			"radius": _rng.randf_range(0.2, 1.5),
			"speed": _rng.randf_range(1.6, 4.2),
			"phase": _rng.randf_range(0.0, TAU),
			"bob": _rng.randf_range(0.1, 0.8),
		})


func _move_birds() -> void:
	if _birds == null:
		return
	var mm := _birds.multimesh
	for i in _bird_count:
		var s: Dictionary = _bird_seed[i]
		var centre: Vector3 = s["centre"]
		var t: float = _time * float(s["speed"]) + float(s["phase"])
		var offset := Vector3(cos(t) * float(s["radius"]), sin(t * 1.7) * float(s["bob"]),
			sin(t) * float(s["radius"]) * 0.6)
		var at := centre + offset
		# Face the direction of travel: birds glide, they do not slide.
		var next := centre + Vector3(cos(t + 0.1) * float(s["radius"]), sin((t + 0.1) * 1.7) * float(s["bob"]),
			sin(t + 0.1) * float(s["radius"]) * 0.6)
		var dir := (next - at)
		var basis := Basis()
		if dir.length() > 0.0001:
			basis = Basis.looking_at(dir.normalized(), Vector3.UP)
		mm.set_instance_transform(i, Transform3D(basis, at))


func _move_bats() -> void:
	if _bats == null:
		return
	var mm := _bats.multimesh
	for i in mm.instance_count:
		var s: Dictionary = _bat_seed[i]
		var centre: Vector3 = s["centre"]
		var t: float = _time * float(s["speed"]) + float(s["phase"])
		var r: float = s["radius"]
		var at := centre + Vector3(cos(t) * r, sin(t * 2.3) * r * 0.5, sin(t) * r)
		var next := centre + Vector3(cos(t + 0.12) * r, sin((t + 0.12) * 2.3) * r * 0.5, sin(t + 0.12) * r)
		var dir := next - at
		var basis := Basis()
		if dir.length() > 0.0001:
			basis = Basis.looking_at(dir.normalized(), Vector3.UP)
		# Flap: the wings are the instance's own width, so scaling x reads as a beat.
		var flap: float = 0.55 + absf(sin(_time * 9.0 + float(s["phase"]))) * 0.75
		basis = basis.scaled(Vector3(flap, 1.0, 1.0))
		basis = basis.rotated(basis.z.normalized(), float(s["tilt"]))
		mm.set_instance_transform(i, Transform3D(basis, at))


func _move_insects() -> void:
	if _insects == null:
		return
	var mm := _insects.multimesh
	for i in mm.instance_count:
		var s: Dictionary = _insect_seed[i]
		var centre: Vector3 = s["centre"]
		var t: float = _time * float(s["speed"]) + float(s["phase"])
		var r: float = s["radius"]
		var at := centre + Vector3(cos(t) * r, sin(t * 1.9) * float(s["bob"]), sin(t * 1.3) * r)
		mm.set_instance_transform(i, Transform3D(Basis(), at))


## Traffic. Cars loop the two avenues that cross the playable block. Headlights are the
## reason this matters: a pair of moving lights at the end of a street is the cheapest way
## to make a city feel inhabited.
func _build_traffic() -> void:
	for i in 6:
		var along_x := i % 2 == 0
		var car := _make_car()
		# `Vehicle.build` parents the car onto the node it is given. Building onto `self`
		# and then adding it again produced "Can't add child 'Car' to 'Wildlife', already has
		# a parent 'Wildlife'" six times per boot - and, because the second `add_child` fails,
		# left the car in the tree but *not* in `_cars` in the order the loop assumed.
		if car.get_parent() != self:
			add_child(car)
		var lane: float = 3.4 * (1.0 if i % 4 < 2 else -1.0)
		car.set_meta("along_x", along_x)
		car.set_meta("lane", lane)
		car.set_meta("speed", _rng.randf_range(7.0, 13.0))
		car.set_meta("phase", _rng.randf_range(0.0, 1.0))
		car.set_meta("direction", 1.0 if i % 3 != 0 else -1.0)
		_cars.append(car)


func _make_car() -> Node3D:
	# Same lofted body as the parked cars, so moving and stationary traffic are the same
	# machine. Headlight beams are added here because traffic lights the road and a parked
	# car does not.
	var colour: Color = CAR_COLOURS[_rng.randi_range(0, CAR_COLOURS.size() - 1)]
	var kind := "sedan"
	var roll := _rng.randf()
	if roll > 0.86:
		kind = "van"
	elif roll > 0.66:
		kind = "hatch"
	var car := Vehicle.build(self, Vector3.ZERO, 0.0, colour, kind, null, true)
	car.name = "Car"
	for side in [-1.0, 1.0]:
		var beam := SpotLight3D.new()
		beam.light_color = Color("ffe6bd")
		beam.light_energy = 3.4
		beam.spot_range = 26.0
		beam.spot_angle = 32.0
		beam.position = Vector3(0.6 * float(side), 0.66, 2.1)
		beam.rotation = Vector3(deg_to_rad(-8.0), 0.0, 0.0)
		car.add_child(beam)
	return car


func _move_traffic(dt: float) -> void:
	for car in _cars:
		if not is_instance_valid(car):
			continue
		var along_x: bool = car.get_meta("along_x", true)
		var lane: float = car.get_meta("lane", 3.4)
		var speed: float = car.get_meta("speed", 9.0)
		var direction: float = car.get_meta("direction", 1.0)
		var phase: float = car.get_meta("phase", 0.0)
		# A loop long enough that the wrap is never on screen: the cars run past the block
		# and reappear a hundred metres off, not through the player.
		var span := 260.0
		var travel: float = fmod(_time * speed + phase * span, span)
		var along: float = -130.0 + travel
		if along_x:
			car.position = Vector3(along, 0.0, -140.0 + lane)
			car.rotation.y = PI * 0.5 * direction
		else:
			car.position = Vector3(-140.0 + lane, 0.0, along - 10.0)
			car.rotation.y = 0.0 if direction > 0.0 else PI
		car.visible = absf(along) < 150.0


## Bats come out at dusk and go to ground at dawn. They were flying at eight in the
## morning, in numbers, across a blue sky - which read as debris, not wildlife.
func set_night(is_night: bool) -> void:
	if _bats != null and is_instance_valid(_bats):
		_bats.visible = is_night


func _add_box(surface: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var h := size * 0.5
	var corners := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z),
		Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z),
		Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[0, 1, 2], [0, 2, 3], [4, 6, 5], [4, 7, 6],
		[0, 4, 5], [0, 5, 1], [3, 2, 6], [3, 6, 7],
		[0, 3, 7], [0, 7, 4], [1, 5, 6], [1, 6, 2],
	]
	for face in faces:
		for idx in face:
			surface.add_vertex(corners[idx] + at)


func _add_tri(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
