extends RefCounted

## The city: six districts, as data. Nothing here draws.
##
## Canon (`docs/canon/LEVERAGE_production_bible_draft.md`, and the district table in
## `docs/THE_PIPELINE.md` §F) names the six and what each one is for:
##
##   Hearthline     residential, elevated rail, Marcus's shop and family home
##   Glassward      bank concourse, corporate atrium
##   Violet Mile    venues, neon, queues, bass bleed
##   Foundry Reach  repair yards, power distribution
##   Low Cross      contested market
##   Breakwater     container lanes, cranes, customs, ferry  <- the warehouse is here
##
## The warehouse already exists as authored geometry on its own plot, so this file does
## not re-place it; it reserves the ground.
##
## Geometry is authored, not sourced. `docs/THE_STREET_AND_THE_FIFTEEN_CATEGORIES.md`
## measured what is reachable — CC0 building kits at 1,252 triangles and no scanned
## architecture at all — and concluded that the only route that starts today is building
## facades as real geometry: bays, reveals, glazing, mullions. That is what the generator
## that reads this file does.
##
## Everything here is a **design target**, like the warehouse interior. Dimensions are
## plausible and consistent, not surveyed.

const INK := Color("10171D")
const PAPER := Color("F0EDE5")
const STEEL := Color("8B9B9B")
const TIDAL := Color("8EBAB6")
const AMBER := Color("E0B77E")
const SIGNAL := Color("E88771")

## The world is laid out on a grid of plots. A plot is one block face: 48 x 48 m.
const PLOT := 48.0

## Each district: where it sits, how dense, how tall, what material, what light.
## `centre` and `extent` are metres in world space; the origin is the middle of the city.
const DISTRICTS := {
	"hearthline": {
		"label": "Hearthline",
		"centre": Vector2(0.0, -140.0),
		"extent": Vector2(220.0, 180.0),
		"character": "residential, elevated rail, Marcus's shop and family home",
		"height": Vector2(9.0, 22.0),
		"storeys": Vector2(3, 6),
		"wall": "Bricks023",
		"accent": "Concrete013",
		"skyline": 0.35,
		"lamp": AMBER,
		"lamp_energy": 2.6,
		"tint": Color("c9b4a2"),
		"accent_tint": Color("a8a8a0"),
		"glass_tint": Color("243038"),
		"neon": 0.0,
		"pavement": "PavingStones001",
	},
	"glassward": {
		"label": "Glassward",
		"centre": Vector2(180.0, -40.0),
		"extent": Vector2(170.0, 200.0),
		"character": "bank concourse, corporate atrium",
		"height": Vector2(30.0, 78.0),
		"storeys": Vector2(8, 20),
		"wall": "Concrete012",
		"accent": "Bricks026",
		"skyline": 0.85,
		"lamp": TIDAL,
		"lamp_energy": 1.6,
		"tint": Color("b8c2c8"),
		"accent_tint": Color("8e9aa2"),
		"glass_tint": Color("121c24"),
		"neon": 0.15,
		"pavement": "PavingStones001",
	},
	"violet_mile": {
		"label": "Violet Mile",
		"centre": Vector2(30.0, 30.0),
		"extent": Vector2(190.0, 150.0),
		"character": "venues, neon, queues, bass bleed",
		"height": Vector2(12.0, 34.0),
		"storeys": Vector2(4, 9),
		"wall": "Bricks026",
		"accent": "Concrete016",
		"skyline": 0.55,
		"lamp": SIGNAL,
		"lamp_energy": 1.8,
		"tint": Color("b09a94"),
		"accent_tint": Color("9a8f9c"),
		"glass_tint": Color("2a2030"),
		"neon": 0.9,
		"pavement": "Asphalt002",
	},
	"foundry_reach": {
		"label": "Foundry Reach",
		"centre": Vector2(-190.0, 20.0),
		"extent": Vector2(180.0, 210.0),
		"character": "repair yards, power distribution",
		"height": Vector2(8.0, 26.0),
		"storeys": Vector2(2, 7),
		"wall": "Concrete016",
		"accent": "Bricks023",
		"skyline": 0.5,
		"lamp": AMBER,
		"lamp_energy": 1.5,
		"tint": Color("a89a86"),
		"accent_tint": Color("8f8578"),
		"glass_tint": Color("2a2a26"),
		"neon": 0.0,
		"pavement": "Asphalt001",
	},
	"low_cross": {
		"label": "Low Cross",
		"centre": Vector2(-40.0, 130.0),
		"extent": Vector2(200.0, 160.0),
		"character": "contested market",
		"height": Vector2(7.0, 18.0),
		"storeys": Vector2(2, 5),
		"wall": "Bricks026",
		"accent": "Concrete013",
		"skyline": 0.3,
		"lamp": AMBER,
		"lamp_energy": 2.0,
		"tint": Color("b5aa96"),
		"accent_tint": Color("9c9184"),
		"glass_tint": Color("26302c"),
		"neon": 0.4,
		"pavement": "PavingStones001",
	},
	"breakwater": {
		"label": "Breakwater",
		"centre": Vector2(150.0, 150.0),
		"extent": Vector2(210.0, 170.0),
		"character": "container lanes, cranes, customs, ferry",
		"height": Vector2(6.0, 16.0),
		"storeys": Vector2(1, 4),
		"wall": "Concrete021",
		"accent": "Concrete012",
		"skyline": 0.2,
		"lamp": TIDAL,
		"lamp_energy": 1.4,
		"tint": Color("9aa8ae"),
		"accent_tint": Color("7e8b91"),
		"glass_tint": Color("1c2a30"),
		"neon": 0.0,
		"pavement": "Asphalt003",
	},
}

## Where the game starts: the warehouse plot, at the Breakwater/Breakwater edge, so the
## shutter the opening looks through opens onto the lane the player then walks.
const WAREHOUSE_PLOT := Vector2(0.0, 0.0)


static func district_at(point: Vector2) -> String:
	# Nearest district centre that still contains the point; else nearest centre.
	var best := ""
	var best_distance := INF
	for key in DISTRICTS:
		var d: Dictionary = DISTRICTS[key]
		var centre: Vector2 = d["centre"]
		var half: Vector2 = (d["extent"] as Vector2) * 0.5
		var offset := (point - centre).abs()
		if offset.x <= half.x and offset.y <= half.y:
			return key
		var distance := centre.distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = key
	return best


## The street grid. Returns road centre-lines as {start, end, width} in world metres.
## Hearthline keeps its own elevated rail above the main avenue; that is built by the
## street generator, not here, because it is geometry.
static func roads() -> Array:
	var out: Array = []
	# Avenues run north-south and east-west on the plot grid, wide enough for two lanes
	# and a pavement either side.
	for i in range(-2, 3):
		var x := float(i) * PLOT * 2.0
		out.append({"start": Vector2(x, -260.0), "end": Vector2(x, 260.0), "width": 14.0, "name": "avenue_%d" % i})
	for i in range(-2, 3):
		var cross_z: float = float(i) * PLOT * 2.0 + PLOT
		out.append({"start": Vector2(-260.0, cross_z), "end": Vector2(260.0, cross_z),
			"width": 12.0, "name": "cross_%d" % i})
	return out


## District signatures the HUD and the missions read: what the player feels change when
## they cross a boundary.
static func signature(key: String) -> Dictionary:
	return DISTRICTS.get(key, DISTRICTS["hearthline"])
