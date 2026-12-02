extends Node3D

## The warehouse interior — stage E of the pipeline, and the location the whole
## opening is *in*.
##
## Canon, quoted rather than paraphrased:
##   - "Opening, fixed order | D'Youngs studio mark → LEVERAGE title → ~30 s cinematic →
##     automatic voiced phone call with visible pickup → warehouse → city"
##     (`docs/THE_PIPELINE.md`)
##   - "Breakwater (docks): container lanes, customs offices, ferry infrastructure,
##     warehouses and the final exchange site." (`docs/canon/LEVERAGE_production_bible_draft.md`)
##   - "Eli calls Marcus, is seized in a staged abduction and moved to a warehouse."
##     (same document)
##   - "The warehouse cannot precede the intro — the intro is *in* the warehouse."
##     (`docs/THE_PIPELINE.md`)
##
## What canon does NOT specify, and therefore what this file must not pretend to know:
## the building's exact dimensions, its signage, its ownership, and who else is in it.
## The canon states outright that "interiors are design targets, not measured assets".
## So the layout below is a working *target* sized around the one thing that is measured —
## the call scene's table, a 0.905 m desk in a 1.8 m-tall figure's space — and every
## dimension here is a parameter, not a claim about the world.
##
## Look, from the approved palette and the absence of daylight in the introduction:
##   overcast night, sodium work lamps, wet concrete, cold harbour air through the shutter.
## Palette tokens used: Ink #10171D, Paper #F0EDE5, Steel #8B9B9B, Amber #E0B77E.
##
## Frames drawn from the canon districts: Breakwater's container lanes and ferry
## infrastructure are why the far end is a shutter onto a container yard, and why the
## floor is asphalt rather than a finished slab.

const ModelLibrary := preload("res://model_library.gd")

const PALETTE_INK := Color("10171D")
const PALETTE_PAPER := Color("F0EDE5")
const PALETTE_STEEL := Color("8B9B9B")
const PALETTE_AMBER := Color("E0B77E")

# Layout, in metres. A single-volume dock shed: long, high-sided, steel frame.
@export var length := 26.0
@export var width := 14.0
@export var height := 7.5
@export var bay_count := 4
@export var rack_aisles := 2

## Where the call's desk actually stands. This is not a design choice: the desk is the
## `table` node inside `provisional_pickup.glb`, at (0.42, 0.925, 0.46) in that model's
## space, and the call scene keeps its global transform. The legs and the work lamp go
## here so the desk is supported and lit where the model puts it.
@export var desk_zone := Vector3(0.42, 0.0, 0.46)

## The interior detail is dressed onto this node so a test can measure it.
var dressing: Node3D


func _ready() -> void:
	_build_shell()
	_build_frame()
	_build_roof_lights()
	_build_shutter_end()
	_build_dressing()


# ---------------------------------------------------------------------------
# Shell: floor, walls, ceiling. One mesh per surface so materials stay separable.
# ---------------------------------------------------------------------------

func _build_shell() -> void:
	var concrete := _concrete_material()
	var floor_mesh := _box("Floor", Vector3(width, 0.2, length), Vector3(0, -0.1, 0))
	floor_mesh.mesh.surface_set_material(0, _asphalt_material())

	# Walls are 0.3 m thick; the shutter end is left open for the yard.
	var wall_t := 0.3
	_box("WallNorth", Vector3(width, height, wall_t), Vector3(0, height * 0.5, -length * 0.5)).mesh.surface_set_material(0, concrete)
	_box("WallWest", Vector3(wall_t, height, length), Vector3(-width * 0.5, height * 0.5, 0)).mesh.surface_set_material(0, concrete)
	_box("WallEast", Vector3(wall_t, height, length), Vector3(width * 0.5, height * 0.5, 0)).mesh.surface_set_material(0, concrete)
	_box("Ceiling", Vector3(width, 0.25, length), Vector3(0, height, 0)).mesh.surface_set_material(0, _ceiling_material())


## The steel frame is what makes a long shed read as industrial rather than as a room:
## portal columns every bay, with a truss across the top of each.
func _build_frame() -> void:
	var steel := _steel_material()
	var spacing := length / float(bay_count)
	for i in bay_count + 1:
		var z: float = -length * 0.5 + spacing * float(i)
		for side in [-1.0, 1.0]:
			var x: float = side * (width * 0.5 - 0.35)
			_box("Column_%d_%d" % [i, int(side)], Vector3(0.35, height, 0.35), Vector3(x, height * 0.5, z)).mesh.surface_set_material(0, steel)
		# portal truss
		_box("Truss_%d" % i, Vector3(width, 0.28, 0.28), Vector3(0, height - 0.5, z)).mesh.surface_set_material(0, steel)
		# diagonal bracing, alternating so the bays do not look stamped
		var lean: float = 0.55 if i % 2 == 0 else -0.55
		var brace := _box("Brace_%d" % i, Vector3(0.16, 2.6, 0.16), Vector3(0, height - 1.9, z))
		brace.rotation.z = lean
		brace.mesh.surface_set_material(0, steel)

	# purlins along the length, tying the trusses together
	for k in 5:
		var x: float = -width * 0.5 + width * (float(k) + 0.5) / 5.0
		_box("Purlin_%d" % k, Vector3(0.16, 0.16, length), Vector3(x, height - 0.75, 0)).mesh.surface_set_material(0, steel)


func _build_roof_lights() -> void:
	# Sodium work lamps on the frame, one per bay, plus a cold fill at the desk end.
	var spacing := length / float(bay_count)
	# Sodium runs warm, near amber: #ffb05a, not white. The old amber-to-white blend plus
	# a bright albedo emissive made the fittings read as fluorescent tubes.
	var sodium := Color("ffab55")
	for i in bay_count:
		var z := -length * 0.5 + spacing * (float(i) + 0.5)
		var lamp := OmniLight3D.new()
		lamp.name = "WorkLamp_%d" % i
		lamp.position = Vector3(0, height - 1.0, z)
		lamp.light_color = sodium
		lamp.light_energy = 2.4
		# 12 m reached clean through the open shutter and lit the yard, which turned the
		# night outside into a pale plaza. 8.5 m still covers the 14 m width from four lamps
		# 6.5 m apart, and gives the shed the falloff it needed.
		lamp.omni_range = 8.5
		lamp.omni_attenuation = 1.6
		lamp.shadow_enabled = i % 2 == 0
		add_child(lamp)
		# a visible fitting so the light has a source in frame
		var shade := _box("LampShade_%d" % i, Vector3(1.1, 0.16, 0.42), lamp.position + Vector3(0, 0.18, 0))
		shade.mesh.surface_set_material(0, _emit_material(sodium, 0.7))

	var desk_fill := OmniLight3D.new()
	desk_fill.name = "DeskFill"
	desk_fill.position = desk_zone + Vector3(-1.6, 2.9, 1.4)
	desk_fill.light_color = Color("cfe0e8")
	desk_fill.light_energy = 1.5
	desk_fill.omni_range = 7.0
	desk_fill.shadow_enabled = true
	add_child(desk_fill)


## The end that opens onto the yard: a raised roller shutter with the night beyond it.
## Canon puts warehouses at Breakwater, where the lanes are containers and ferries, so
## the opening looks out rather than at a dead wall.
func _build_shutter_end() -> void:
	var steel := _steel_material()
	# header and sill
	_box("ShutterHeader", Vector3(width, 0.9, 0.4), Vector3(0, height - 0.45, length * 0.5 - 0.2)).mesh.surface_set_material(0, steel)
	_box("ShutterSill", Vector3(width, 0.12, 0.36), Vector3(0, 0.06, length * 0.5 - 0.2)).mesh.surface_set_material(0, steel)
	# the rolled shutter itself, part way up: this is the way out, and it is open
	var rolled := CylinderMesh.new()
	rolled.top_radius = 0.34
	rolled.bottom_radius = 0.34
	rolled.height = width - 0.6
	var roll := MeshInstance3D.new()
	roll.name = "ShutterRoll"
	roll.mesh = rolled
	roll.rotation.z = PI * 0.5
	roll.position = Vector3(0, height - 1.05, length * 0.5 - 0.15)
	roll.mesh.surface_set_material(0, steel)
	add_child(roll)

	# The night yard. It used to be one flat plane and it read as a black wall, which is
	# the worst thing the opening frame of the film can do: the shot looks *out* here, so
	# this is the depth in it. Built as real geometry — ground, container lane, a lamp,
	# and a fogged silhouette — because emissive planes alone give no parallax.
	_build_yard()

	# A cold rim from the yard, low and blue against the sodium interior. It is a rim, so
	# it has to stop at the sill: at energy 2.0 over a 14 m range it lit the whole yard and
	# the night outside came out as a pale grey plaza. Short range, tight falloff, and it
	# only kisses the concrete either side of the shutter.
	var yard_light := OmniLight3D.new()
	yard_light.name = "YardGlow"
	yard_light.position = Vector3(0, 2.2, length * 0.5 - 1.5)
	yard_light.light_color = Color("8eb6c8")
	yard_light.light_energy = 0.9
	yard_light.omni_range = 7.0
	yard_light.omni_attenuation = 2.0
	add_child(yard_light)


# ---------------------------------------------------------------------------
# Dressing: racks, pallets, drums, the desk's neighbours. Measured by a test.
# ---------------------------------------------------------------------------

func _build_dressing() -> void:
	dressing = Node3D.new()
	dressing.name = "Dressing"
	add_child(dressing)

	var steel := _steel_material()
	var timber := _timber_material()
	var crate_mat := _crate_material()

	# Rack aisles along the west side, as one back-to-back block. Earlier these ran east
	# to x 0.4, which is where the call desk stands (x 0.42): a rack upright and a shelf
	# of crates sat directly in front of Eli on the establishing move. The block now ends
	# at x -0.8, so the east lane and the desk are clear of it.
	# `x` is the west upright of each run; the shelf spans east from it.
	var aisle_w := 2.8
	for a in rack_aisles:
		var x: float = -width * 0.5 + 0.5 + float(a) * (aisle_w + 0.15)
		var levels := 3
		var rack_h := 3.4
		# Where this run of racking starts and ends, in z. The beams are exactly this
		# long: a beam sized to the whole building crosses every shot.
		var rack_z0 := -length * 0.5 + 2.0
		var rack_z1 := length * 0.5 - 6.5
		var rack_len := rack_z1 - rack_z0
		var rack_mid := (rack_z0 + rack_z1) * 0.5
		# uprights every 2.2 m
		var z := -length * 0.5 + 2.0
		# Racking stops 4 m short of the shutter end, so the camera's opening position
		# and the sightline to the desk are both clear.
		while z < length * 0.5 - 6.5:
			for side in [0.0, 1.0]:
				_stick(Vector3(0.12, rack_h, 0.12), Vector3(x + side * aisle_w, rack_h * 0.5, z), steel)
			z += 2.2
		# Shelf structure. This used to be one 2.8 m x 0.1 m x rack_len plate per level -
		# a solid steel table forty metres long, which is what the establishing shot was
		# looking at. Real racking is two narrow beams at the front and back edges with
		# cross-members between them, open underneath, so that is what is built here: the
		# beams are 0.06 m wide and the deck between them is a row of open slats.
		var x_mid: float = x + aisle_w * 0.5
		for level in levels:
			var y: float = 0.45 + float(level) * (rack_h - 0.6) / float(levels - 1)
			for edge in [0.0, 1.0]:
				var beam_x: float = x + float(edge) * aisle_w
				_stick(Vector3(0.065, 0.115, rack_len), Vector3(beam_x, y, rack_mid), steel)
			# Cross-members every 1.1 m, so the deck reads as slatted and not as a plate.
			var cz := rack_z0
			while cz < rack_z1:
				_stick(Vector3(aisle_w - 0.065, 0.045, 0.05),
					Vector3(x_mid, y - 0.02, cz), steel)
				cz += 1.1
			# End plates where the beams hook the uprights.
			for pz in [rack_z0, rack_z1]:
				_stick(Vector3(0.09, 0.16, 0.035), Vector3(x, y, pz), steel)
				_stick(Vector3(0.09, 0.16, 0.035), Vector3(x + aisle_w, y, pz), steel)
			var pz := rack_z0 + 1.2
			var n := 0
			while pz < rack_z1 - 1.0:
				if (a + level + n) % 3 != 2:
					_crate(Vector3(x_mid, y + 0.32, pz), timber, crate_mat, 1.0 + 0.12 * float(n % 3))
				pz += 3.1
				n += 1

	# Drums by the north wall. Modelled with a ribbed body, two rolling hoops and bungs;
	# a bare cylinder next to a person reads as a can.
	for i in 7:
		var dx: float = -4.6 + float(i % 4) * 0.75
		var dz: float = -length * 0.5 + 1.4 + float(i / 4) * 0.8
		if _prop_mesh("drum") != null:
			_prop("drum", Vector3(dx, 0.0, dz), 1.0, 0.0).name = "Drum_%d" % i
			continue
		var drum := CylinderMesh.new()
		drum.top_radius = 0.29
		drum.bottom_radius = 0.29
		drum.height = 0.88
		var node := MeshInstance3D.new()
		node.name = "Drum_%d" % i
		node.mesh = drum
		node.position = Vector3(dx, 0.44, dz)
		node.mesh.surface_set_material(0, steel)
		dressing.add_child(node)

	# Loose pallets by the loading wall, where they would be stacked before a run.
	# These used to sit on the shutter doorstep, which put a 1 m block of timber about
	# two metres in front of the establishing lens. They are pushed east and down the
	# wall, out of the move's axis and off the sightline to the desk.
	for i in 3:
		_crate(Vector3(width * 0.5 - 1.5 - float(i) * 0.1, 0.0, 2.2 - float(i) * 1.3), timber, crate_mat, 1.0)

	# The desk's corner: a crate turned into a surface, and a cable run to the office.
	_crate(Vector3(desk_zone.x - 1.9, 0.0, desk_zone.z + 1.2), timber, crate_mat, 1.15)

	# Roof structure under the ceiling so the top of frame is not blank.
	for i in 6:
		var z := -length * 0.5 + (float(i) + 0.5) * length / 6.0
		_stick(Vector3(width - 1.0, 0.12, 0.12), Vector3(0, height - 1.35, z), steel)


func _crate(at: Vector3, timber: Material, crate_mat: Material, scale_factor: float) -> void:
	var s := 0.82
	# The modelled crate has its origin at its centre and is 0.82 m cubed, so it is placed
	# half a crate up and scaled to the requested size. A quarter turn each time keeps a row
	# of crates from looking stamped.
	if _prop_mesh("crate") != null:
		var crate := _prop("crate", at + Vector3(0, s * 0.5 * scale_factor, 0), scale_factor,
			PI * 0.5 * float(dressing.get_child_count() % 4))
		crate.name = "Crate_%d" % dressing.get_child_count()
		return
	var body := _box("Crate_%d" % dressing.get_child_count(), Vector3(s * scale_factor, s * scale_factor, s * scale_factor), at + Vector3(0, s * 0.5 * scale_factor, 0), dressing)
	body.mesh.surface_set_material(0, crate_mat)
	# slat banding, so it reads as crated goods at a glance
	for band in 2:
		var y: float = at.y + s * scale_factor * (0.3 + 0.4 * float(band))
		var slat := _box("Slat", Vector3(s * 1.02 * scale_factor, 0.06, s * 1.02 * scale_factor), Vector3(at.x, y, at.z), dressing)
		slat.mesh.surface_set_material(0, timber)


func _stick(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var m := _box("Stick", size, at, dressing)
	m.mesh.surface_set_material(0, material)
	return m


## `host` is the node the box lands under. Dressing boxes pass `dressing`; without it
## they parented to Interior and the caller's later `dressing.add_child` failed with
## "already has a parent", leaving `Dressing` empty.
func _box(node_name: String, size: Vector3, at: Vector3, host: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = at
	var target: Node3D = host if host != null else self
	target.add_child(node)
	return node


## The cooked geometry record for a Blender-built prop, as a mesh.
##
## The heavy warehouse props - the banded crate, the cartons, the steel drums, the pallets -
## are modelled in `tools/blender/warehouse.py` and cooked to `asset_records/models/` by
## `tools/cook_models.mjs`. Placing the real thing is what stops the warehouse reading as a
## room full of cubes: the crates here used to be `BoxMesh`es with two flat bands painted on,
## which is exactly what a placeholder looks like at arm's length.
##
## Returns null when the record was not cooked, so a build from a bare checkout still runs.
var _prop_meshes: Dictionary = {}

func _prop_mesh(prop: String) -> ArrayMesh:
	if _prop_meshes.has(prop):
		return _prop_meshes[prop]
	var record := "res://asset_records/models/%s.json" % prop
	if not FileAccess.file_exists(record):
		_prop_meshes[prop] = null
		return null
	# One mesh, every surface, each with its own cooked material. Taking the first child of
	# `build()` lost every surface but the first - and the material with it, because it lives
	# on the `MeshInstance3D` - so every prop arrived white.
	var mesh := ModelLibrary.build_mesh(prop)
	_prop_meshes[prop] = mesh
	return mesh


## Places a cooked prop at `at`, optionally scaled and turned. Returns the node, or a plain
## box if the record is missing - a missing prop must not take the whole room down.
func _prop(prop: String, at: Vector3, scale_factor: float = 1.0, yaw: float = 0.0,
		host: Node3D = null) -> MeshInstance3D:
	var target: Node3D = host if host != null else dressing
	var mesh := _prop_mesh(prop)
	var node := MeshInstance3D.new()
	node.name = prop.capitalize()
	node.position = at
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_factor
	if mesh != null:
		node.mesh = mesh
	else:
		var fallback := BoxMesh.new()
		fallback.size = Vector3(0.8, 0.8, 0.8) * scale_factor
		node.mesh = fallback
	target.add_child(node)
	return node


# ---------------------------------------------------------------------------
# Materials. Texture files are PNG because the browser engine build has no JPEG
# decoder; see docs/THE_CALL_MODELS.md.
# -----------------------------------------------------------------------------

func _texture(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return null
	return ImageTexture.create_from_image(image)


func _concrete_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = PALETTE_STEEL.darkened(0.35)
	m.roughness = 0.92
	var tex := _texture("res://assets/warehouse/concrete_color.png")
	if tex:
		m.albedo_texture = tex
		m.uv1_scale = Vector3(3.0, 2.0, 1.0)
	return m


func _asphalt_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# Dark enough that the sodium pools read as pools. At the original PALETTE_INK + 0.08
	# the floor under a lamp went to near-white in the foreground of every wide shot.
	m.albedo_color = PALETTE_INK.darkened(0.42)
	# Damp, not polished. At roughness 0.55 with a roughness map multiplied in, the dark
	# patches of the map went to near-mirror and the sodium lamps blew the floor out to
	# white across half the frame. 0.86 keeps the streaks and loses the glare.
	m.roughness = 0.86
	m.metallic = 0.0
	var tex := _texture("res://assets/warehouse/concrete_roughness.png")
	if tex:
		m.roughness_texture = tex
		m.uv1_scale = Vector3(10.0, 26.0, 1.0)
	return m


func _ceiling_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = PALETTE_INK.lightened(0.03)
	m.roughness = 0.95
	return m


func _steel_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("39434a")
	m.metallic = 0.75
	m.roughness = 0.48
	return m


func _timber_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("6b5238")
	m.roughness = 0.85
	return m


func _crate_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("7d6444")
	m.roughness = 0.9
	return m


func _emit_material(colour: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = energy
	return m

## What is through the shutter: a Breakwater loading yard at night. Canon puts warehouses
## at Breakwater among "container lanes, customs offices, ferry infrastructure", so the
## view out is containers, a lamp, and the dark past them — not a painted backdrop.
func _build_yard() -> void:
	var yard := Node3D.new()
	yard.name = "Yard"
	add_child(yard)

	# Ground. The shed floor ends at the sill; this continues the same wet asphalt out.
	var ground := _box("YardGround", Vector3(56.0, 0.2, 40.0), Vector3(0, -0.1, length * 0.5 + 20.0), yard)
	# The yard ground is darker than the shed floor on purpose: it is beyond the lamps,
	# lit only by the yard post, and the interior's four sodium lamps would otherwise
	# turn the whole outside into a pale plaza (they did, at the first attempt).
	# Unshaded, with the night value written into the colour. Two facts forced this: the
	# shed's lamps carry into the yard and wash any lit surface to a pale grey, and on this
	# renderer an unshaded material is the only one whose colour reliably survives lighting
	# (same finding as the title card). The yard is *not* lit by the shed; it is lit by its
	# own post, and the post's pool is drawn by the ground colour instead of computed.
	ground.mesh.surface_set_material(0, _night_material(Color("1a2530")))

	# The apron: the concrete at the sill, outside the lamps. It is a separate strip in the
	# yard's night value because the lit shed floor otherwise ran 4 m into the dark and drew
	# a bright bar across the bottom third of the opening frame. Loading bays have this edge
	# for real — the lamps stop where the building does.
	var apron := _box("YardApron", Vector3(width, 0.2, 8.0), Vector3(0, -0.1, length * 0.5 + 4.0), yard)
	apron.mesh.surface_set_material(0, _night_material(Color("232f39")))

	# The container lane: two rows running away from the shutter, staggered so they read
	# in depth rather than as a wall. Muted steel, a rusted one, a faded olive one.
	var tints := [Color("3c4a50"), Color("5a4238"), Color("414b42"), Color("33424d")]
	for row in 2:
		var x_row: float = -7.4 + float(row) * 12.6
		for i in 5:
			var z: float = length * 0.5 + 9.5 + float(i) * 7.4 + float(row) * 3.2
			var body := _box("Container_%d_%d" % [row, i], Vector3(2.44, 2.59, 6.06),
				Vector3(x_row + float(i % 2) * 0.5, 1.295, z), yard)
			var tint: Color = tints[(row * 5 + i) % tints.size()].darkened(0.45)
			body.mesh.surface_set_material(0, _flat_material(tint, 0.8))
			# Corrugation: vertical ribs on the long faces. Without them a container is an
			# untextured cube, which is exactly how the first pass read.
			for rib in 9:
				var rz: float = z - 2.6 + float(rib) * 0.65
				for side in [-1.0, 1.0]:
					var rib_mesh := _box("ContainerRib_%d_%d_%d" % [row, i, rib],
						Vector3(0.06, 2.45, 0.12),
						Vector3(x_row + float(i % 2) * 0.5 + side * 1.23, 1.295, rz), yard)
					rib_mesh.mesh.surface_set_material(0, _flat_material(tint.lightened(0.12), 0.75))

	# A yard lamp on its own post: one cold light out in the dark, which is what makes the
	# outside read as bigger than the shed.
	var post := _box("YardPost", Vector3(0.18, 9.0, 0.18), Vector3(-8.5, 4.5, length * 0.5 + 14.0), yard)
	post.mesh.surface_set_material(0, _steel_material())
	var head := _box("YardLampHead", Vector3(1.0, 0.22, 0.5), Vector3(-8.5, 9.0, length * 0.5 + 14.0), yard)
	head.mesh.surface_set_material(0, _emit_material(Color("cfe4ee"), 1.4))
	var spill := OmniLight3D.new()
	spill.name = "YardLampLight"
	spill.position = Vector3(-8.5, 8.6, length * 0.5 + 14.0)
	spill.light_color = Color("bcd7e4")
	spill.light_energy = 2.4
	spill.omni_range = 15.0
	spill.omni_attenuation = 1.6
	yard.add_child(spill)

	# Far bank: a fogged silhouette so the lane has an end. Flat, dark, and far enough
	# that the scene's depth haze does the work.
	# A true silhouette: this is 34 m out and it is the largest single surface in the
	# opening frame. At #202b34 it read as a lit grey wall filling the middle of the shot
	# — the "pale plaza" that three passes of light tuning could not fix, because the
	# problem was never the lighting. Black albedo, and let depth haze separate it.
	# The far bank, as a broken skyline rather than one slab: a single 70 x 12 rectangle
	# read as a black box floating in the dark, with a hard top edge across the frame.
	for i in 5:
		var w: float = 10.0 + float(i % 3) * 5.0
		var h: float = 7.0 + float((i * 7) % 5) * 2.4
		var bx: float = -26.0 + float(i) * 12.0
		var block := _box("YardFar_%d" % i, Vector3(w, h, 0.4),
			Vector3(bx, h * 0.5, length * 0.5 + 34.0 + float(i % 2) * 3.0), yard)
		block.mesh.surface_set_material(0, _night_material(Color("0b1218")))

	# Markings on the ground, faded: containers need lanes to sit in.
	for i in 4:
		var line := _box("YardLine_%d" % i, Vector3(0.12, 0.02, 12.0),
			Vector3(-3.6 + float(i) * 2.4, 0.012, length * 0.5 + 8.0), yard)
		line.mesh.surface_set_material(0, _night_material(Color("4a4a42")))


func _flat_material(colour: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.roughness = roughness
	return m

## Yard surfaces: unshaded, colour as authored. See `_build_yard` for why.
func _night_material(colour: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = colour
	return m
