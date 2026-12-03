extends Node3D

## Obstacles: the things that make a street a street rather than a corridor.
##
## Parked cars along the kerb, skips and dumpsters in the alleys, crates stacked outside
## shops, roadworks barriers, traffic cones, hydrant bollards and a couple of burned-out
## wrecks. Each has a collider, so they are cover and they are obstacles: Marcus has to
## walk round them, which is what makes the space feel like it has a floor plan.
##
## Placement is deterministic: the seed is fixed, so the same street appears every run and
## a capture can be repeated exactly. The cars come from `vehicle.gd`, which lofts a real
## body; everything else here is still small enough to build from boxes and cylinders.

const Vehicle := preload("res://city/vehicle.gd")
const SEED := 3311
const OBSTACLE_LAYER := 1

var _rng := RandomNumberGenerator.new()


func build() -> void:
	_rng.seed = SEED
	_parked_cars()
	_bins_and_skips()
	_crates()
	_roadworks()
	_bollards_and_cones()
	_wrecks()


func _material(colour: Color, rough: float = 0.7, metal: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _solid(size: Vector3, at: Vector3, yaw: float, body: StaticBody3D, node_name: String) -> void:
	var shape := CollisionShape3D.new()
	shape.name = node_name
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation.y = yaw
	body.add_child(shape)


## A parked car, built to the same proportions as the traffic in wildlife.gd so the street
## looks like one place. Some are slewed into the kerb, because a perfect row of cars reads
## as a car park rather than a street.
func _parked_cars() -> void:
	var body := StaticBody3D.new()
	body.name = "ParkedCars"
	body.collision_layer = OBSTACLE_LAYER
	add_child(body)
	# Kerb lines either side of the carriageway, and a few in the side streets.
	var spots: Array = []
	for i in 7:
		spots.append([Vector3(-11.5, 0.0, -150.0 + float(i) * 7.4), 0.0])
	for i in 5:
		spots.append([Vector3(11.5, 0.0, -96.0 - float(i) * 7.4), PI])
	for i in 4:
		spots.append([Vector3(-46.0 + float(i) * 9.0, 0.0, -44.0), PI * 0.5])
	for spot in spots:
		var at: Vector3 = spot[0]
		var yaw: float = spot[1] + _rng.randf_range(-0.06, 0.06)
		_make_parked_car(at, yaw, body)


func _make_parked_car(at: Vector3, yaw: float, body: StaticBody3D) -> void:
	# Paint from a plausible street palette rather than random RGB: a real kerb is full of
	# silver, black, white and the occasional dark red. The occasional colour is what makes
	# the row read as parked cars rather than a fleet.
	# Mid-tone colours dominate. The first palette was mostly near-black, and under a
	# morning sky a row of near-black cars reads as a row of dark lumps with no shape.
	var palette := [
		Color("b9c0c6"), Color("2b3238"), Color("dcdad4"), Color("4a5560"),
		Color("8d939a"), Color("6b2b28"), Color("2f4a66"), Color("a8a49c"),
		Color("3d5c4a"), Color("7d6a52"), Color("c4c8cb"), Color("55303f"),
	]
	var paint: Color = palette[_rng.randi() % palette.size()]
	# A little grime, so the paint is not showroom-uniform.
	paint = paint.lerp(Color("3a3630"), _rng.randf_range(0.0, 0.16))
	var roll := _rng.randf()
	var kind := "sedan"
	if roll > 0.82:
		kind = "van"
	elif roll > 0.6:
		kind = "hatch"
	Vehicle.build(self, at, yaw, paint, kind, body)


## Bins, skips and dumpsters in the alleys and outside the shops.
func _bins_and_skips() -> void:
	var body := StaticBody3D.new()
	body.name = "Bins"
	body.collision_layer = OBSTACLE_LAYER
	add_child(body)
	var steel := _material(Color("4c565e"), 0.8, 0.3)
	var green := _material(Color("31473a"), 0.85)
	for i in 16:
		var side := -1.0 if i % 2 == 0 else 1.0
		var at := Vector3(side * (13.5 + _rng.randf_range(0.0, 2.0)), 0.0,
			-152.0 + float(i) * 4.6 + _rng.randf_range(-1.0, 1.0))
		var skip := i % 5 == 0
		var size: Vector3 = Vector3(2.1, 1.1, 1.5) if skip else Vector3(0.85, 1.05, 0.8)
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		box.mesh = mesh
		box.position = at + Vector3(0.0, size.y * 0.5, 0.0)
		box.rotation.y = _rng.randf_range(-0.3, 0.3)
		box.material_override = steel if skip else green
		add_child(box)
		_solid(size, at + Vector3(0.0, size.y * 0.5, 0.0), box.rotation.y, body, "Bin")
		if skip:
			# A skip lid, half open.
			var lid := MeshInstance3D.new()
			var lid_mesh := BoxMesh.new()
			lid_mesh.size = Vector3(2.1, 0.08, 1.5)
			lid.mesh = lid_mesh
			lid.position = at + Vector3(0.0, 1.2, -0.5)
			lid.rotation.x = -0.5
			lid.material_override = steel
			add_child(lid)


## Crates stacked outside the shops: the thing Marcus should be able to smash later.
func _crates() -> void:
	var body := StaticBody3D.new()
	body.name = "Crates"
	body.collision_layer = OBSTACLE_LAYER
	add_child(body)
	var wood := _material(Color("7a5c3e"), 0.9)
	var stacks := [
		Vector3(-15.5, 0.0, -120.0), Vector3(-15.5, 0.0, -118.0),
		Vector3(15.0, 0.0, -86.0), Vector3(15.0, 0.0, -88.2),
		Vector3(-14.0, 0.0, -70.0), Vector3(16.5, 0.0, -134.0),
	]
	for at in stacks:
		var height := _rng.randi_range(1, 3)
		for level in height:
			var size := Vector3(0.9, 0.62, 0.9)
			var box := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = size
			box.mesh = mesh
			box.position = at + Vector3(_rng.randf_range(-0.1, 0.1), 0.31 + float(level) * 0.63, 0.0)
			box.rotation.y = _rng.randf_range(-0.25, 0.25)
			box.material_override = wood
			add_child(box)
		_solid(Vector3(1.0, 0.62 * float(height), 1.0), at + Vector3(0.0, 0.31 * float(height), 0.0), 0.0, body, "Crates")


## Roadworks: barriers and a hole in the road that Marcus cannot walk through.
func _roadworks() -> void:
	var body := StaticBody3D.new()
	body.name = "Roadworks"
	body.collision_layer = OBSTACLE_LAYER
	add_child(body)
	var orange := _material(Color("c25a2a"), 0.75)
	var white := _material(Color("d8d4c8"), 0.8)
	var sites := [Vector3(-6.5, 0.0, -102.0), Vector3(6.5, 0.0, -136.0)]
	for site in sites:
		for i in 3:
			var at: Vector3 = site + Vector3(float(i) * 1.9 - 1.9, 0.0, 0.0)
			var rail := MeshInstance3D.new()
			var rail_mesh := BoxMesh.new()
			rail_mesh.size = Vector3(1.8, 0.28, 0.08)
			rail.mesh = rail_mesh
			rail.position = at + Vector3(0.0, 0.92, 0.0)
			rail.material_override = white if i % 2 == 0 else orange
			add_child(rail)
			for leg in [-1.0, 1.0]:
				var post := MeshInstance3D.new()
				var post_mesh := BoxMesh.new()
				post_mesh.size = Vector3(0.08, 1.05, 0.08)
				post.mesh = post_mesh
				post.position = at + Vector3(0.85 * float(leg), 0.52, 0.0)
				post.material_override = orange
				add_child(post)
		_solid(Vector3(6.6, 1.05, 0.3), site + Vector3(0.0, 0.52, 0.0), 0.0, body, "Barrier")
		# The trench itself, filled with a dark slab so it reads as open ground.
		var trench := MeshInstance3D.new()
		var trench_mesh := BoxMesh.new()
		trench_mesh.size = Vector3(5.0, 0.04, 2.2)
		trench.mesh = trench_mesh
		trench.position = site + Vector3(0.0, 0.03, -1.7)
		trench.material_override = _material(Color("14181c"), 0.95)
		add_child(trench)


func _bollards_and_cones() -> void:
	var body := StaticBody3D.new()
	body.name = "Bollards"
	body.collision_layer = OBSTACLE_LAYER
	add_child(body)
	var orange := _material(Color("d9682c"), 0.7)
	var steel := _material(Color("5d6a70"), 0.6, 0.4)
	# Ten cones in a line across the carriageway, with a clear gap at the crossing.
	#
	# They used to run unbroken from x -13.2 to +12.9 at z -104, which is directly across the
	# mission's own route: the first objective is the shop at (6, -74) and the player starts
	# at (6, -120), so the line of cones sat wall-to-wall across the job. Cones three metres
	# apart are passable for a person who walks round them, which is fine for scenery and
	# useless for anything scripted - and it read as the player being stuck on nothing.
	# The gap is where the crossing is marked on the road.
	for i in 10:
		if i == 6 or i == 7:
			continue
		var at := Vector3(-13.2 + float(i) * 2.9, 0.0, -104.0)
		var cone := MeshInstance3D.new()
		var cone_mesh := CylinderMesh.new()
		cone_mesh.top_radius = 0.05
		cone_mesh.bottom_radius = 0.22
		cone_mesh.height = 0.62
		cone.mesh = cone_mesh
		cone.position = at + Vector3(0.0, 0.31, 0.0)
		cone.material_override = orange
		add_child(cone)
		_solid(Vector3(0.44, 0.62, 0.44), at + Vector3(0.0, 0.31, 0.0), 0.0, body, "Cone")
	for i in 14:
		var at := Vector3(12.6, 0.0, -156.0 + float(i) * 4.0)
		var post := MeshInstance3D.new()
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = 0.08
		post_mesh.bottom_radius = 0.1
		post_mesh.height = 0.9
		post.mesh = post_mesh
		post.position = at + Vector3(0.0, 0.45, 0.0)
		post.material_override = steel
		add_child(post)
		_solid(Vector3(0.2, 0.9, 0.2), at + Vector3(0.0, 0.45, 0.0), 0.0, body, "Bollard")


## Two burned-out wrecks: the street has a history, and a wreck is cover.
func _wrecks() -> void:
	var body := StaticBody3D.new()
	body.name = "Wrecks"
	body.collision_layer = OBSTACLE_LAYER
	add_child(body)
	var scorched := _material(Color("201d1b"), 0.95)
	for at in [Vector3(8.4, 0.0, -112.0), Vector3(-8.6, 0.0, -64.0)]:
		var car := Node3D.new()
		car.position = at
		car.rotation.y = _rng.randf_range(-0.6, 0.6)
		add_child(car)
		var shell := MeshInstance3D.new()
		var shell_mesh := BoxMesh.new()
		shell_mesh.size = Vector3(1.8, 0.62, 4.1)
		shell.mesh = shell_mesh
		shell.position.y = 0.52
		shell.material_override = scorched
		car.add_child(shell)
		var cabin := MeshInstance3D.new()
		var cabin_mesh := BoxMesh.new()
		cabin_mesh.size = Vector3(1.5, 0.4, 2.0)
		cabin.mesh = cabin_mesh
		cabin.position = Vector3(0.0, 1.0, -0.2)
		cabin.material_override = scorched
		car.add_child(cabin)
		_solid(Vector3(1.9, 1.2, 4.2), at + Vector3(0.0, 0.6, 0.0), car.rotation.y, body, "Wreck")
