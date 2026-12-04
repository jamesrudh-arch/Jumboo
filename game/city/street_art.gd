extends RefCounted

## Graffiti, posters, drain covers, bin bags and kerbside clutter.
##
## A city street is worn. The wear is not decoration: the things at eye level and ankle
## level - tags on a wall, a flyposter behind a drainpipe, a wheelie bin, an oil stain, a
## cracked slab - are what tell the eye this is a place people have lived in for decades
## rather than a set that was built last week.
##
## Everything here is built from quads and boxes with the street texture set, so it costs
## almost nothing, but it is placed against real surfaces: tags go on walls, posters go at
## eye level beside doors, drains go in the gutter.

const TAG_COLOURS := [
	Color("2b4f7a"), Color("a63b52"), Color("d9a13b"), Color("3f7a5c"),
	Color("cfd2cf"), Color("7a3f8c"), Color("b8532f"),
]

## Horizontal distances from each road's centreline where a wall is likely to be.
const PLOT_FACE := 16.0

var rng: RandomNumberGenerator
var parent: Node3D
var _roads: Array = []


func _init(target: Node3D, seed_value: int) -> void:
	parent = target
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value


func build() -> void:
	_roads = (preload("res://city/city_plan.gd")).roads()
	_drains()
	_bags_and_crates()
	_oil_and_water()
	_kerb_clutter()


## Drain covers in the gutter, where they actually are: 3.5 m from the centre line.
func _drains() -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("22262a")
	iron.metallic = 0.8
	iron.roughness = 0.55
	for road in _roads:
		var a: Vector2 = road["start"]
		var b: Vector2 = road["end"]
		var along_x := absf(b.x - a.x) > absf(b.y - a.y)
		var length := a.distance_to(b)
		var count := int(length / 26.0)
		for i in count:
			var t := (float(i) + 0.5) / float(count)
			var p := a.lerp(b, t)
			for side in [-1.0, 1.0]:
				var inset: float = road["width"] * 0.5 - 1.1
				var at := Vector3(p.x, 0.045, p.y + side * inset) if along_x \
					else Vector3(p.x + side * inset, 0.045, p.y)
				var cover := MeshInstance3D.new()
				var mesh := BoxMesh.new()
				mesh.size = Vector3(0.55, 0.03, 0.42) if along_x else Vector3(0.42, 0.03, 0.55)
				cover.mesh = mesh
				cover.position = at
				cover.material_override = iron
				parent.add_child(cover)


## Bin bags and stacked crates at the kerb - the ordinary clutter a street service has not
## picked up yet.
func _bags_and_crates() -> void:
	var bag_mats := [
		_solid(Color("14181b"), 0.85), _solid(Color("1d2a22"), 0.85),
	]
	var crate := _solid(Color("4a4238"), 0.92)
	for road in _roads:
		var a: Vector2 = road["start"]
		var b: Vector2 = road["end"]
		var along_x := absf(b.x - a.x) > absf(b.y - a.y)
		var length := a.distance_to(b)
		var count := int(length / 18.0)
		for i in count:
			if rng.randf() > 0.6:
				continue
			var t := (float(i) + 0.5) / float(count)
			var p := a.lerp(b, t)
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var at := Vector3(p.x, 0.0, p.y + side * (road["width"] * 0.5 + 2.2)) if along_x \
				else Vector3(p.x + side * (road["width"] * 0.5 + 2.2), 0.0, p.y)
			var pile := rng.randi_range(2, 5)
			for k in pile:
				if rng.randf() < 0.7:
					var bag := MeshInstance3D.new()
					var sphere := SphereMesh.new()
					sphere.radius = rng.randf_range(0.26, 0.4)
					sphere.height = sphere.radius * 1.6
					sphere.radial_segments = 7
					sphere.rings = 4
					bag.mesh = sphere
					# Squashed: a bag droops rather than resting as a ball.
					bag.scale = Vector3(1.0, 0.7, 1.0)
					bag.position = at + Vector3(rng.randf_range(-0.5, 0.5), sphere.radius * 0.7,
						rng.randf_range(-0.5, 0.5))
					bag.material_override = bag_mats[k % bag_mats.size()]
					parent.add_child(bag)
				else:
					var box := MeshInstance3D.new()
					var mesh := BoxMesh.new()
					mesh.size = Vector3(0.5, 0.36, 0.4)
					box.mesh = mesh
					box.position = at + Vector3(rng.randf_range(-0.5, 0.5), 0.18 + float(k) * 0.02,
						rng.randf_range(-0.5, 0.5))
					box.rotation.y = rng.randf_range(0.0, TAU)
					box.material_override = crate
					parent.add_child(box)


## Oil, water and general staining on the carriageway. A perfectly even road surface is the
## single biggest tell of a rendered street as opposed to a photographed one.
func _oil_and_water() -> void:
	var oil := StandardMaterial3D.new()
	oil.albedo_color = Color(0.03, 0.032, 0.036, 1.0)
	oil.roughness = 0.22
	oil.metallic = 0.15
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.09, 0.11, 0.13, 1.0)
	water.roughness = 0.04
	water.metallic = 0.6
	for road in _roads:
		var a: Vector2 = road["start"]
		var b: Vector2 = road["end"]
		var along_x := absf(b.x - a.x) > absf(b.y - a.y)
		var length := a.distance_to(b)
		var count := int(length / 16.0)
		for i in count:
			var t := (float(i) + 0.5) / float(count)
			var p := a.lerp(b, t)
			var at := Vector3(p.x + rng.randf_range(-4.0, 4.0), 0.042, p.y) if along_x \
				else Vector3(p.x, 0.042, p.y + rng.randf_range(-4.0, 4.0))
			var patch := MeshInstance3D.new()
			var mesh := PlaneMesh.new()
			var size := rng.randf_range(0.9, 3.4)
			mesh.size = Vector2(size, size * rng.randf_range(0.5, 1.4))
			patch.mesh = mesh
			patch.position = at
			patch.rotation.y = rng.randf_range(0.0, TAU)
			patch.material_override = oil if rng.randf() < 0.7 else water
			parent.add_child(patch)


## Bollards, planters, a bench, a post box, blocked-off pavement works. The furniture that
## makes a pavement something other than a strip of slabs.
func _kerb_clutter() -> void:
	var steel := _solid(Color("2a3038"), 0.7)
	var planter := _solid(Color("5a4636"), 0.92)
	var soil := _solid(Color("2d2419"), 0.98)
	var leaves := _solid(Color("33482a"), 0.9)
	for road in _roads:
		var a: Vector2 = road["start"]
		var b: Vector2 = road["end"]
		var along_x := absf(b.x - a.x) > absf(b.y - a.y)
		var length := a.distance_to(b)
		var count := int(length / 24.0)
		for i in count:
			var t := (float(i) + 0.5) / float(count)
			var p := a.lerp(b, t)
			var side := -1.0 if i % 2 == 0 else 1.0
			var off: float = road["width"] * 0.5 + 1.6
			var at := Vector3(p.x, 0.0, p.y + side * off) if along_x \
				else Vector3(p.x + side * off, 0.0, p.y)
			var roll := rng.randf()
			if roll < 0.45:
				var bollard := MeshInstance3D.new()
				var mesh := CylinderMesh.new()
				mesh.top_radius = 0.06
				mesh.bottom_radius = 0.08
				mesh.height = 1.0
				mesh.radial_segments = 8
				bollard.mesh = mesh
				bollard.position = at + Vector3(0.0, 0.5, 0.0)
				bollard.material_override = steel
				parent.add_child(bollard)
			elif roll < 0.8:
				var box := MeshInstance3D.new()
				var mesh := BoxMesh.new()
				mesh.size = Vector3(0.9, 0.62, 0.9)
				box.mesh = mesh
				box.position = at + Vector3(0.0, 0.31, 0.0)
				box.material_override = planter
				parent.add_child(box)
				var fill := MeshInstance3D.new()
				var fill_mesh := BoxMesh.new()
				fill_mesh.size = Vector3(0.74, 0.12, 0.74)
				fill.mesh = fill_mesh
				fill.position = at + Vector3(0.0, 0.64, 0.0)
				fill.material_override = soil
				parent.add_child(fill)
				# Something growing over the top of it.
				for k in 5:
					var bush := MeshInstance3D.new()
					var sphere := SphereMesh.new()
					sphere.radius = rng.randf_range(0.16, 0.3)
					sphere.height = sphere.radius * 2.0
					sphere.radial_segments = 7
					sphere.rings = 4
					bush.mesh = sphere
					bush.position = at + Vector3(rng.randf_range(-0.25, 0.25),
						0.72 + rng.randf_range(0.0, 0.12), rng.randf_range(-0.25, 0.25))
					bush.material_override = leaves
					parent.add_child(bush)


func _solid(colour: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = rough
	return m
