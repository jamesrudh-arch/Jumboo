extends Node3D

## The warehouse, assembled: the interior, the desk alcove the call happens at, and the
## names the rest of the game addresses.
##
## `warehouse_interior.gd` builds the building. This wraps it, places the call's desk in
## it, and exposes `floor` and `desk_legs` so `provisional_call.gd` and the smoke tests
## do not need to know how the set is dressed.
##
## Canon that governs this file:
##   - The opening happens *inside* the warehouse, so the desk is part of the set rather
##     than floating in a void (`docs/THE_PIPELINE.md`).
##   - Breakwater is the docks district: "container lanes, customs offices, ferry
##     infrastructure, warehouses and the final exchange site"
##     (`docs/canon/LEVERAGE_production_bible_draft.md`).
##   - Interiors are explicitly "design targets, not measured assets" — so the facts here
##     are the palette, the district and the weather, and the rest is a stated target.
##
## The desk's own geometry comes from the call model (`table` is reparented into the call
## scene); this file only gives it a place to stand and something to stand on.

const PALETTE_INK := Color("10171D")
const PALETTE_STEEL := Color("8B9B9B")

var interior: Node3D
var floor: MeshInstance3D
var desk_legs: Array[MeshInstance3D] = []
var desk: Node3D


func _ready() -> void:
	interior = preload("res://warehouse_interior.gd").new()
	interior.name = "Interior"
	add_child(interior)
	floor = interior.get_node_or_null("Floor") as MeshInstance3D
	_build_desk_alcove()
	_build_ambience()


## The desk stands on four steel legs in a cleared corner of the rack floor, with a
## work lamp above it. This is the patch of the shed the opening's close shots see, so
## it is the part that has to hold up at portrait-crop distance.
func _build_desk_alcove() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("2a3238")
	steel.metallic = 0.7
	steel.roughness = 0.55

	var zone: Vector3 = interior.desk_zone
	# Four legs *under* the call model's slab. The .glb supplies the 0.905 m top; these
	# stop exactly at its underside. They are inset to ±0.38/±0.34 because a leg at the
	# edge of the top reads as a free-standing post rather than a desk leg.
	for x in [-0.38, 0.38]:
		for z in [-0.34, 0.34]:
			var leg := _box("DeskLeg", Vector3(0.055, 0.905, 0.055), zone + Vector3(x, 0.4525, z), steel)
			desk_legs.append(leg)

	# A cleared patch: pallets pushed back so the camera has a clean foreground.
	var cardboard := StandardMaterial3D.new()
	cardboard.albedo_color = Color("6d5a3f")
	cardboard.roughness = 0.95
	_box("DeskCrate", Vector3(0.7, 0.55, 0.7), zone + Vector3(-1.35, 0.275, 0.35), cardboard)

	# Work lamp over the desk: a warm pool that the phone screen can play against.
	var lamp := OmniLight3D.new()
	lamp.name = "DeskLamp"
	lamp.position = zone + Vector3(0.15, 2.15, 0.2)
	lamp.light_color = Color("ffd9a8")
	lamp.light_energy = 3.2
	lamp.omni_range = 4.6
	lamp.omni_attenuation = 1.6
	lamp.shadow_enabled = true
	add_child(lamp)

	var shade := MeshInstance3D.new()
	shade.name = "DeskLampShade"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.07
	cone.bottom_radius = 0.22
	cone.height = 0.2
	shade.mesh = cone
	shade.position = lamp.position + Vector3(0, 0.16, 0)
	var shade_mat := StandardMaterial3D.new()
	shade_mat.albedo_color = Color("1b1f22")
	shade_mat.metallic = 0.6
	shade_mat.roughness = 0.4
	shade.mesh.surface_set_material(0, shade_mat)
	add_child(shade)


## Weather and air. Canon's sky for this city is overcast and flat; the intro has no
## daylight in it at all, so the ambient is the sodium interior rather than a sky.
func _build_ambience() -> void:
	var world := WorldEnvironment.new()
	world.name = "WarehouseEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = PALETTE_INK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = PALETTE_STEEL
	environment.ambient_light_energy = 0.22
	# Damp air: a shallow depth haze so the far end of the shed falls off. It was 0.022,
	# which is fine across the 26 m shed but at the yard's 40 m it fogged nearly half the
	# frame to a light grey and the night outside read as an overcast plaza.
	environment.fog_enabled = true
	environment.fog_light_color = Color("1a232b")
	environment.fog_light_energy = 0.35
	environment.fog_density = 0.010
	environment.fog_sky_affect = 0.0
	# Tone mapping stays neutral; the game is photographic, not stylised.
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	world.environment = environment
	add_child(world)


func _box(node_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = at
	node.mesh.surface_set_material(0, material)
	add_child(node)
	return node
