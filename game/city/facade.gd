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

var rng: RandomNumberGenerator


func _init(seed_value: int) -> void:
	rng = RandomNumberGenerator.new()
	rng.seed = seed_value


## Builds one building into `parent` with its frontage on `frontage` (a world point) and
## its depth running away along `outward`. Returns the root node.
##
## `filter` is the district's wall material and palette; `height` and `storeys` come from
## the district table so a district reads as itself.
func build(parent: Node3D, frontage: Vector3, facing: float, width: float,
		depth: float, storeys: int, materials: Dictionary) -> Node3D:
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

	# The structural mass, set back by the bay depth so the facade plane sits in front of
	# it and the windows are actual holes with a wall behind.
	_box(root, "Core", Vector3(width - 0.4, height, depth - 0.6),
		Vector3(0, height * 0.5, -depth * 0.5), wall)

	# Street-level plinth: heavier material, no glazing, a step out of the line.
	_box(root, "Plinth", Vector3(width + 0.3, PLINTH_H, 0.7), Vector3(0, PLINTH_H * 0.5, 0.34), stone)

	# Plaza and corner returns: the facade wraps, so a building seen at an angle is not a
	# cardboard cut-out.
	var bays := maxi(1, int(round(width / BAY_W)))
	var bay_w := width / float(bays)

	for storey in storeys:
		var y0 := PLINTH_H + float(storey) * STOREY_H
		for bay in bays:
			var x := -width * 0.5 + (float(bay) + 0.5) * bay_w
			# The reveal: a recessed frame, darker than the wall, so the window sits in a
			# hole. Three thin boxes — two jambs and a head — plus a sill.
			var reveal_d := 0.34
			var glass_w := bay_w * 0.62
			var glass_h := STOREY_H * 0.62
			var gy := y0 + STOREY_H * 0.52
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
			Vector3(0, y0 + STOREY_H - 0.17, 0.06), accent)

	# Entrance: a wider, taller opening at the middle bay of the plinth, with a canopy.
	var entrance_x := 0.0
	_box(root, "Entrance", Vector3(2.4, 2.6, 0.04), Vector3(entrance_x, 1.3, 0.02), glass)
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

	return root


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
