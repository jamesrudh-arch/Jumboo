extends Node3D
## Cinder City — the six canon districts, built as one traversable map.
##
## Canon (research/canon_recovered/canon_tree/LEVERAGE_production_bible_draft.md §3) names six
## districts and states they are "anchors rather than maximums":
##
##   Hearthline      residential — walk-up apartments, family businesses, elevated rail approach
##   Glassward       commercial  — bank concourse, civic offices, corporate atrium
##   Violet Mile     nightlife   — music venues, service lanes, licensed security
##   Foundry Reach   industrial  — repair yards, workshops, power distribution
##   Low Cross       criminal    — small businesses, contested public market
##   Breakwater      docks       — container lanes, customs, ferry, warehouses
##
## What this is, stated plainly: a **grey-box district layout**. Every building here is procedural
## box-and-plane geometry from core/kit.gd. The district footprints, road network, district
## adjacency, surface materials, street lighting and collision are real and traversable; the art is
## not. Nothing here is a downloaded building, and nothing here is described as finished.
##
## Layout is a 3 x 2 grid over a road network, chosen so the canon adjacency survives: Hearthline is
## inland residential, Glassward is the commercial core, Violet Mile sits between the core and the
## criminal quarter, Foundry Reach is the working edge, Low Cross is the contested middle, and
## Breakwater is the waterfront with the docks and the final-exchange warehouses.

const Kit = preload("res://core/kit.gd")

## One road lane is 3.5 m; blocks sit on a 150 m pitch so a district reads as a district.
const BLOCK := 150.0
const ROAD := 14.0
const SIDEWALK := 3.0

## Grid position (col, row) -> district. Row 0 is north (inland), row 1 is the waterfront.
const DISTRICTS := {
	"Hearthline": {"cell": Vector2i(0, 0), "kind": "residential",
		"note": "walk-up apartments, family businesses, elevated rail approach"},
	"Glassward": {"cell": Vector2i(1, 0), "kind": "commercial",
		"note": "bank concourse, civic offices, corporate atrium"},
	"Violet Mile": {"cell": Vector2i(2, 0), "kind": "nightlife",
		"note": "music venues, service lanes, licensed security"},
	"Foundry Reach": {"cell": Vector2i(0, 1), "kind": "industrial",
		"note": "repair yards, workshops, power distribution"},
	"Low Cross": {"cell": Vector2i(1, 1), "kind": "criminal",
		"note": "small businesses under competing protection demands, contested market"},
	"Breakwater": {"cell": Vector2i(2, 1), "kind": "docks",
		"note": "container lanes, customs offices, ferry infrastructure, warehouses"},
}

## Mobile light budget. Godot's Mobile forward renderer shades a bounded set of omni lights per
## object, and 17 street lamps per district x 6 districts = ~100 live lights is not something an
## iPhone 13 mini can pay for. The first version of this file did exactly that (96 lights, measured
## by city_test), so the budget is now explicit: a hard cap per district, emissive lamp heads for
## the rest so the street still reads at night, and a test assertion on the total.
const LIGHTS_PER_DISTRICT := 4
const LIGHT_BUDGET_TOTAL := 30

var mat: Dictionary = {}
var district_roots: Dictionary = {}
var stats := {"buildings": 0, "tris": 0, "roads": 0, "lights": 0, "colliders": 0,
	"lamp_posts": 0, "lamp_heads": 0, "emissive_only": 0}
var interactables: Array[Node3D] = []
## Axis-aligned building footprints in WORLD space: [Rect2, ...]. Recorded at construction so tests
## can prove roads and buildings are disjoint rather than trusting the layout by eye.
var footprints: Array = []
var road_rects: Array = []


func _ready() -> void:
	mat = Kit.palette()
	_build_ground()
	_build_roads()
	for dname in DISTRICTS:
		_build_district(dname, DISTRICTS[dname])
	# Count real collision nodes rather than incrementing a counter next to decoration.
	#
	# The first version did `stats.colliders += 1` beside piers, rail decks, transformers and fence
	# posts -- every one of which is a bare MeshInstance3D with no collision shape. That made the
	# reported "colliders=110" fiction: only the 47 buildings ever created a CollisionShape3D, and
	# the world really contains 67 shapes in total (47 of these plus the warehouse's). A test that
	# asserted "colliders >= 40" therefore passed while proving nothing.
	stats.colliders = _count_collision_shapes(self)
	stats.tris = _count_triangles(self)
	print("CITY districts=%d buildings=%d roads=%d lights=%d emissive_only=%d tris=%d colliders=%d"
		% [DISTRICTS.size(), stats.buildings, stats.roads, stats.lights, stats["emissive_only"],
			stats.tris, stats.colliders])
	print("CITY lighting posts=%d heads=%d real_lights=%d"
		% [stats["lamp_posts"], stats["lamp_heads"], stats.lights])


## Where a player actually ENTERS a district: its road frontage at the block's south-west corner,
## just inside the sidewalk.
##
## This is not cosmetic. Four of the six geometric centres sit inside a building footprint
## (Hearthline's centre is inside a 21 x 16 apartment, Glassward's inside the 60 x 30 civic
## concourse, Foundry Reach's inside a 34 x 40 workshop, Low Cross's inside a 14 x 18 unit), so
## "walk to the district centre" is a target that cannot be reached by walking. A district is
## entered from its street, and that point is always on open pavement.
##
## The south-west corner is chosen because it is clear of every district's authored content: the
## sidewalk band runs from -50 to -47 in local Z (2 m deep), and the south-west corner of each
## district's building group leaves local X -40..-25 open. Verified against the footprints in
## city_test, not by eye.
func district_entrance(dname: String) -> Vector3:
	var centre := district_centre(dname)
	var inset := BLOCK * 0.5 - ROAD * 0.5 - 1.5
	return Vector3(centre.x - 35.0, 0.0, centre.z + inset)


## Is a world-space point clear of every building footprint, with `margin` metres of clearance?
##
## Population placement needs this. A district entrance is walkable, but a lattice of points around
## it is not: four of the six district centres sit inside a building, and a naive spread put 13 of
## 31 pedestrian bodies inside a wall, where they cannot stand on the ground. Asking the city is the
## only correct answer, because the city is what knows where its buildings are.
func is_open(x: float, z: float, margin := 0.8) -> bool:
	for f in footprints:
		var r: Rect2 = f
		if x > r.position.x - margin and x < r.position.x + r.size.x + margin \
				and z > r.position.y - margin and z < r.position.y + r.size.y + margin:
			return false
	return true


## Centre of a district in world space. The map is centred on the origin.
func district_centre(dname: String) -> Vector3:
	var c: Vector2i = DISTRICTS[dname]["cell"]
	var x := (c.x - 1) * BLOCK
	var z := (c.y - 0.5) * BLOCK
	return Vector3(x, 0.0, z)


func _track(node: Node3D) -> Node3D:
	if node is MeshInstance3D:
		var m: Mesh = (node as MeshInstance3D).mesh
		if m != null:
			stats.tris += m.get_faces().size() / 3
	return node


# ---------------------------------------------------------------- ground and roads

## Ground is a 0.4 m slab whose TOP surface sits at y = 0.0.
##
## This matters for integration: the warehouse floor slab is centred at y = -0.2 with a thickness of
## 0.4, so its walkable surface is also y = 0.0. The first version of this file centred the slab on
## the origin, putting its top at +0.2; dropping the warehouse onto that ground would have buried it
## 20 cm, submerging 110 colliders and the player's feet. One datum, enforced by test.
func _build_ground() -> void:
	var ground := Kit.ground(Vector3(BLOCK * 4.0, 0.4, BLOCK * 3.0), mat["concrete"])
	ground.position = Vector3(0, -0.2, 0)
	add_child(ground)


## Roads run on the BOUNDARIES between blocks, so each district occupies a clean 150 m block and no
## road passes through a building.
##
## The first version of this laid avenues at z = +-75 and streets at x = -150/0/+150 -- exactly the
## district CENTRES -- and put sidewalks at +-73.5, which is outside the block and on top of the
## avenue. Buildings therefore sat in the middle of four-lane roads, and no test noticed because
## nothing asserted that road and building footprints were disjoint. city_test does now.
##
## Streets are 4 north-south at x = +-225, +-75 and 3 east-west at z = -150, 0, +150. The outer
## streets sit on the map edge rather than past it, which keeps each district's authored building
## coordinates inside its own block.
func _build_roads() -> void:
	var span_x := BLOCK * 4.0
	var span_z := BLOCK * 3.0
	for z in [-BLOCK, 0.0, BLOCK]:
		add_child(_track(Kit.plane(Vector2(span_x, ROAD), mat["floor"], "AvenueEW")))
		road_rects.append(Rect2(-span_x * 0.5, z - ROAD * 0.5, span_x, ROAD))
		stats.roads += 1
		add_child(_track(_road_markings(Vector3(0, 0.01, z), span_x, true)))
	for x in [-BLOCK * 1.5, -BLOCK * 0.5, BLOCK * 0.5, BLOCK * 1.5]:
		add_child(_track(Kit.plane(Vector2(ROAD, span_z), mat["floor"], "StreetNS")))
		road_rects.append(Rect2(x - ROAD * 0.5, -span_z * 0.5, ROAD, span_z))
		stats.roads += 1
		add_child(_track(_road_markings(Vector3(x, 0.01, 0), span_z, false)))
	print("CITY roads laid=%d (boundaries: x=+-225,+-75 z=-150,0,150)" % stats.roads)


func _road_markings(centre: Vector3, length: float, along_x: bool) -> Node3D:
	var holder := Node3D.new()
	holder.name = "Markings"
	holder.position = centre
	var dash := 4.0
	var gap := 4.0
	var n := int(length / (dash + gap))
	for i in n:
		var off := -length * 0.5 + float(i) * (dash + gap) + dash * 0.5
		var size := Vector2(dash, 0.25) if along_x else Vector2(0.25, dash)
		var m := Kit.plane(size, mat["concrete"], "Dash")
		m.position = Vector3(off, 0.0, 0.0) if along_x else Vector3(0.0, 0.0, off)
		holder.add_child(_track(m))
	return holder


# ---------------------------------------------------------------- districts

func _build_district(dname: String, spec: Dictionary) -> void:
	var root := Node3D.new()
	root.name = dname.replace(" ", "")
	root.position = district_centre(dname)
	add_child(root)
	district_roots[dname] = root

	# Sidewalks sit INSIDE the block edge. Previously they were placed at
	# +-(BLOCK/2 - SIDEWALK/2) = +-73.5, which is outside a 75 m half-block: they floated over the
	# avenue instead of lining the frontage.
	var inset := BLOCK * 0.5 - ROAD * 0.5 - SIDEWALK * 0.5
	for side in [-1, 1]:
		var sw := Kit.plane(Vector2(BLOCK - ROAD, SIDEWALK), mat["concrete_dark"], "Sidewalk")
		sw.position = Vector3(0, 0.02, side * inset)
		root.add_child(_track(sw))
		var sw2 := Kit.plane(Vector2(SIDEWALK, BLOCK - ROAD), mat["concrete_dark"], "Sidewalk")
		sw2.position = Vector3(side * inset, 0.02, 0)
		root.add_child(_track(sw2))

	match String(spec["kind"]):
		"residential":
			_build_residential(root)
		"commercial":
			_build_commercial(root)
		"nightlife":
			_build_nightlife(root)
		"industrial":
			_build_industrial(root)
		"criminal":
			_build_low_cross(root)
		"docks":
			_build_docks(root)
		_:
			push_warning("CITY unknown district kind: " + String(spec["kind"]))

	_build_street_lights(root)
	_register_district_anchor(dname, root)


## A thin interactable marker so the district is addressable from the mission/AI layer rather than
## being scenery the code cannot refer to.
func _register_district_anchor(dname: String, root: Node3D) -> void:
	var anchor := Node3D.new()
	anchor.name = "DistrictAnchor"
	anchor.set_meta("poi_id", "district_" + dname.to_lower().replace(" ", "_"))
	anchor.add_child(Kit.cylinder(0.6, 0.06, mat["steel"], 16, "Plaque"))
	root.add_child(anchor)
	interactables.append(anchor)


# ---- Hearthline: walk-up apartments, family businesses, elevated rail approach
func _build_residential(root: Node3D) -> void:
	var rows := 5
	var cols := 4
	for r in rows:
		for c in cols:
			if (r + c) % 3 == 2:
				continue  # leave a courtyard gap
			var h := 9.0 + float((r * 7 + c * 3) % 4) * 3.0
			var w := 18.0 + float((c * 5) % 7)
			var x := -BLOCK * 0.5 + 22.0 + float(c) * 26.0
			var z := -BLOCK * 0.5 + 26.0 + float(r) * 24.0
			_place_building(root, Vector3(x, 0, z), Vector3(w, h, 16.0), mat["concrete"],
				mat["glass"], "Apartment_%d_%d" % [r, c])
			# balconies on the street face
			for f in int(h / 3.0):
				var b := Kit.box(Vector3(w * 0.7, 0.15, 1.1), mat["concrete_dark"], "Balcony")
				b.position = Vector3(x, 3.0 + float(f) * 3.0, z + 8.2)
				root.add_child(_track(b))
	# family business strip on the south edge
	for i in 5:
		var x := -BLOCK * 0.5 + 20.0 + float(i) * 28.0
		_place_building(root, Vector3(x, 0, BLOCK * 0.5 - 22.0), Vector3(16.0, 4.2, 12.0),
			mat["wood"], mat["glass"], "Shopfront_%d" % i)
		# awning
		var a := Kit.box(Vector3(14.0, 0.2, 3.0), mat["fabric_red"], "Awning")
		a.position = Vector3(x, 3.4, BLOCK * 0.5 - 28.0)
		root.add_child(_track(a))
	# elevated rail approach: a raised deck on piers running north-south
	for i in 6:
		var z := -BLOCK * 0.5 + 18.0 + float(i) * 22.0
		_solid(root, Vector3(1.8, 7.0, 1.8), mat["steel_dark"],
			Vector3(-BLOCK * 0.5 + 8.0, 3.5, z), "RailPier")
	_solid(root, Vector3(7.0, 0.6, BLOCK - 20.0), mat["concrete_dark"],
		Vector3(-BLOCK * 0.5 + 8.0, 7.0, 0), "RailDeck")


# ---- Glassward: bank concourse, civic offices, corporate atrium
func _build_commercial(root: Node3D) -> void:
	# four corner towers, taller than anything around them
	var towers := [Vector2(-38, -38), Vector2(38, -38), Vector2(-38, 38), Vector2(38, 38)]
	for i in towers.size():
		var t: Vector2 = towers[i]
		var h := 42.0 + float(i) * 8.0
		_place_building(root, Vector3(t.x, 0, t.y), Vector3(30.0, h, 30.0),
			mat["steel"], mat["glass"], "Tower_%d" % i)
		# parapet
		var p := Kit.box(Vector3(31.0, 0.9, 31.0), mat["steel_dark"], "Parapet")
		p.position = Vector3(t.x, h + 0.45, t.y)
		root.add_child(_track(p))
	# civic concourse: a low, wide, glassed block in the middle
	_place_building(root, Vector3(0, 0, -6), Vector3(60.0, 11.0, 30.0), mat["sheet"],
		mat["glass"], "CivicConcourse")
	# colonnade across the concourse front
	for i in 9:
		_solid(root, Vector3(1.4, 9.0, 1.4), mat["sheet"],
			Vector3(-28.0 + float(i) * 7.0, 4.5, 10.5), "Column")
	# corporate atrium dome (a compressed sphere reads as a dome at this scale)
	var dome := Kit.sphere(11.0, mat["glass"], "AtriumDome")
	dome.position = Vector3(0, 9.0, 24.0)
	dome.scale = Vector3(1.0, 0.55, 1.0)
	root.add_child(_track(dome))


# ---- Violet Mile: music venues, service lanes, licensed security
func _build_nightlife(root: Node3D) -> void:
	# venue frontages down one side, service lane behind them
	for i in 5:
		var x := -BLOCK * 0.5 + 22.0 + float(i) * 26.0
		_place_building(root, Vector3(x, 0, 24.0), Vector3(22.0, 12.0, 26.0), mat["concrete_dark"],
			mat["glass"], "Venue_%d" % i)
		# neon fascia
		var sign := Kit.box(Vector3(18.0, 2.0, 0.4), Kit.mat(Color(0.85, 0.15, 0.75), 0.4,
			0.0, Color(1.0, 0.2, 0.9), 3.0), "NeonSign")
		sign.position = Vector3(x, 8.0, 10.6)
		root.add_child(_track(sign))
		stats.lights += 0  # emission, not a real light: counted separately, never as a Light3D
	# service lane: narrow, low, dark, with dumpsters
	var lane := Kit.plane(Vector2(BLOCK - 20.0, 6.0), mat["floor"], "ServiceLane")
	lane.position = Vector3(0, 0.03, -8.0)
	root.add_child(_track(lane))
	for i in 4:
		_solid(root, Vector3(2.2, 1.5, 1.6), mat["steel_dark"],
			Vector3(-BLOCK * 0.35 + float(i) * 22.0, 0.75, -5.0), "Dumpster")
	# security kiosk at the lane mouth
	_place_building(root, Vector3(-BLOCK * 0.5 + 12.0, 0, -2.0), Vector3(7.0, 3.2, 7.0),
		mat["concrete"], mat["glass"], "SecurityKiosk")


# ---- Foundry Reach: repair yards, workshops, power distribution
func _build_industrial(root: Node3D) -> void:
	# three sheds with sawtooth roofs, plus a substation
	for i in 3:
		var x := -BLOCK * 0.5 + 28.0 + float(i) * 40.0
		_place_building(root, Vector3(x, 0, 18.0), Vector3(34.0, 9.0, 40.0), mat["rust"],
			mat["glass"], "Workshop_%d" % i)
		for k in 3:
			var tooth := Kit.box(Vector3(11.0, 0.3, 41.0), mat["steel_dark"], "Sawtooth")
			tooth.position = Vector3(x - 11.0 + float(k) * 11.0, 9.6 + float(k) * 0.8, 18.0)
			tooth.rotation_degrees.z = 12.0
			root.add_child(_track(tooth))
	# power distribution: transformer yard with pylons
	for i in 4:
		_solid(root, Vector3(1.2, 18.0, 1.2), mat["steel"],
			Vector3(-BLOCK * 0.5 + 20.0 + float(i) * 12.0, 9.0, -28.0), "Pylon")
	var yard := Kit.box(Vector3(56.0, 0.2, 18.0), mat["concrete_dark"], "TransformerYard")
	yard.position = Vector3(-BLOCK * 0.5 + 38.0, 0.1, -28.0)
	root.add_child(_track(yard))
	for i in 3:
		_solid(root, Vector3(3.0, 3.0, 2.4), mat["steel_dark"],
			Vector3(-BLOCK * 0.5 + 22.0 + float(i) * 12.0, 1.6, -28.0), "Transformer")
	# repair yard fence line
	for i in 10:
		var f := Kit.box(Vector3(0.2, 2.4, 2.4), mat["steel"], "FencePost")
		f.position = Vector3(-BLOCK * 0.5 + 12.0 + float(i) * 12.0, 1.2, -BLOCK * 0.5 + 14.0)
		root.add_child(_track(f))


# ---- Low Cross: small businesses, contested public market
func _build_low_cross(root: Node3D) -> void:
	# dense small units on three sides, a market square in the middle
	for side in 3:
		for i in 4:
			var x := -BLOCK * 0.5 + 20.0 + float(i) * 30.0
			var z := -BLOCK * 0.5 + 20.0 + float(side) * 30.0
			_place_building(root, Vector3(x, 0, z), Vector3(14.0, 5.5 + float((i + side) % 3) * 2.0,
				18.0), mat["wood_dark"], mat["glass"], "Unit_%d_%d" % [side, i])
	# market square: a paved area with stalls
	var square := Kit.plane(Vector2(52.0, 34.0), mat["concrete"], "MarketSquare")
	square.position = Vector3(18.0, 0.05, 18.0)
	root.add_child(_track(square))
	for i in 6:
		var sx := 0.0 + float(i % 3) * 16.0
		var sz := 6.0 + float(i / 3) * 14.0
		_solid(root, Vector3(6.0, 1.1, 3.0), mat["wood"],
			Vector3(sx, 0.55, sz), "Stall")
		for leg in 4:
			var l := Kit.box(Vector3(0.15, 1.1, 0.15), mat["wood_dark"], "StallLeg")
			l.position = Vector3(sx - 2.7 + float(leg % 2) * 5.4, 0.55, sz - 1.2 + float(leg / 2) * 2.4)
			root.add_child(_track(l))
		var canopy := Kit.box(Vector3(6.4, 0.1, 3.4), mat["fabric_red"], "Canopy")
		canopy.position = Vector3(sx, 2.4, sz)
		root.add_child(_track(canopy))


# ---- Breakwater: container lanes, customs, ferry, warehouses
func _build_docks(root: Node3D) -> void:
	# quay edge: the ground drops to a water plane south of the district
	var water := Kit.plane(Vector2(BLOCK * 1.4, 60.0), Kit.mat(Color(0.10, 0.18, 0.24), 0.12,
		0.35), "Water")
	water.position = Vector3(0, -1.2, BLOCK * 0.5 + 34.0)
	root.add_child(_track(water))
	# quay wall
	var quay := Kit.box(Vector3(BLOCK * 1.4, 3.0, 1.5), mat["concrete_dark"], "QuayWall")
	quay.position = Vector3(0, -1.0, BLOCK * 0.5 + 4.0)
	root.add_child(_track(quay))
	# container lanes: stacked containers in rows
	var colours := [Color(0.55, 0.18, 0.15), Color(0.15, 0.32, 0.45), Color(0.20, 0.38, 0.24),
		Color(0.55, 0.42, 0.12)]
	for lane in 3:
		for i in 6:
			var x := -BLOCK * 0.5 + 18.0 + float(i) * 12.0
			var z := -BLOCK * 0.5 + 26.0 + float(lane) * 24.0
			var stack := 1 + ((i + lane) % 2)
			for s in stack:
				_solid(root, Vector3(11.5, 2.6, 2.5),
					Kit.mat(colours[(i + lane) % colours.size()], 0.7),
					Vector3(x, 1.3 + float(s) * 2.65, z), "Container")
			# custom house and ferry terminal
	_place_building(root, Vector3(-BLOCK * 0.5 + 30.0, 0, -18.0), Vector3(30.0, 8.0, 20.0),
		mat["sheet"], mat["glass"], "CustomsHouse")
	_place_building(root, Vector3(BLOCK * 0.5 - 34.0, 0, 10.0), Vector3(26.0, 10.0, 22.0),
		mat["concrete"], mat["glass"], "FerryTerminal")
	# ferry pier
	var pier := Kit.box(Vector3(8.0, 0.5, 40.0), mat["wood_dark"], "FerryPier")
	pier.position = Vector3(BLOCK * 0.5 - 34.0, -0.6, BLOCK * 0.5 + 18.0)
	root.add_child(_track(pier))


# ---------------------------------------------------------------- shared pieces

## A solid prop with collision. Containers, piers and pylons are things the player walks into; the
## first version of this file made them bare meshes, so the only solid geometry in six districts was
## the 47 building boxes. Anything taller than knee height and thicker than a sign now gets a body.
func _solid(root: Node3D, size: Vector3, material: Material, pos: Vector3, label: String,
		rot_deg := Vector3.ZERO) -> StaticBody3D:
	var body := Kit.wall(size, material, label)
	body.position = pos
	body.rotation_degrees = rot_deg
	root.add_child(_track(body))
	return body


## Real triangles anywhere under `n`, summed from actual mesh faces.
func _count_triangles(n: Node) -> int:
	var t := 0
	if n is MeshInstance3D and n.mesh != null:
		t += n.mesh.get_faces().size() / 3
	for c in n.get_children():
		t += _count_triangles(c)
	return t


## Real collision shapes anywhere under `n`. This is the only number reported as "colliders".
func _count_collision_shapes(n: Node) -> int:
	var t := 1 if n is CollisionShape3D else 0
	for c in n.get_children():
		t += _count_collision_shapes(c)
	return t


func _place_building(root: Node3D, base: Vector3, size: Vector3, body: Material,
		glass: Material, label: String) -> void:
	var world := root.position + base
	footprints.append(Rect2(world.x - size.x * 0.5, world.z - size.z * 0.5, size.x, size.z))
	var b := Kit.box(size, body, label)
	b.position = base + Vector3(0, size.y * 0.5, 0)
	root.add_child(_track(b))
	stats.buildings += 1
	var body3d := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body3d.add_child(cs)
	body3d.position = b.position
	root.add_child(body3d)
	# a band of glazing so the mass reads as a building rather than a cube
	var band_h := minf(2.2, size.y * 0.25)
	var rows := int(size.y / 3.2)
	for r in range(1, rows):
		var g := Kit.box(Vector3(size.x * 0.86, band_h, 0.15), glass, "Glazing")
		g.position = Vector3(base.x, float(r) * 3.2, base.z + size.z * 0.5 + 0.02)
		root.add_child(_track(g))


## Street lighting under a fixed mobile budget.
##
## Every lamp gets a post and a glowing head, because that is geometry and costs nothing per pixel.
## Only LIGHTS_PER_DISTRICT of them get a real OmniLight3D; the others are emissive only. The count
## is reported and asserted by city_test so it cannot silently grow again.
func _build_street_lights(root: Node3D) -> void:
	var n := 8
	var lit := 0
	for i in n:
		var x := -BLOCK * 0.5 + 16.0 + float(i) * (BLOCK - 32.0) / float(n - 1)
		for side in [-1, 1]:
			_solid(root, Vector3(0.28, 7.0, 0.28), mat["steel_dark"],
				Vector3(x, 3.5, side * (BLOCK * 0.5 - 4.0)), "LampPost")
			stats["lamp_posts"] += 1
			var head := Kit.box(Vector3(0.6, 0.18, 1.4),
				Kit.mat(Color(1.0, 0.9, 0.72), 0.35, 0.0, Color(1.0, 0.86, 0.62), 2.2), "LampHead")
			head.position = Vector3(x, 7.0, side * (BLOCK * 0.5 - 3.4))
			root.add_child(_track(head))
			stats["lamp_heads"] += 1
			if lit < LIGHTS_PER_DISTRICT:
				var lamp := OmniLight3D.new()
				lamp.position = Vector3(x, 6.7, side * (BLOCK * 0.5 - 3.4))
				lamp.light_color = Color(1.0, 0.86, 0.68)
				lamp.light_energy = 1.6
				lamp.omni_range = 18.0
				lamp.shadow_enabled = false
				root.add_child(lamp)
				stats.lights += 1
				lit += 1
			else:
				stats["emissive_only"] += 1
