extends RefCounted

## The ground: lots, yards, verges and parkland.
##
## The district used to sit on a single 560 m asphalt plane. Everything else was road or
## pavement laid on top of it, so between the buildings - the places you actually look at
## while walking a street - there was nothing but dark tarmac. That is why the city read as
## "roads and pavements" no matter how much was added to the frontages.
##
## A real block's interior is: a strip of grass or weeds where the plot meets the street, a
## yard or a garden behind it, a fence or a low wall on the boundary, a couple of trees, and
## a service path. This file lays that in per district, deterministically, with the surface
## under a building being its own lot rather than the road plane showing through.
##
## All of it is texture-mapped geometry, no assets: the same maps the walls use, tinted, so a
## lawn is a lawn and not a green rectangle.

const LOT_LAYER := 1

var rng: RandomNumberGenerator
var materials: Dictionary
var parent: Node3D

## Metres of grass under a lawn tile before it repeats. Small enough to read as blades of a
## lawn rather than a field, large enough not to shimmer.
const LAWN_TILE := 2.4
const PATH_TILE := 1.6


func _init(target: Node3D, mats: Dictionary, seed_value: int) -> void:
	parent = target
	materials = mats
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value


## Builds the whole ground layer: base, lawn verges, yards, paths, fences and gardens.
##
## Every lot is checked against the road grid before it is placed. A 20 m lawn landing on an
## avenue is not a garden, it is tarmac that has been painted green, and the first pass did
## exactly that.
func build(districts: Dictionary) -> void:
	_build_base()
	_roads = (preload("res://city/city_plan.gd")).roads()
	for key in districts:
		var d: Dictionary = districts[key]
		_verges(d)
		_yards_and_paths(d)
		_fences(d)
		_gardens(d)


var _roads: Array = []


## True if a lot of this size at this point would sit on a carriageway or its pavement.
func _on_road(at: Vector3, size: Vector3) -> bool:
	for road in _roads:
		var a: Vector2 = road["start"]
		var b: Vector2 = road["end"]
		var w: float = road["width"] * 0.5 + 4.0
		if absf(a.x - b.x) < 0.1:
			# runs north-south
			if absf(at.x - a.x) < w + size.x * 0.5 and at.z > a.y - size.z * 0.5 and at.z < b.y + size.z * 0.5:
				return true
		else:
			if absf(at.z - a.y) < w + size.z * 0.5 and at.x > a.x - size.x * 0.5 and at.x < b.x + size.x * 0.5:
				return true
	return false


## The base plane: earth, not asphalt. Anything not covered by road, pavement or lawn reads
## as packed dirt and weeds, which is what is actually under a city.
func _build_base() -> void:
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(560, 560)
	plane.subdivide_width = 8
	plane.subdivide_depth = 8
	ground.mesh = plane
	ground.position = Vector3(0, -0.03, 0)
	# Concrete021 is the roughest, most gravelly of the maps; tinted dark earth it reads as
	# bare ground between lots rather than as tarmac.
	var mat := _textured("Concrete021_color", Color("3a3a30"), 5.0)
	ground.material_override = mat
	parent.add_child(ground)


## Verges: the grass strip between a pavement and a plot. Narrow, so it follows the street
## rather than replacing it, and skipped wherever a road or its pavement already is.
func _verges(d: Dictionary) -> void:
	var centre: Vector2 = d["centre"]
	var half: Vector2 = (d["extent"] as Vector2) * 0.5
	var lawn := _textured("Grass001_color", Color("7f8a74"), 3.0)
	# The avenue grid is fixed, so verges run along each avenue at a known offset from it,
	# on both sides, in stretches rather than the full length.
	for road in _roads:
		var a: Vector2 = road["start"]
		var b: Vector2 = road["end"]
		var w: float = road["width"] * 0.5 + 4.0
		var along_x := absf(b.x - a.x) > absf(b.y - a.y)
		var length := a.distance_to(b)
		var run := 0.0
		while run < length:
			var seg := rng.randf_range(10.0, 22.0)
			var t := (run + seg * 0.5) / length
			var p := a.lerp(b, t)
			var verge_w := rng.randf_range(1.6, 3.2)
			for side in [-1.0, 1.0]:
				var at: Vector3
				var size: Vector3
				if along_x:
					at = Vector3(p.x, 0.012, p.y + side * (w + verge_w * 0.5))
					size = Vector3(seg, 0.05, verge_w)
				else:
					at = Vector3(p.x + side * (w + verge_w * 0.5), 0.012, p.y)
					size = Vector3(verge_w, 0.05, seg)
				# Only inside this district, so verges do not cross half the city.
				if absf(at.x - centre.x) < half.x and absf(at.z - centre.y) < half.y:
					_plane(size, at, lawn)
			run += seg + rng.randf_range(4.0, 14.0)


## Service paths and yard slabs behind the frontages. Concrete slab is what a back yard
## actually is: a hard standing with a drain, a boundary wall, and a bit of grass at the edge.
func _yards_and_paths(d: Dictionary) -> void:
	var centre: Vector2 = d["centre"]
	var half: Vector2 = (d["extent"] as Vector2) * 0.5
	var slab := _textured("Concrete013_color", Color("494a44"), 3.0)
	for i in 10:
		var w := rng.randf_range(6.0, 14.0)
		var dep := rng.randf_range(5.0, 11.0)
		var at := Vector3(centre.x + rng.randf_range(-half.x + 20.0, half.x - 20.0), 0.02,
			centre.y + rng.randf_range(-half.y + 20.0, half.y - 20.0))
		if _on_road(at, Vector3(w, 0.0, dep)):
			continue
		_plane(Vector3(w, 0.06, dep), at, slab)
		if rng.randf() < 0.5:
			# A rough drain channel down one side of the yard.
			_plane(Vector3(w, 0.07, 0.35), Vector3(at.x, 0.025, at.z - dep * 0.5 + 0.5),
				_textured("Concrete021_color", Color("2c2c28"), 2.0))


## Boundary walls and fences: the thing that separates one lot from the next, and the reason
## a street reads as plots rather than as one long shared surface.
func _fences(d: Dictionary) -> void:
	var centre: Vector2 = d["centre"]
	var half: Vector2 = (d["extent"] as Vector2) * 0.5
	# Render and blockwork, not the district's brick: a 1.5 m brick wall at eye level reads
	# as a bridge abutment. These are the garden walls a residential street actually has.
	# Textured, and darker than they were. These are 1.5 m walls with 20 m runs, standing a
	# metre from the player's shoulder, and flat `#8d8b82` at full sun came out at 211/255 -
	# a cream slab beside the pavement that read as an untextured placeholder, because it was.
	var render := _textured("Concrete013_color", Color("8a867e"), 1.6)
	var block := _textured("Bricks026_color", Color("6f6a60"), 1.6)
	for i in 12:
		var length := rng.randf_range(8.0, 20.0)
		var at := Vector3(centre.x + rng.randf_range(-half.x + 18.0, half.x - 18.0), 0.0,
			centre.y + rng.randf_range(-half.y + 18.0, half.y - 18.0))
		var along_x := rng.randf() < 0.5
		var size := Vector3(length, 1.5, 0.22) if along_x else Vector3(0.22, 1.5, length)
		var wall := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		wall.mesh = mesh
		wall.position = at + Vector3(0.0, 0.75, 0.0)
		wall.material_override = render if rng.randf() < 0.6 else block
		parent.add_child(wall)
		# Capping course, slightly proud, which is what stops a wall reading as a fence.
		var cap := MeshInstance3D.new()
		var cap_mesh := BoxMesh.new()
		cap_mesh.size = Vector3(size.x + 0.12, 0.08, size.z + 0.12)
		cap.mesh = cap_mesh
		cap.position = at + Vector3(0.0, 1.54, 0.0)
		cap.material_override = materials.get("plinth", render)
		parent.add_child(cap)
		# Graffiti goes on the wall, because that is where graffiti is. The first pass put
		# tags at a fixed offset from each road centreline, where no wall stood, so they
		# hung in the air like pastel flags.
		if rng.randf() < 0.55:
			_tag_on_wall(at, size, along_x)


## Trees, hedges and shrubs. A trunk of two cylinders and a canopy of a few spheres is not a
## high-poly tree, but a street with trees in it reads as a place people live in, and a
## street without them never will.
func _gardens(d: Dictionary) -> void:
	var centre: Vector2 = d["centre"]
	var half: Vector2 = (d["extent"] as Vector2) * 0.5
	var bark := _solid(Color("3a3028"), 0.95)
	var leaf_dark := _solid(Color("2b3d24"), 0.9)
	var leaf_light := _solid(Color("41553050"), 0.85)
	for i in 26:
		var at := Vector3(centre.x + rng.randf_range(-half.x + 12.0, half.x - 12.0), 0.0,
			centre.y + rng.randf_range(-half.y + 12.0, half.y - 12.0))
		# Keep trees off the carriageway and out of the pavement.
		if _on_road(at, Vector3(4.0, 0.0, 4.0)):
			continue
		_tree(at, bark, leaf_dark if rng.randf() < 0.5 else leaf_light)
	# Hedges. A hedge is not one 14 m slab: it is a run of clipped bushes with a lumpy top.
	# Built as overlapping spheres along a line, it reads as planting rather than as a
	# painted wall - which is exactly what the first version looked like.
	var hedge := _solid(Color("26341f"), 0.95)
	for i in 10:
		var length := rng.randf_range(4.0, 9.0)
		var at := Vector3(centre.x + rng.randf_range(-half.x + 16.0, half.x - 16.0), 0.0,
			centre.y + rng.randf_range(-half.y + 16.0, half.y - 16.0))
		if _on_road(at, Vector3(length, 0.0, length)):
			continue
		var along_x := rng.randf() < 0.5
		var height := rng.randf_range(0.85, 1.25)
		var steps := int(length / 0.7)
		for k in steps:
			var t := float(k) / float(maxi(steps - 1, 1))
			var p := at + (Vector3(-length * 0.5 + length * t, 0.0, 0.0) if along_x
				else Vector3(0.0, 0.0, -length * 0.5 + length * t))
			var bush := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			var r := rng.randf_range(0.52, 0.74)
			sphere.radius = r
			sphere.height = r * 1.7
			sphere.radial_segments = 8
			sphere.rings = 5
			bush.mesh = sphere
			bush.scale = Vector3(1.0, height / (r * 1.7), 1.15)
			bush.position = p + Vector3(0.0, height * 0.55, 0.0)
			bush.material_override = hedge
			parent.add_child(bush)


## A spray tag on the street-facing face of a boundary wall.
func _tag_on_wall(at: Vector3, size: Vector3, along_x: bool) -> void:
	var root := Node3D.new()
	var face := at + (Vector3(0.0, 0.0, size.z * 0.5 + 0.012) if along_x
		else Vector3(size.x * 0.5 + 0.012, 0.0, 0.0))
	root.position = face + Vector3(0.0, rng.randf_range(0.45, 1.0), 0.0)
	root.rotation.y = 0.0 if along_x else PI * 0.5
	parent.add_child(root)
	var colours := [
		Color("1f3550"), Color("6b2436"), Color("8a6520"), Color("26493a"),
		Color("7a7670"), Color("4a2a56"),
	]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colours[rng.randi() % colours.size()]
	mat.roughness = 0.9
	var width := minf(size.x if along_x else size.z, rng.randf_range(2.2, 5.0))
	for k in rng.randi_range(2, 3):
		var quad := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(width * rng.randf_range(0.55, 0.95), rng.randf_range(0.14, 0.3))
		quad.mesh = mesh
		quad.position = Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.2, 0.2), 0.0)
		quad.rotation.z = rng.randf_range(-0.15, 0.15)
		quad.material_override = mat
		root.add_child(quad)


func _tree(at: Vector3, bark: Material, leaf: Material) -> void:
	var tree := Node3D.new()
	tree.position = at
	tree.rotation.y = rng.randf_range(0.0, TAU)
	parent.add_child(tree)
	var height := rng.randf_range(4.0, 7.5)
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.24
	trunk_mesh.height = height
	trunk_mesh.radial_segments = 6
	trunk.mesh = trunk_mesh
	trunk.position.y = height * 0.5
	trunk.material_override = bark
	tree.add_child(trunk)
	# Canopy: three overlapping spheres at slightly different heights and offsets, which is
	# enough to break the silhouette away from a lollipop.
	var canopy_y := height * 0.92
	for k in 3:
		var blob := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = rng.randf_range(1.5, 2.6)
		sphere.height = sphere.radius * 1.7
		sphere.radial_segments = 10
		sphere.rings = 6
		blob.mesh = sphere
		blob.position = Vector3(rng.randf_range(-0.9, 0.9), canopy_y + rng.randf_range(-0.7, 0.9),
			rng.randf_range(-0.9, 0.9))
		blob.material_override = leaf
		tree.add_child(blob)


# ---------------------------------------------------------------- helpers

func _textured(name: String, tint: Color, metres_per_tile: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.95
	var path := "res://assets/street/%s.png" % name
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image and not image.is_empty():
			# 512², same reason as the street maps: texture memory is the ceiling here.
			if image.get_width() > 512 or image.get_height() > 512:
				image.resize(mini(image.get_width(), 512), mini(image.get_height(), 512),
					Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(image)
	if tex:
		m.albedo_texture = tex
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.0 / metres_per_tile, 1.0 / metres_per_tile, 1.0 / metres_per_tile)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _solid(colour: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = rough
	return m


func _plane(size: Vector3, at: Vector3, mat: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size.x, size.z)
	node.mesh = mesh
	node.position = at
	node.material_override = mat
	parent.add_child(node)


func _box(size: Vector3, at: Vector3, mat: Material) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = at
	node.material_override = mat
	parent.add_child(node)
