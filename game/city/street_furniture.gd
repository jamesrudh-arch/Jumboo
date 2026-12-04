extends RefCounted

## Street furniture: the things that make a road a street rather than a blockout.
##
## Split out of `street_builder.gd` on purpose. That file had grown past what this
## engine build's script parser will accept in one go - it reported "Could not preload
## resource script" with no line number, which is what a parser limit looks like from
## the outside. One concern per file also makes the furniture tunable without touching
## the road geometry.
##
## Deliberately plain: no inline ternary expressions, short parameter lists, explicit
## types on every local. This build's parser rejects the compact forms that desktop
## Godot accepts, and the rejection is a file-level failure with no line number.

const PLAN := preload("res://city/city_plan.gd")
const ModelLibrary := preload("res://model_library.gd")
const PAVEMENT_W := 3.4

var host: Node3D = null
var materials: Dictionary = {}


func _init(parent: Node3D, mats: Dictionary) -> void:
	host = parent
	materials = mats


func build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717
	var mats := {
		"metal": materials["plinth"],
		"dark": materials["reveal"],
		"paper": _emissive(Color("d8d2c2"), 0.25),
		"hydrant": _emissive(Color("E88771"), 0.55),
		"steel": materials["accent"],
	}

	for seg in PLAN.roads():
		var start: Vector2 = seg["start"]
		var finish: Vector2 = seg["end"]
		var width: float = float(seg["width"])
		var along_x: bool = absf(finish.x - start.x) > absf(finish.y - start.y)
		var mid: Vector2 = (start + finish) * 0.5
		var route := Vector2(0.0, 1.0)
		var lateral := Vector2(1.0, 0.0)
		if along_x:
			route = Vector2(1.0, 0.0)
			lateral = Vector2(0.0, 1.0)
		# Only the playable stretch is dressed, so the density is where the game is.
		var at: float = -70.0
		while at < 70.0:
			at += rng.randf_range(7.0, 15.0)
			var along := mid + route * at
			for side in [-1.0, 1.0]:
				if rng.randf() < 0.42:
					continue
				var offset: float = (width * 0.5 + 0.3 + PAVEMENT_W * 0.52) * float(side)
				var spot: Vector2 = along + lateral * offset
				_place_prop(rng, Vector3(spot.x, 0.0, spot.y), route, lateral, mats)
			if rng.randf() < 0.25:
				var sign_at: Vector2 = along + lateral * (width * 0.5 + 1.2)
				if _prop("sign", Vector3(sign_at.x, 0.0, sign_at.y),
						atan2(lateral.x, lateral.y) + PI) == null:
					_box("SignPost", Vector3(0.08, 2.6, 0.08), Vector3(sign_at.x, 1.3, sign_at.y), mats["metal"])
					_box("SignPlate", Vector3(0.55, 0.55, 0.05), Vector3(sign_at.x, 2.5, sign_at.y), mats["steel"])

	# Overhead cables between block faces: the vertical clutter that reads as a city
	# street from below and as nothing at all from above.
	for i in 9:
		var cable_x: float = -60.0 + float(i) * 15.0 + rng.randf_range(-3.0, 3.0)
		var cable_z: float = -150.0 + rng.randf_range(-6.0, 6.0)
		var span: float = rng.randf_range(12.0, 18.0)
		# One swept tube per span. Five 2 m cubes in a row is a dashed line, not a cable,
		# and the steps are visible against the sky from the street.
		var cable_pts: Array = []
		for j in 7:
			var t: float = float(j) / 6.0
			var sag: float = sin(t * PI) * 0.55
			cable_pts.append(Vector3(cable_x, 8.4 - sag, cable_z - span * 0.5 + span * t))
		_tube("Cable", cable_pts, 0.016, mats["dark"])


## One piece of pavement furniture, chosen by weight so the common things are common.
func _place_prop(rng, base: Vector3, route: Vector2, lateral: Vector2, mats: Dictionary) -> void:
	var metal: Material = mats["metal"]
	var dark: Material = mats["dark"]
	var paper: Material = mats["paper"]
	var hydrant: Material = mats["hydrant"]
	var steel: Material = mats["steel"]
	var roll: float = rng.randf()
	# Every piece here is a modelled prop, not a box. At the distance a player passes these
	# - a metre, at walking height - a 0.16 m cube is not a bollard, it is a cube.
	var yaw: float = atan2(route.x, route.y) + PI * 0.5
	if roll < 0.20:
		if _prop("bollard", base, yaw) == null:
			_box("Bollard", Vector3(0.16, 0.95, 0.16), base + Vector3(0, 0.47, 0), metal)
	elif roll < 0.40:
		if _prop("bin", base, yaw) == null:
			_box("Bin", Vector3(0.52, 0.92, 0.52), base + Vector3(0, 0.46, 0), dark)
			_box("BinLip", Vector3(0.6, 0.07, 0.6), base + Vector3(0, 0.95, 0), metal)
	elif roll < 0.55:
		var seat: Vector3 = base + Vector3(lateral.x, 0.0, lateral.y) * 0.2
		if _prop("bench", seat, atan2(lateral.x, lateral.y)) == null:
			_box("BenchSeat", Vector3(1.7, 0.09, 0.5), seat + Vector3(0, 0.46, 0), steel)
			_box("BenchBack", Vector3(1.7, 0.42, 0.07), seat + Vector3(0, 0.68, 0) + Vector3(lateral.x, 0.0, lateral.y) * 0.22, steel)
			_box("BenchLeg", Vector3(0.08, 0.46, 0.4), seat + Vector3(-0.7, 0.23, 0), metal)
			_box("BenchLeg", Vector3(0.08, 0.46, 0.4), seat + Vector3(0.7, 0.23, 0), metal)
	elif roll < 0.68:
		if _prop("hydrant", base, yaw) == null:
			_box("Hydrant", Vector3(0.24, 0.68, 0.24), base + Vector3(0, 0.34, 0), hydrant)
			_box("HydrantCap", Vector3(0.32, 0.1, 0.32), base + Vector3(0, 0.72, 0), hydrant)
	elif roll < 0.82:
		if _prop("planter", base, yaw) == null:
			var leaf := StandardMaterial3D.new()
			leaf.albedo_color = Color("2e4230")
			leaf.roughness = 0.95
			_box("Planter", Vector3(0.9, 0.55, 0.9), base + Vector3(0, 0.27, 0), steel)
			_box("Shrub", Vector3(0.75, 0.6, 0.75), base + Vector3(0, 0.82, 0), leaf)
	else:
		# A-frame board: the thing outside every shopfront.
		var board := Node3D.new()
		board.name = "Board"
		board.position = base
		board.rotation.y = atan2(route.x, route.y)
		host.add_child(board)
		_box_in(board, "BoardFace", Vector3(0.7, 1.0, 0.05), Vector3(0, 0.55, 0), paper)
		_box_in(board, "BoardLeg", Vector3(0.06, 0.55, 0.4), Vector3(-0.3, 0.27, 0), metal)
		_box_in(board, "BoardLeg", Vector3(0.06, 0.55, 0.4), Vector3(0.3, 0.27, 0), metal)


func _box(node_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	return _box_in(host, node_name, size, at, material)


func _box_in(parent: Node3D, node_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)
	return node


## Places a cooked prop, or returns null when its record was not cooked.
func _prop(prop: String, at: Vector3, yaw: float) -> MeshInstance3D:
	if not ModelLibrary.exists(prop):
		return null
	var mesh := ModelLibrary.build_mesh(prop)
	if mesh == null:
		return null
	var node := MeshInstance3D.new()
	node.name = prop.capitalize()
	node.mesh = mesh
	node.position = at
	node.rotation.y = yaw
	host.add_child(node)
	return node


## A swept cable between two points, as a real tube.
func _tube(node_name: String, points: Array, radius: float, material: Material) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var rings: Array = []
	for i in points.size():
		var p: Vector3 = points[i]
		var tangent: Vector3
		if i == 0:
			tangent = (points[1] as Vector3) - p
		elif i == points.size() - 1:
			tangent = p - (points[i - 1] as Vector3)
		else:
			tangent = (points[i + 1] as Vector3) - (points[i - 1] as Vector3)
		tangent = tangent.normalized()
		var up := Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var side := tangent.cross(up).normalized()
		var up2 := side.cross(tangent).normalized()
		var ring := []
		for s in sides:
			var a := TAU * float(s) / float(sides)
			ring.append(p + side * (cos(a) * radius) + up2 * (sin(a) * radius))
		rings.append(ring)
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var b: Array = rings[i + 1]
		for s in sides:
			var k := (s + 1) % sides
			surface.add_vertex(a[s]); surface.add_vertex(b[s]); surface.add_vertex(b[k])
			surface.add_vertex(a[s]); surface.add_vertex(b[k]); surface.add_vertex(a[k])
	surface.generate_normals()
	var mesh := surface.commit()
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(node)
	return node


func _emissive(colour: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	return m
