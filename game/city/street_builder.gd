extends Node3D

## The street: road surface, kerbs, pavements, block faces, lamps, and the props that make
## a street a street rather than a corridor.
##
## The canon's verdict on the material test (`docs/THE_STREET_AND_THE_FIFTEEN_CATEGORIES.md`)
## was that boxes in a row read as a corridor because nothing was between them: "no street
## furniture, no kerb detail, no doors, no signage". This file builds exactly those.
##
## Scale is a design target: 14 m avenues, 3.4 m pavements, 0.15 m kerbs, 3.2 m storeys.

const PLAN := preload("res://city/city_plan.gd")
const FACADE := preload("res://city/facade.gd")
const FURNITURE := preload("res://city/street_furniture.gd")
const LOTS := preload("res://city/lots.gd")
const ART := preload("res://city/street_art.gd")

const ROAD_Y := 0.0
const KERB_H := 0.15
const PAVEMENT_W := 3.4

var materials: Dictionary = {}
var _textures: Dictionary = {}


func _ready() -> void:
	_load_materials()
	build()


func _load_materials() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("2a3a44")
	glass.metallic = 0.55
	glass.roughness = 0.18
	# Windows read as glass at night mostly by being darker and shinier than the wall, then
	# by what is lit *inside* them.
	glass.emission_enabled = false

	# A city at night is lit from inside its windows. Two variants, because a block where
	# every lit window is the same amber reads as a texture rather than as people.
	var glass_lit := StandardMaterial3D.new()
	# The albedo is the *glass*, not the light behind it. A cream albedo was the window's
	# daytime colour, so at 09:00 every lit window in the city was a flat white panel set in
	# a dark wall, and the facades read as punched cards. Dark glass plus emission gives the
	# same warm window at night and a dark window by day, which is what glass does.
	glass_lit.albedo_color = Color("2b3038")
	glass_lit.emission_enabled = true
	glass_lit.emission = Color("e8d9b8")
	glass_lit.emission_energy_multiplier = 0.85
	glass_lit.roughness = 0.35

	var glass_cool := StandardMaterial3D.new()
	glass_cool.albedo_color = Color("26313a")
	glass_cool.emission_enabled = true
	glass_cool.emission = Color("a8c8e0")
	glass_cool.emission_energy_multiplier = 0.6
	glass_cool.roughness = 0.3

	# Road paint is its own material, not a borrowed glass. It was reusing `glass_lit`, so the
	# markings shared the window's colour and its emission: white lines that glowed at night
	# and went grey by day whenever the glass was toned down.
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("d8d6cd")
	paint.roughness = 0.72
	paint.emission_enabled = true
	paint.emission = Color("4a4a44")
	paint.emission_energy_multiplier = 0.35

	var reveal := StandardMaterial3D.new()
	reveal.albedo_color = Color("0d1216")
	reveal.roughness = 0.9

	var black := StandardMaterial3D.new()
	black.albedo_color = Color("05080a")
	black.roughness = 0.95

	var plinth := StandardMaterial3D.new()
	plinth.albedo_color = Color("4a4f52")
	plinth.roughness = 0.88

	materials = {
		# Per-district walls and accents, keyed by the material names the plan already
		# carries. Before this, every building in the city shared one wall texture, so
		# the districts were indistinguishable and the place read as empty even where it
		# was dense.
		"Bricks023": _textured("Bricks023_color", Color("ffffff"), 2.6),
		"Bricks026": _textured("Bricks026_color", Color("ffffff"), 2.6),
		"Concrete012": _textured("Concrete012_color", Color("ffffff"), 3.2),
		"Concrete013": _textured("Concrete013_color", Color("ffffff"), 3.2),
		"Concrete016": _textured("Concrete016_color", Color("ffffff"), 3.2),
		"Concrete021": _textured("Concrete021_color", Color("ffffff"), 3.2),
		"wall": _textured("Bricks023_color", Color("ffffff"), 2.6),
		"accent": _textured("Concrete013_color", Color("ffffff"), 3.2),
		"glass": glass,
		"paint": paint,
		"glass_lit": glass_lit,
		"glass_cool": glass_cool,
		"reveal": reveal,
		"black": black,
		"plinth": plinth,
		# The asphalt map is rendered at 1 m per tile, with real 8-14 mm aggregate in it;
        # tiling it at 7 m stretched the aggregate into a smear and the tar seams into
        # wandering scribbles. Kerb and pavement maps are the same 1 m tile.
        "road": _textured("AsphaltRoad_color", Color("ffffff"), 1.6),
		# Tinted down from pure white: PavingSlabs averages 151/255 and at full sun that
		# came out at 200, so the pavement and the yard slabs both read as blank paper
		# rather than as stone. A pavement is a mid grey with warm aggregate in it.
		"pavement": _textured("PavingSlabs_color", Color("b9b6ae"), 1.8),
		"sign": _emissive(Color("e0b77e"), 0.9),
		# Roofs are a different material from walls on every real building: slate or tile
		# against brick or render. Without it the pitched roofs read as the same block.
		"roof": _textured("Bricks026_color", Color("3a302c"), 1.4),
		# Painted timber in the district's own dark accent.
		"door": _textured("Concrete013_color", Color("2f3a3f"), 1.2),
	}


## Textures are PNG because the browser engine build has no JPEG decoder; they were
## converted at 1024 px by the street material pass.
var _texture_cache: Dictionary = {}


func _textured(name: String, tint: Color, metres_per_tile: float = 3.0) -> StandardMaterial3D:
	# Cached by everything that affects the result. Forty buildings each building their own
	# copy of the same brick map is forty texture uploads of the same image.
	var key := "%s|%s|%.2f" % [name, tint.to_html(), metres_per_tile]
	if _texture_cache.has(key):
		return _texture_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 0.92
	var path := "res://assets/street/%s.png" % name
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	# A PNG only becomes a Texture2D after an editor import. The browser build this is
	# developed against has no editor, so `load()` returns null and every wall fell back
	# to its flat tint - which is why the whole city rendered grey and colourless while
	# the brick and concrete maps sat unused on disk. Decode the file directly instead.
	if tex == null and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image and not image.is_empty():
			# Ten street maps at 1024² is 40 MB of texture memory before a single object is
			# drawn, and the browser build has a hard ceiling it reaches while the city is
			# still being generated - which shows up as everything after that point failing,
			# not as a texture problem. 512² at the same tiling is indistinguishable at the
			# distance a wall is ever seen on a phone.
			if image.get_width() > 512 or image.get_height() > 512:
				image.resize(mini(image.get_width(), 512), mini(image.get_height(), 512),
					Image.INTERPOLATE_LANCZOS)
			tex = ImageTexture.create_from_image(image)
	if tex:
		m.albedo_texture = tex
		# Triplanar so a box wall tiles at a real size rather than stretching one copy
		# across a 22 m storey block - stretched brick is the loudest tell of a toy city.
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(1.0 / metres_per_tile, 1.0 / metres_per_tile, 1.0 / metres_per_tile)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_texture_cache[key] = m
	return m


## Glass, darkened for daylight. A window that is a mid-blue mirror at 08:00 reads as
## plastic; real glass in daylight is dark and reflects the sky, which is what makes a
## facade look like a facade rather than a wall with panels stuck on it.
func _glass_for(d: Dictionary) -> StandardMaterial3D:
	var tint: Color = d.get("glass_tint", Color("22303a"))
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.metallic = 0.75
	m.roughness = 0.09
	return m


func _emissive(colour: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	return m


func build() -> void:
	_build_ground()
	_build_roads()
	_build_blocks()
	# Street furniture lives in its own file; see city/street_furniture.gd.
	FURNITURE.new(self, materials).build()
	# Graffiti, posters, drains, kerbside clutter, oil and water. See city/street_art.gd.
	ART.new(self, 8123).build()


func _build_ground() -> void:
	# Ground, lots, gardens and boundary walls live in city/lots.gd. What used to be here
	# was one 560 m asphalt plane, so the space between buildings - the part you look at
	# most while walking - was tarmac and nothing else.
	#
	# Lots go down first so roads and pavements cut across them, which is the order they
	# were built in reality.
	LOTS.new(self, materials, 5501).build(PLAN.DISTRICTS)


func _build_roads() -> void:
	var road_mat: Material = materials["road"]
	var pave: Material = materials["pavement"]
	for road in PLAN.roads():
		var start: Vector2 = road["start"]
		var end: Vector2 = road["end"]
		var width: float = road["width"]
		var mid := (start + end) * 0.5
		var length := start.distance_to(end)
		var along_x := absf(end.x - start.x) > absf(end.y - start.y)

		# carriageway
		var size := Vector3(length, 0.04, width) if along_x else Vector3(width, 0.04, length)
		_box("Road_" + String(road["name"]), size, Vector3(mid.x, ROAD_Y, mid.y), road_mat)

		# kerbs either side, and pavement behind each kerb
		for side in [-1.0, 1.0]:
			var offset := (width * 0.5 + 0.15) * float(side)
			var kerb_pos := Vector3(mid.x, KERB_H * 0.5, mid.y + offset) if along_x \
				else Vector3(mid.x + offset, KERB_H * 0.5, mid.y)
			var kerb_size := Vector3(length, KERB_H, 0.3) if along_x else Vector3(0.3, KERB_H, length)
			_box("Kerb", kerb_size, kerb_pos, materials["plinth"])

			var pave_offset := (width * 0.5 + 0.3 + PAVEMENT_W * 0.5) * float(side)
			var pave_pos := Vector3(mid.x, KERB_H, mid.y + pave_offset) if along_x \
				else Vector3(mid.x + pave_offset, KERB_H, mid.y)
			var pave_size := Vector3(length, 0.06, PAVEMENT_W) if along_x else Vector3(PAVEMENT_W, 0.06, length)
			_box("Pavement", pave_size, pave_pos, pave)

		# centre line, dashed
		var dashes := int(length / 8.0)
		for d in dashes:
			var t := (float(d) + 0.5) / float(maxi(dashes, 1))
			var p := start.lerp(end, t)
			var dash := Vector3(3.0, 0.02, 0.16) if along_x else Vector3(0.16, 0.02, 3.0)
			_box("RoadMark", dash, Vector3(p.x, 0.03, p.y), materials["paint"])


func _build_blocks() -> void:
	# Building frontages on the plot grid, one row per block face along each avenue.
	var facade := FACADE.new(2024)
	for district_key in PLAN.DISTRICTS:
		var d: Dictionary = PLAN.DISTRICTS[district_key]
		var centre: Vector2 = d["centre"]
		var extent: Vector2 = d["extent"]
		var half := extent * 0.5
		# Walk the block faces nearest the district centre outwards.
		var rows := 3
		for row in rows:
			for side in [-1.0, 1.0]:
				var z := centre.y + float(side) * (half.y - float(row) * 22.0)
				var x := centre.x - half.x + 8.0
				while x < centre.x + half.x - 8.0:
					var width := facade.rng.randf_range(14.0, 26.0)
					if x + width > centre.x + half.x - 6.0:
						break
					# Heights vary plot by plot, not just by district: a street where every
					# building hits the same parapet line is the same blockout problem as
					# one where every facade is the same.
					var storeys := facade.rng.randi_range(int(d["storeys"].x), int(d["storeys"].y))
					if facade.rng.randf() < 0.22:
						storeys = maxi(2, storeys - 2)
					elif facade.rng.randf() < 0.14:
						storeys += 2
					# Architectural type: 0 walk-up, 1 concrete mid-rise, 2 glass tower.
					var variant := 0
					var roll_type := facade.rng.randf()
					if roll_type > 0.78:
						variant = 2
					elif roll_type > 0.48:
						variant = 1
					# The district's own materials, with a fallback so an unmapped name
					# is a plain wall rather than a crash.
					# The texture name picks the surface, but every district was drawing it at
					# white, so a brick street and a concrete street came out the same pale
					# grey under a morning sun. The tint comes from the district's own
					# palette: warm brick where it is residential, cool slate in the corporate
					# quarter, soot and rust in the yards.
					var tint: Color = d.get("tint", Color("ffffff"))
					var accent_tint: Color = d.get("accent_tint", tint)
					var district_materials := {
						"wall": _textured(String(d.get("wall", "Bricks023")) + "_color", tint, 2.6),
						"accent": _textured(String(d.get("accent", "Concrete013")) + "_color", accent_tint, 3.2),
						"glass": _glass_for(d),
						"glass_lit": materials["glass_lit"],
						"glass_cool": materials["glass_cool"],
						"reveal": materials["reveal"],
						"plinth": materials["plinth"],
						"roof": materials["roof"],
						"door": materials["door"],
						"black": materials["black"],
						"sign": materials["sign"],
					}
					var frontier := Vector2(x + width * 0.5, z)
					# Frontage faces the street: toward the district centre.
					var to_centre := (centre - frontier).normalized()
					var facing := atan2(to_centre.x, to_centre.y)
					# Houses, not blocks, wherever the district is residential and low.
					# A city where every building is a five-storey block is a city with
					# nowhere to live: the whole point of a neighbourhood is bungalows and
					# two-storey houses between the blocks.
					var residential: bool = String(d.get("character", "")).contains("residential")
					var low: bool = storeys <= 3
					if residential and low and facade.rng.randf() < 0.78:
						var house_kind := 0
						if facade.rng.randf() < 0.62:
							house_kind = 1
						elif facade.rng.randf() < 0.35:
							house_kind = 2
						facade.build_house(self, Vector3(frontier.x, 0.0, frontier.y), facing,
							width, facade.rng.randf_range(9.0, 13.0), district_materials, house_kind)
					else:
						facade.build(self, Vector3(frontier.x, 0.0, frontier.y), facing,
							width, facade.rng.randf_range(16.0, 26.0), storeys, district_materials, variant)
					x += width + facade.rng.randf_range(2.0, 7.0)

		# The district's own light: lamp posts along its facing edge, in its palette.
		_build_lamps(centre, half, d)


func _build_lamps(centre: Vector2, half: Vector2, d: Dictionary) -> void:
	var lamp_colour: Color = d["lamp"]
	var energy: float = d["lamp_energy"]
	var count := maxi(3, int(half.x / 18.0))
	for i in count:
		var t := (float(i) + 0.5) / float(count)
		var x := centre.x - half.x + t * half.x * 2.0
		# `z` is hoisted out of the per-side loop because the shopfront neon below
		# sits on the facade line and needs the same value as the posts. Leaving it
		# inside the loop made the neon a compile error, not a layout bug.
		var z := centre.y + float(half.y - 6.0)
		for side in [-1.0, 1.0]:
			z = centre.y + float(side) * (half.y - 6.0)
			# The post is geometry; the light is an omni with a short range so its pool is
			# local. A city lit by ambient is a city that looks like a model.
			_box("LampPost", Vector3(0.12, 6.4, 0.12), Vector3(x, 3.2, z), materials["reveal"])
			_box("LampHead", Vector3(0.7, 0.14, 0.3), Vector3(x, 6.4, z), materials["sign"])
			var light := OmniLight3D.new()
			light.name = "Lamp"
			light.position = Vector3(x, 6.2, z)
			light.light_color = lamp_colour
			light.light_energy = energy * 14.0
			light.omni_range = 16.0
			light.omni_attenuation = 1.5
			add_child(light)

		# Neon on the venues: a lit vertical on the facade line, canon's Violet Mile.
		if float(d["neon"]) > 0.5:
			var neon := _box("Neon", Vector3(0.3, 4.5, 0.2), Vector3(x + 2.4, 3.4, z + 1.2),
				_emissive(Color("c46ad0"), 1.6))
			neon.set_meta("neon", true)


func _box(node_name: String, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = at
	node.material_override = material
	add_child(node)
	return node


## The things that make a road a street: bins, bollards, hydrants, benches, planters,
## parked cars, posters and the overhead cables. A district with buildings and lamps
## but nothing at eye level reads as a blockout, which is exactly how it read.
##
## Everything here is placed against the pavement the road pass already laid, so the
## furniture is never in the carriageway.
