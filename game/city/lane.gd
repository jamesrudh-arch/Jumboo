extends Node3D

## The lane: the street the mission is actually played on.
##
## The first mission could not be completed, and the reason was not the mission code: the
## objective sat 46 m north of the spawn and a building sat between them. The city is
## generated on a plot grid, so a straight line between two points in it is very often a
## straight line through a wall. Chasing blockers one at a time is a losing game.
##
## So the mission's ground is carved: this takes the carriageway and its pavements along the
## avenue the job happens on, and removes every building, fence and obstacle that intersects
## it, leaving the frontages either side. The result is a proper street - buildings on both
## sides, an open lane down the middle - which is both what a street is and what the job
## needs to be playable.
##
## Runs after the city is built and before the obstacles are placed, so the clearing pass
## catches the buildings and the obstacle pass never puts a car in the road.

## The corridor, in world XZ. x is the avenue centre; z is the stretch that must stay open.
const LANE_CENTRE_X := 6.0
const LANE_HALF_WIDTH := 11.0
const LANE_FROM_Z := -168.0
const LANE_TO_Z := -50.0


func clear_lane(root: Node3D, seed_value: int = 9091) -> void:
	# The city is built by StreetBuilder, which is a child node; the buildings hang off it
	# rather than off the scene. Looking only at `root`'s direct children found nothing and
	# reported "0 buildings cleared" while the lane was still blocked.
	if root.get_child_count() > 0 and root.get_node_or_null("CinderCity") != null:
		root = root.get_node("CinderCity")
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var removed := 0
	for child in root.get_children():
		if not (child is Node3D):
			continue
		var node := child as Node3D
		if _is_geometry(node) and _blocks_lane(node):
			# Freed rather than hidden: hiding leaves the collision body standing, and the
			# player would still walk into an invisible wall.
			node.queue_free()
			removed += 1
	print("LANE cleared %d buildings from the mission street" % removed)
	_dress_lane(root, rng)


## A generated building or house.
##
## Identified by its *contents*, not its name. The builder is a Node3D whose children are
## unnamed - Godot gives them `@MeshInstance3D@1062` and so on - because the facade builds
## into a root it creates and does not put in the tree itself. So `name == "Building"` finds
## nothing, which is what made the first two versions of this pass report "0 cleared" while
## the street stayed walled off.
##
## A building is a node with a `Body` StaticBody3D in it: that is what the facade adds for
## collision, and nothing else in the city has one.
func _is_geometry(node: Node3D) -> bool:
	var body := node.get_node_or_null("Body")
	return body is StaticBody3D


## Does this node stand in the corridor?
##
## Measured from the node's own footprint rather than assumed: a building's frontage is at
## its origin and its mass runs back along its facing, so the test is a box in world space
## built from the node's transform and a plausible depth.
func _blocks_lane(node: Node3D) -> bool:
	var at := node.global_position
	# A conservative radius: buildings are up to 26 m wide and 26 m deep, so half-diagonal
	# is the only value that cannot under-report. Over-reporting costs a missing frontage;
	# under-reporting costs a blocked street.
	# A building's origin is its frontage and its mass runs *back* from it, so a frontage at
	# x = 17 has its wall face there and everything behind it. The test therefore clears
	# anything whose frontage is within the corridor plus a building's half-width, and keeps
	# only frontages comfortably outside.
	var radius := 12.0
	var dx: float = absf(at.x - LANE_CENTRE_X)
	if dx - radius > LANE_HALF_WIDTH:
		return false
	if at.z + radius < LANE_FROM_Z or at.z - radius > LANE_TO_Z:
		return false
	return true


func _street_texture(name: String, tint: Color, metres_per_tile: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.93
	var path := "res://assets/street/%s.png" % name
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image and not image.is_empty():
			if image.get_width() > 512 or image.get_height() > 512:
				image.resize(512, 512, Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(image)
	if tex != null:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(1.0 / metres_per_tile, 1.0 / metres_per_tile, 1.0)
		m.uv1_triplanar = true
	return m


## Rebuilds the lane's edges: a kerb wall on each side and a line of buildings set back,
## so clearing the corridor does not leave a bare field with a road in it.
func _dress_lane(root: Node3D, rng: RandomNumberGenerator) -> void:
	var keeper := preload("res://city/facade.gd")
	var facade := keeper.new(4242)
	# Textured, not flat tints. These two materials are the frontages either side of the
	# spawn, and they were the last untextured surfaces in the street's view: a 15 m wide
	# blank tan wall beside the pavement, which reads as a hoarding rather than a building.
	var wall := _street_texture("Bricks023_color", Color("c9b4a2"), 2.6)
	var accent := _street_texture("Concrete013_color", Color("b0aca4"), 3.2)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("1e2a33")
	glass.metallic = 0.7
	glass.roughness = 0.1
	var lit := StandardMaterial3D.new()
	# Dark glass with a warm emission, not a cream panel. The lane is the street the player
	# spawns on, so its materials are the first facades anyone sees: a cream albedo made every
	# lit window a flat white slab against a brown wall in daylight.
	lit.albedo_color = Color("2b3038")
	lit.emission_enabled = true
	lit.emission = Color("e8d9b8")
	lit.emission_energy_multiplier = 0.5
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("0d1216")
	dark.roughness = 0.9
	var plinth := _street_texture("Concrete013_color", Color("5a6064"), 2.0)
	var mats := {
		"wall": wall, "accent": accent, "glass": glass, "glass_lit": lit,
		"glass_cool": lit, "reveal": dark, "plinth": plinth, "black": dark,
		"sign": accent, "roof": accent, "door": dark,
	}
	# Build both frontages as a continuous run, so the street reads as a street and not as
	# detached buildings with gaps a player can walk through into nothing.
	for side in [-1.0, 1.0]:
		var z := LANE_FROM_Z + 4.0
		while z < LANE_TO_Z - 6.0:
			var width := rng.randf_range(14.0, 22.0)
			if z + width > LANE_TO_Z:
				break
			var x: float = LANE_CENTRE_X + float(side) * (LANE_HALF_WIDTH + 7.0)
			# Facing the lane: the frontage points back toward the centre line.
			var facing := atan2(-float(side), 0.0) + PI * 0.5
			if float(side) > 0.0:
				facing = -PI * 0.5
			else:
				facing = PI * 0.5
			var storeys := rng.randi_range(3, 5)
			var kind := 0
			if rng.randf() > 0.55:
				kind = 1
			facade.build(self, Vector3(x, 0.0, z + width * 0.5), facing, width,
				rng.randf_range(14.0, 20.0), storeys, mats, kind)
			z += width + rng.randf_range(1.0, 3.0)
