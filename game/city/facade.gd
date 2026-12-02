extends RefCounted

## One building, authored as real architecture.
##
## `docs/THE_STREET_AND_THE_FIFTEEN_CATEGORIES.md` measured the alternatives and found
## none of them: reachable CC0 kits are 1,252 triangles and read as a test, and no scanned
## architecture exists on GitHub. Its verdict on why boxes failed is the brief for this
## file:
##
##   "Windows are the whole problem. A real facade is mostly glass, and glass needs
##    geometry, reveals and depth. Boxes have none, so every facade is a blank wall."
##
## So a building here is built the way a building is: a structural core, a facade plane
## with **recessed glazing bays** between **mullions**, a **plinth** at street level, a
## **cornice** and **parapet** at the top, a **canopy** over the entrance, and sign banding.
## The reveals are what catch light and throw shadow, which is the whole difference between
## a wall and a building at night.
##
## Everything is generated at runtime from a seed, so a district of forty buildings costs
## no disk. Dimensions are design targets: plausible, consistent, not surveyed.

const BAY_W := 3.0          # structural bay width
const PLINTH_H := 0.9       # kerb to first window
const STOREY_H := 3.2
## Collision layer for built geometry. The player's mask is 1, so buildings share the
## ground's layer and nothing in the street can be walked through.
const BLOCK_LAYER := 1

var rng: RandomNumberGenerator


func _init(seed_value: int) -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value


## Builds one building into `parent` with its frontage on `frontage` (a world point) and
## its depth running away along `outward`. Returns the root node.
##
## `filter` is the district's wall material and palette; `height` and `storeys` come from
## the district table so a district reads as itself.
## `variant` picks an architectural type: 0 is the brick walk-up this file started as,
## 1 is a concrete mid-rise, 2 is a glass tower. Before this every block on every street
## was the same building at a different width, which reads as a blockout no matter how
## good the windows are.
func build(parent: Node3D, frontage: Vector3, facing: float, width: float,
		depth: float, storeys: int, materials: Dictionary, variant: int = 0, collide: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "Building"
	parent.add_child(root)
	root.position = frontage
	root.rotation.y = facing

	var height := PLINTH_H + float(storeys) * STOREY_H + 1.4
	var wall: Material = materials["wall"]
	var accent: Material = materials["accent"]
	var glass: Material = materials["glass"]
	var dark: Material = materials["reveal"]
	var stone: Material = materials["plinth"]

	# Three architectural types, chosen by the district's own weighting. Before this every
	# building on every street was the same walk-up at a different width, which is exactly
	# the "they all look identical" complaint, and no amount of window detail fixes it.
	var storey_h := STOREY_H
	var bay_w_target := BAY_W
	var band_material: Material = accent
	match variant:
		1:
			# Concrete mid-rise: taller storeys, wider bays, horizontal banding. Reads as
			# the social housing that makes up most of a district like this.
			storey_h = STOREY_H * 1.12
			bay_w_target = BAY_W * 1.45
			wall = materials.get("accent", wall)
			band_material = materials.get("plinth", accent)
		2:
			# Glass tower: full-height glazing in narrow bays, a set-back crown and no
			# sign band. The night-time silhouette is the point of it.
			storey_h = STOREY_H * 1.3
			bay_w_target = BAY_W * 0.8
			wall = materials.get("glass", wall)
			band_material = materials.get("accent", accent)
	# The structural mass, set back by the bay depth so the facade plane sits in front of
	# it and the windows are actual holes with a wall behind.
	_box(root, "Core", Vector3(width - 0.4, height, depth - 0.6),
		Vector3(0, height * 0.5, -depth * 0.5), wall)

	# Street-level plinth: heavier material, no glazing, a step out of the line.
	_box(root, "Plinth", Vector3(width + 0.3, PLINTH_H, 0.7), Vector3(0, PLINTH_H * 0.5, 0.34), stone)

	# Plaza and corner returns: the facade wraps, so a building seen at an angle is not a
	# cardboard cut-out.
	var bays := maxi(1, int(round(width / bay_w_target)))
	var bay_w := width / float(bays)

	for storey in storeys:
		var y0 := PLINTH_H + float(storey) * storey_h
		for bay in bays:
			var x := -width * 0.5 + (float(bay) + 0.5) * bay_w
			# The reveal: a recessed frame, darker than the wall, so the window sits in a
			# hole. Three thin boxes — two jambs and a head — plus a sill.
			var reveal_d := 0.34
			var glass_w := bay_w * 0.62
			var glass_h := storey_h * 0.62
			if variant == 2:
				# Floor-to-ceiling glazing: the tower's whole identity at night.
				glass_h = storey_h * 0.86
			var gy := y0 + storey_h * 0.52
			_box(root, "Reveal", Vector3(glass_w, glass_h, 0.02),
				Vector3(x, gy, -reveal_d + 0.02), glass)
			# jambs
			_box(root, "RevealJamb", Vector3(0.08, glass_h, reveal_d * 0.9),
				Vector3(x - glass_w * 0.5, gy, -reveal_d * 0.55), dark)
			_box(root, "RevealJamb", Vector3(0.08, glass_h, reveal_d * 0.9),
				Vector3(x + glass_w * 0.5, gy, -reveal_d * 0.55), dark)
			# head and sill
			_box(root, "RevealHead", Vector3(glass_w + 0.16, 0.08, reveal_d * 0.9),
				Vector3(x, gy + glass_h * 0.5, -reveal_d * 0.55), dark)
			_box(root, "RevealSill", Vector3(glass_w + 0.24, 0.10, reveal_d),
				Vector3(x, gy - glass_h * 0.5, -reveal_d * 0.45), stone)
			# A glazing bar, so the window is a window and not a coloured panel.
			_box(root, "MullionBar", Vector3(0.05, glass_h, 0.05), Vector3(x, gy, -reveal_d + 0.05), dark)
			# Occupancy. A block where every window is the same reads as a wall texture;
			# a block where some are dark, most are warm and a few are cool reads as
			# people. This is the single biggest difference between a model of a city
			# and a city at night, and it costs one box per window either way.
			var roll := rng.randf()
			if roll < 0.34:
				pass
			elif roll < 0.86:
				var lit: Material = materials.get("glass_lit", glass)
				_box(root, "LitBay", Vector3(glass_w, glass_h, 0.012),
					Vector3(x, gy, -reveal_d + 0.045), lit)
				# A curtain or blind half-drawn: a second, darker panel over the lower
				# part of the lit window.
				if rng.randf() < 0.35:
					_box(root, "Blind", Vector3(glass_w, glass_h * 0.42, 0.006),
						Vector3(x, gy + glass_h * 0.29, -reveal_d + 0.05), dark)
			else:
				_box(root, "CoolBay", Vector3(glass_w, glass_h, 0.012),
					Vector3(x, gy, -reveal_d + 0.045), materials.get("glass_cool", glass))
			# Some windows are dark — the building is not fully let at night.
			if roll < 0.34 and rng.randf() < 0.7:
				_box(root, "DarkBay", Vector3(glass_w, glass_h, 0.01),
					Vector3(x, gy, -reveal_d + 0.04), materials["black"])
		# Structural band between storeys, proud of the glass line.
		_box(root, "Spandrel", Vector3(width + 0.1, 0.34, 0.24),
			Vector3(0, y0 + storey_h - 0.17, 0.06), band_material)

	# Entrance: a wider, taller opening at the middle bay of the plinth, with a canopy.
	# The doorway is a hole, not a painted panel: the collider below is split around it,
	# so the only way in is through the door.
	var entrance_x := 0.0
	var door_material: Material = materials.get("door", dark)
	var door_w := 2.4
	var door_h := 2.6
	_box(root, "DoorHead", Vector3(door_w, 0.12, 0.04), Vector3(entrance_x, door_h + 0.06, 0.02), dark)
	# Two leaves, hinged at the jambs. They sit open at an angle, so the hole in the
	# facade reads as a doorway with a door in it rather than as a missing panel, and
	# the street gets to see a lit lobby through the gap.
	var leaf_w := door_w * 0.5
	for side in [-1.0, 1.0]:
		var leaf := _box(root, "DoorLeaf", Vector3(leaf_w, door_h - 0.06, 0.07),
			Vector3(0, door_h * 0.5, 0), door_material)
		leaf.position = Vector3(entrance_x + float(side) * (door_w * 0.5 - leaf_w * 0.5), door_h * 0.5, 0.14)
		# Hinged: push the free edge inwards by rotating about the jamb.
		leaf.transform.basis = Basis(Vector3.UP, float(side) * -0.95)
		# Which way this leaf swings when it opens: it must move into the building, so the
		# sign is the opposite of the jamb it hangs from.
		leaf.set_meta("hinge", -float(side))
		leaf.position = Vector3(entrance_x + float(side) * door_w * 0.5, door_h * 0.5, 0.14)
		leaf.translate_object_local(Vector3(float(side) * -leaf_w * 0.5, 0, 0))
	# Lobby behind the door: a warm slab of light so an open doorway is not a black hole.
	_box(root, "Lobby", Vector3(door_w - 0.3, door_h - 0.2, 0.06),
		Vector3(entrance_x, door_h * 0.5, -0.45), materials.get("lobby", accent))
	_box(root, "DoorFrame", Vector3(2.7, 0.12, 0.3), Vector3(entrance_x, 2.66, 0.1), dark)
	_box(root, "DoorFrame", Vector3(0.12, 2.6, 0.3), Vector3(entrance_x - 1.32, 1.3, 0.1), dark)
	_box(root, "DoorFrame", Vector3(0.12, 2.6, 0.3), Vector3(entrance_x + 1.32, 1.3, 0.1), dark)
	_box(root, "Canopy", Vector3(3.6, 0.16, 1.3), Vector3(entrance_x, 3.1, 0.5), accent)
	# Sign band above the canopy — a lit strip, which is what gives a street its verticals.
	var band := _box(root, "SignBand", Vector3(minf(width - 1.0, 9.0), 0.5, 0.12),
		Vector3(0, 3.7, 0.16), materials["sign"])
	band.set_meta("emissive", true)

	# Cornice and parapet: the silhouette. Without these the skyline is a row of cut ends.
	_box(root, "Cornice", Vector3(width + 0.7, 0.3, 0.9), Vector3(0, height - 0.9, 0.2), stone)
	_box(root, "Parapet", Vector3(width + 0.4, 0.7, 0.5), Vector3(0, height - 0.4, 0.1), wall)
	# Roof plant: a box on the roof so the skyline is not a flat run of parapets.
	if rng.randf() < 0.6:
		var plant_w := width * rng.randf_range(0.2, 0.4)
		var plant_h := rng.randf_range(0.8, 2.2)
		_box(root, "RoofPlant", Vector3(plant_w, plant_h, plant_w * 0.8),
			Vector3(rng.randf_range(-width * 0.25, width * 0.25), height + plant_h * 0.5, -depth * 0.4), accent)
	# A stair core that reads at the sides, so depth is not just one flat face.
	_box(root, "SideReturn", Vector3(0.3, height * 0.9, depth * 0.7),
		Vector3(width * 0.5, height * 0.45, -depth * 0.5), accent)

	# Collision. Without this the city had a floor and nothing else, so Marcus walked
	# through every wall in it - the single worst fault in the playtest, and the reason
	# the doorway had to become a real hole rather than a painted panel.
	if collide:
		var body := StaticBody3D.new()
		body.name = "Body"
		body.collision_layer = BLOCK_LAYER
		body.collision_mask = 0
		root.add_child(body)
		var half_w := width * 0.5
		var side_w := half_w - door_w * 0.5
		if side_w > 0.05:
			_slab(body, "WallL", Vector3(side_w, height, 0.5),
				Vector3(-(door_w * 0.5 + side_w * 0.5), height * 0.5, 0.25))
			_slab(body, "WallR", Vector3(side_w, height, 0.5),
				Vector3(door_w * 0.5 + side_w * 0.5, height * 0.5, 0.25))
		# Lintel over the doorway: the door is walkable, the wall above it is not.
		_slab(body, "Lintel", Vector3(door_w, height - door_h, 0.5),
			Vector3(0, door_h + (height - door_h) * 0.5, 0.25))
		_slab(body, "Core", Vector3(width, height, maxf(1.0, depth - 0.6)),
			Vector3(0, height * 0.5, -depth * 0.5 - 0.3))
		_slab(body, "SideL", Vector3(0.4, height, depth), Vector3(-half_w, height * 0.5, -depth * 0.5))
		_slab(body, "SideR", Vector3(0.4, height, depth), Vector3(half_w, height * 0.5, -depth * 0.5))

	return root


## A low-rise house, as opposed to a block of flats.
##
## `house_kind`: 0 bungalow, 1 two-storey house, 2 duplex (two front doors, two households).
## The difference between a street of blocks and a street people live on is not the height,
## it is that a house has a pitched roof, a front garden, a chimney, windows of domestic size
## rather than a curtain wall, and a front door at human scale. This builds that, in the same
## wall materials as the district, so it still belongs where it is.
func build_house(parent_root: Node3D, frontage: Vector3, facing: float, width: float,
		depth: float, materials: Dictionary, house_kind: int = 1, collide: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "House"
	parent_root.add_child(root)
	root.position = frontage
	root.rotation.y = facing

	var wall: Material = materials["wall"]
	var stone: Material = materials["plinth"]
	var dark: Material = materials["reveal"]
	var glass: Material = materials.get("glass_lit", materials["glass"])
	var roof_mat: Material = materials.get("roof", materials.get("accent", wall))

	var storeys := 1 if house_kind == 0 else 2
	var storey_h := 2.9
	var plinth_h := 0.35
	var wall_h := plinth_h + float(storeys) * storey_h
	# Roof pitch in metres of rise per metre of half-span. Steep enough to read as a roof
	# from the street, shallow enough not to look like a chapel.
	var rise := width * 0.24

	_box(root, "Walls", Vector3(width, wall_h, depth), Vector3(0, wall_h * 0.5, -depth * 0.5), wall)
	_box(root, "Footing", Vector3(width + 0.24, plinth_h, depth + 0.1),
		Vector3(0, plinth_h * 0.5, -depth * 0.5), stone)

	# --- pitched roof: two slabs meeting at a ridge, with a gable end at each side.
	var slope_len := sqrt(pow(width * 0.5 + 0.35, 2.0) + rise * rise)
	var pitch := atan2(rise, width * 0.5 + 0.35)
	for side in [-1.0, 1.0]:
		var slab := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(slope_len, 0.18, depth + 0.7)
		slab.mesh = mesh
		slab.position = Vector3(float(side) * (width * 0.25 + 0.17), wall_h + rise * 0.5,
			-depth * 0.5)
		slab.rotation.z = float(side) * -pitch
		slab.material_override = roof_mat
		root.add_child(slab)
	# Gable ends: a real triangular prism each side, not a stack of boxes. The stack showed
	# as a staircase of shoulders poking above the roof line, which is the single most
	# "blockout" silhouette a house can have.
	_gable_prism(root, "Gable", width * 0.5, rise, 0.16,
		Vector3(0.0, wall_h, -0.06), wall)
	_gable_prism(root, "GableBack", width * 0.5, rise, 0.16,
		Vector3(0.0, wall_h, -depth + 0.06), wall)
	# Ridge cap and a chimney.
	_box(root, "Ridge", Vector3(0.22, 0.14, depth + 0.72), Vector3(0, wall_h + rise, -depth * 0.5), dark)
	# The chimney stands on the roof, so its base has to start below the ridge line and it
	# has to clear it: a stack that floats at ridge height is a chimney with nothing under it.
	var chim_x := width * 0.28
	var chim_z := -depth * 0.62
	var roof_at_chim := wall_h + rise * (1.0 - absf(chim_x) / (width * 0.5 + 0.35))
	var chim_h := 2.05
	_box(root, "Chimney", Vector3(0.62, chim_h, 0.62),
		Vector3(chim_x, roof_at_chim + chim_h * 0.5 - 0.30, chim_z), wall)
	# A stone course at the top, then two pots, then the black flue mouths.
	_box(root, "ChimneyBand", Vector3(0.72, 0.10, 0.72),
		Vector3(chim_x, roof_at_chim + chim_h - 0.28, chim_z), stone)
	for p in 2:
		var pot_x := chim_x + (float(p) - 0.5) * 0.26
		_box(root, "ChimneyPot", Vector3(0.17, 0.36, 0.17),
			Vector3(pot_x, roof_at_chim + chim_h - 0.05, chim_z), stone)
		var flue := MeshInstance3D.new()
		var flue_mesh := CylinderMesh.new()
		flue_mesh.top_radius = 0.055
		flue_mesh.bottom_radius = 0.065
		flue_mesh.height = 0.05
		flue_mesh.radial_segments = 10
		flue.mesh = flue_mesh
		flue.position = Vector3(pot_x, roof_at_chim + chim_h + 0.13, chim_z)
		flue.material_override = dark
		root.add_child(flue)

	# --- windows: domestic proportions, one per bay per storey, with a sill.
	var bays := maxi(2, int(round(width / 3.2)))
	var bay_w := width / float(bays)
	# A window is a hole with glass set back in it: jambs, a head, a sill that projects and
	# throws a shadow, and a glazing bar. Drawn as flat panels on the wall face, which is
	# what these were, every window reads as a sticker and the whole house as a painted box.
	var reveal_d := 0.20
	var win_w := bay_w * 0.46
	var win_h := storey_h * 0.46
	for st in storeys:
		for b in bays:
			var x := -width * 0.5 + (float(b) + 0.5) * bay_w
			var gy := plinth_h + float(st) * storey_h + storey_h * 0.52
			# The wall is a solid box whose front face is z = 0, so an opening cannot be
			# *cut* into it here (no CSG in this build). The opening is therefore layered
			# in front of the wall face, each layer a step further out: dark reveal, then
			# glass set back inside it, then jambs/head projecting, then a projecting sill
			# whose shadow does the work of a hole. Recessing these behind z = 0 - the first
			# attempt - buried every window inside the wall.
			_box(root, "WindowOpening", Vector3(win_w, win_h, 0.035),
				Vector3(x, gy, 0.018), dark)
			var lit: bool = rng.randf() < 0.55
			_box(root, "Pane", Vector3(win_w * 0.90, win_h * 0.90, 0.03),
				Vector3(x, gy, 0.030), (materials.get("glass_lit", glass) if lit else materials["black"]))
			_box(root, "JambL", Vector3(0.075, win_h + 0.16, 0.075),
				Vector3(x - win_w * 0.5 - 0.038, gy, 0.038), stone)
			_box(root, "JambR", Vector3(0.075, win_h + 0.16, 0.075),
				Vector3(x + win_w * 0.5 + 0.038, gy, 0.038), stone)
			_box(root, "Lintel", Vector3(win_w + 0.24, 0.10, 0.075),
				Vector3(x, gy + win_h * 0.5 + 0.05, 0.038), stone)
			# A projecting sill, which is what puts a shadow line under every window.
			_box(root, "Sill", Vector3(win_w + 0.26, 0.075, 0.19),
				Vector3(x, gy - win_h * 0.5 - 0.04, 0.085), stone)
			# Glazing bars, just proud of the glass.
			_box(root, "Bar", Vector3(0.032, win_h * 0.90, 0.02),
				Vector3(x, gy, 0.047), stone)
			_box(root, "Bar", Vector3(win_w * 0.90, 0.032, 0.02),
				Vector3(x, gy, 0.047), stone)

	# --- doors. A house has one; a duplex has two, which is the whole point of a duplex.
	var doors := 2 if house_kind == 2 else 1
	for d in doors:
		var dx := 0.0 if doors == 1 else (float(d) - 0.5) * width * 0.5
		var door_w := 0.95
		_box(root, "DoorSurround", Vector3(door_w + 0.24, 2.2, 0.1),
			Vector3(dx, 1.1, 0.03), stone)
		_box(root, "Door", Vector3(door_w, 2.05, 0.08),
			Vector3(dx, 1.02, 0.07), materials.get("door", dark))
		_box(root, "DoorGlass", Vector3(door_w * 0.6, 0.6, 0.02),
			Vector3(dx, 1.55, 0.1), glass)
		# A little canopy over each door.
		_box(root, "Porch", Vector3(door_w + 0.5, 0.1, 0.7), Vector3(dx, 2.35, 0.36), roof_mat)
		# Step.
		_box(root, "Step", Vector3(door_w + 0.5, 0.14, 0.5), Vector3(dx, 0.07, 0.42), stone)

	# --- front garden: a low wall at the boundary and a path to the door.
	_box(root, "GardenWall", Vector3(width, 0.55, 0.18), Vector3(0, 0.28, 2.9), stone)
	_box(root, "GardenPath", Vector3(1.0, 0.06, 2.6), Vector3(0, 0.03, 1.6), stone)

	if collide:
		var body := StaticBody3D.new()
		body.name = "Body"
		body.collision_layer = BLOCK_LAYER
		body.collision_mask = 0
		root.add_child(body)
		_slab(body, "Walls", Vector3(width, wall_h, depth), Vector3(0, wall_h * 0.5, -depth * 0.5))
		_slab(body, "GardenWall", Vector3(width, 0.55, 0.18), Vector3(0, 0.28, 2.9))

	return root


## A triangular prism: the gable end of a pitched roof, as one solid piece.
##
## `half_w` is half the span at the base, `rise` the height of the ridge above it, `thick`
## the wall thickness. Built as a six-vertex prism so the slopes are flat planes and the
## silhouette is a triangle, which is what a gable actually is.
func _gable_prism(parent: Node3D, node_name: String, half_w: float, rise: float, thick: float,
		at: Vector3, material: Material) -> void:
	var hz := thick * 0.5
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Front and back triangular faces.
	for face in [-1.0, 1.0]:
		var z := float(face) * hz
		var a := Vector3(-half_w, 0.0, z)
		var b := Vector3(half_w, 0.0, z)
		var c := Vector3(0.0, rise, z)
		if face < 0.0:
			surface.add_vertex(a); surface.add_vertex(c); surface.add_vertex(b)
		else:
			surface.add_vertex(a); surface.add_vertex(b); surface.add_vertex(c)
	# The two slopes and the base, as quads.
	var corners := [
		[Vector3(-half_w, 0.0, -hz), Vector3(0.0, rise, -hz), Vector3(0.0, rise, hz), Vector3(-half_w, 0.0, hz)],
		[Vector3(0.0, rise, -hz), Vector3(half_w, 0.0, -hz), Vector3(half_w, 0.0, hz), Vector3(0.0, rise, hz)],
		[Vector3(-half_w, 0.0, -hz), Vector3(-half_w, 0.0, hz), Vector3(half_w, 0.0, hz), Vector3(half_w, 0.0, -hz)],
	]
	for quad in corners:
		surface.add_vertex(quad[0]); surface.add_vertex(quad[1]); surface.add_vertex(quad[2])
		surface.add_vertex(quad[0]); surface.add_vertex(quad[2]); surface.add_vertex(quad[3])
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = surface.commit()
	node.position = at
	node.material_override = material
	parent.add_child(node)


## A collision box in the building's own space.
func _slab(body: StaticBody3D, node_name: String, box: Vector3, at: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.name = node_name
	var mesh := BoxShape3D.new()
	mesh.size = box
	shape.shape = mesh
	shape.position = at
	body.add_child(shape)


func _box(parent: Node3D, node_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = at
	# `material_override` on the instance is the path that renders on every surface here;
	# surface materials have been silently ignored in this build before (see
	# `docs/` notes on the title card). Using the reliable one from the start.
	node.material_override = material
	parent.add_child(node)
	return node
