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
func _bird_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(surface, Vector3(0.10, 0.07, 0.26), Vector3.ZERO)
	# Wings, swept back the way a pigeon's are in level flight.
	_add_tri(surface, Vector3(0.0, 0.02, 0.06), Vector3(0.30, 0.04, -0.02), Vector3(0.0, 0.02, -0.06))
	_add_tri(surface, Vector3(0.0, 0.02, 0.06), Vector3(0.0, 0.02, -0.06), Vector3(-0.30, 0.04, -0.02))
	surface.generate_normals()
	mesh = surface.commit()
	return mesh


## A bat: two triangular wings around a small body, built as a quad pair so it can flap by
## scaling the instance - cheaper than a skeleton for something the size of a hand.
func _bat_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tri(surface, Vector3(0.0, 0.0, 0.06), Vector3(0.34, 0.0, 0.02), Vector3(0.0, 0.0, -0.05))
	_add_tri(surface, Vector3(0.0, 0.0, 0.06), Vector3(0.0, 0.0, -0.05), Vector3(-0.34, 0.0, 0.02))
	surface.generate_normals()
	return surface.commit()


func _build_birds() -> void:
	var count := 14
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("2b2f33")
	mat.roughness = 0.85
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _bird_mesh()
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
	mm.mesh = _bat_mesh()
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
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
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
		var lane: float = 3.4 * (1.0 if i % 4 < 2 else -1.0)
		car.set_meta("along_x", along_x)
		car.set_meta("lane", lane)
		car.set_meta("speed", _rng.randf_range(7.0, 13.0))
		car.set_meta("phase", _rng.randf_range(0.0, 1.0))
		car.set_meta("direction", 1.0 if i % 3 != 0 else -1.0)
		add_child(car)
		_cars.append(car)


func _make_car() -> Node3D:
	var car := Node3D.new()
	car.name = "Car"
	var colour: Color = CAR_COLOURS[_rng.randi_range(0, CAR_COLOURS.size() - 1)]
	var paint := StandardMaterial3D.new()
	paint.albedo_color = colour
	paint.metallic = 0.6
	paint.roughness = 0.35
	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.85, 0.65, 4.3)
	body.mesh = body_mesh
	body.position.y = 0.62
	body.material_override = paint
	car.add_child(body)

	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.6, 0.6, 2.1)
	cabin.mesh = cabin_mesh
	cabin.position = Vector3(0.0, 1.22, -0.15)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("131a20")
	glass.metallic = 0.4
	glass.roughness = 0.15
	cabin.material_override = glass
	car.add_child(cabin)

	var tyre := StandardMaterial3D.new()
	tyre.albedo_color = Color("0b0d0f")
	tyre.roughness = 0.95
	for side in [-1.0, 1.0]:
		for end in [-1.0, 1.0]:
			var wheel := MeshInstance3D.new()
			var wheel_mesh := BoxMesh.new()
			wheel_mesh.size = Vector3(0.24, 0.56, 0.56)
			wheel.mesh = wheel_mesh
			wheel.position = Vector3(0.86 * float(side), 0.3, 1.42 * float(end))
			wheel.material_override = tyre
			car.add_child(wheel)

	# Headlights: emissive panels plus a spot each, so the light actually lands on the road.
	for side in [-1.0, 1.0]:
		var lamp := MeshInstance3D.new()
		var lamp_mesh := BoxMesh.new()
		lamp_mesh.size = Vector3(0.34, 0.16, 0.08)
		lamp.mesh = lamp_mesh
		lamp.position = Vector3(0.6 * float(side), 0.62, 2.16)
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color("ffe9c4")
		glow.emission_enabled = true
		glow.emission = Color("ffe9c4")
		glow.emission_energy_multiplier = 2.2
		lamp.material_override = glow
		car.add_child(lamp)
		var beam := SpotLight3D.new()
		beam.light_color = Color("ffe6bd")
		beam.light_energy = 3.4
		beam.spot_range = 26.0
		beam.spot_angle = 32.0
		beam.position = Vector3(0.6 * float(side), 0.62, 2.2)
		beam.rotation = Vector3(deg_to_rad(-8.0), 0.0, 0.0)
		car.add_child(beam)

	# Tail lights: red, and the thing that makes traffic readable from behind.
	var tail := MeshInstance3D.new()
	var tail_mesh := BoxMesh.new()
	tail_mesh.size = Vector3(1.5, 0.14, 0.06)
	tail.mesh = tail_mesh
	tail.position = Vector3(0.0, 0.66, -2.16)
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color("c8382c")
	red.emission_enabled = true
	red.emission = Color("c8382c")
	red.emission_energy_multiplier = 1.6
	tail.material_override = red
	car.add_child(tail)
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
