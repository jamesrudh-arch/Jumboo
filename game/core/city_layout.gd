extends RefCounted
## The city's geometry, once, as data.
##
## Rendering, navigation, traffic, the map and the mission system all derive from this object,
## so the map cannot disagree with the ground the player walks on. Districts are axis-aligned
## regions of a 3200 x 2400 m extent. Block module is 50 x 75 m, taken from the reference city's
## African-township plot ratio (research/R01_WORLD_CONTEXT.md section 2).

const CITY_W := 3200.0
const CITY_H := 2400.0
const BLOCK_W := 50.0
const BLOCK_H := 75.0
const STREET_SERVICE := 12.0
const STREET_COLLECTOR := 22.0
const CITY_VERSION := 1

# id, display name, origin (x,z), size (w,h), ground height, density class, mood
const DISTRICTS := [
	{"id": "ashfall", "name": "Ashfall", "x": -1600.0, "z": -1200.0, "w": 1200.0, "h": 1000.0,
		"ground": -2.5, "density": "high", "rank": 0, "flood": true},
	{"id": "rust_harbor", "name": "Rust Harbor", "x": -400.0, "z": -1200.0, "w": 1300.0, "h": 900.0,
		"ground": -1.0, "density": "medium", "rank": 1, "flood": true},
	{"id": "foundry", "name": "The Foundry", "x": 900.0, "z": -1200.0, "w": 700.0, "h": 900.0,
		"ground": 0.0, "density": "medium", "rank": 2, "flood": false},
	{"id": "velvet_mile", "name": "Velvet Mile", "x": 600.0, "z": -300.0, "w": 1000.0, "h": 800.0,
		"ground": 1.5, "density": "high", "rank": 3, "flood": false},
	{"id": "central", "name": "Central", "x": -700.0, "z": -300.0, "w": 1300.0, "h": 800.0,
		"ground": 2.0, "density": "medium", "rank": 4, "flood": false},
	{"id": "gilded_heights", "name": "Gilded Heights", "x": -700.0, "z": 500.0, "w": 1600.0, "h": 700.0,
		"ground": 14.0, "density": "low", "rank": 5, "flood": false},
	{"id": "cemetery", "name": "Ashfall Cemetery", "x": -1600.0, "z": 500.0, "w": 900.0, "h": 700.0,
		"ground": 4.0, "density": "none", "rank": 2, "flood": false},
	{"id": "water", "name": "Bonny Reach", "x": 300.0, "z": 500.0, "w": 2200.0, "h": 700.0,
		"ground": -6.0, "density": "none", "rank": 1, "flood": true},
]


static func district_ids() -> Array[String]:
	var out: Array[String] = []
	for d in DISTRICTS:
		out.append(d["id"])
	return out


static func district(id: String) -> Dictionary:
	for d in DISTRICTS:
		if d["id"] == id:
			return d
	return {}


static func district_at(x: float, z: float) -> String:
	for d in DISTRICTS:
		var dx: float = d["x"]
		var dz: float = d["z"]
		if x >= dx and x < dx + d["w"] and z >= dz and z < dz + d["h"]:
			return d["id"]
	return ""


## Ground height at a world position, so anything that walks, drives or floats can ask the
## city where the floor is instead of every system inventing its own ramp.
static func ground_at(x: float, z: float) -> float:
	var id := district_at(x, z)
	if id.is_empty():
		return 0.0
	var d := district(id)
	var g: float = d["ground"]
	# Gilded Heights rises away from the city as a stepped hillside, matching the reference
	# city's high ground sitting above the low city rather than being a separate flat island.
	if id == "gilded_heights":
		var t: float = clampf((z - 500.0) / 700.0, 0.0, 1.0)
		g += floorf(t * 5.0) * 2.4
	return g


## The road grid for a district: collector roads on a coarse module, service roads on the block
## module. Returned as segments so the renderer, the traffic system and the map share one list.
static func road_grid(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := district(id)
	if d.is_empty() or d["density"] == "none":
		return out
	var x0: float = d["x"]
	var z0: float = d["z"]
	var w: float = d["w"]
	var h: float = d["h"]
	var step_x := BLOCK_W * 2.0 if d["density"] == "high" else BLOCK_W * 3.0
	var step_z := BLOCK_H if d["density"] == "high" else BLOCK_H * 2.0
	var x := x0 + step_x
	while x < x0 + w:
		out.append({"a": Vector3(x, 0, z0), "b": Vector3(x, 0, z0 + h),
			"width": STREET_SERVICE, "kind": "service", "district": id})
		x += step_x
	var z := z0 + step_z
	while z < z0 + h:
		out.append({"a": Vector3(x0, 0, z), "b": Vector3(x0 + w, 0, z),
			"width": STREET_SERVICE, "kind": "service", "district": id})
		z += step_z
	# Collectors run the district's long axis and are the through-routes between districts.
	out.append({"a": Vector3(x0, 0, z0 + h * 0.5), "b": Vector3(x0 + w, 0, z0 + h * 0.5),
		"width": STREET_COLLECTOR, "kind": "collector", "district": id})
	out.append({"a": Vector3(x0 + w * 0.5, 0, z0), "b": Vector3(x0 + w * 0.5, 0, z0 + h),
		"width": STREET_COLLECTOR, "kind": "collector", "district": id})
	return out


## Buildable lots for a district.
##
## Generated as blocks BETWEEN street centrelines, never by tiling and rejecting. Tiling straight
## through the road grid put buildings on the streets — the player spawned inside a block and was
## pushed onto a roof — and rejecting tiles afterwards deleted almost the whole district, because
## corridors that wide overlap most of the map.
##
## Each block is the cell between two adjacent grid lines, inset by half the street width, then
## cut into lots with a real gap between neighbours. In Ashfall that gap is the alley: the
## reference city builds hard to the boundary with service lanes under 12 m, and the alleys are how
## people move. In Gilded Heights the same code produces deep setbacks and detached massing.
static func lots(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := district(id)
	if d.is_empty():
		return out
	var density: String = d["density"]
	if density == "none":
		return out
	var x0: float = d["x"]
	var z0: float = d["z"]
	var w: float = d["w"]
	var h: float = d["h"]

	var step_x: float
	var step_z: float
	var target_w: float
	var target_h: float
	var gap: float
	var coverage: float
	match density:
		"high":
			step_x = BLOCK_W * 2.0; step_z = BLOCK_H
			target_w = 21.0; target_h = 20.0
			gap = 2.6; coverage = 0.94
		"medium":
			step_x = BLOCK_W * 3.0; step_z = BLOCK_H * 2.0
			target_w = 44.0; target_h = 40.0
			gap = 4.0; coverage = 0.86
		_:
			step_x = 200.0; step_z = 200.0
			target_w = 168.0; target_h = 168.0
			gap = 30.0; coverage = 0.62

	# Grid lines: regular spacing plus the two collectors, sorted so blocks are well formed.
	var xs: Array[float] = [x0]
	var x := x0 + step_x
	while x < x0 + w:
		xs.append(x)
		x += step_x
	xs.append(x0 + w)
	var zs: Array[float] = [z0]
	var z := z0 + step_z
	while z < z0 + h:
		zs.append(z)
		z += step_z
	zs.append(z0 + h)

	var street_half := STREET_SERVICE * 0.5
	for i in range(xs.size() - 1):
		for k in range(zs.size() - 1):
			var bx0 := xs[i] + street_half
			var bx1 := xs[i + 1] - street_half
			var bz0 := zs[k] + street_half
			var bz1 := zs[k + 1] - street_half
			var bw := bx1 - bx0
			var bh := bz1 - bz0
			if bw < 8.0 or bh < 8.0:
				continue
			# How many lots fit across this block at the target size.
			var nx := maxi(1, int(round(bw / target_w)))
			var nz := maxi(1, int(round(bh / target_h)))
			var lw := (bw - gap * (nx - 1)) / nx
			var lh := (bh - gap * (nz - 1)) / nz
			if lw < 4.0 or lh < 4.0:
				nx = 1; nz = 1
				lw = bw; lh = bh
			for a in nx:
				for b in nz:
					var lx := bx0 + a * (lw + gap)
					var lz := bz0 + b * (lh + gap)
					var cw := lw * coverage
					var ch := lh * coverage
					# Centre the covered footprint, which is what a setback actually looks like.
					var cx := lx + (lw - cw) * 0.5
					var cz := lz + (lh - ch) * 0.5
					out.append({
						"district": id, "x": cx, "z": cz, "w": cw, "h": ch,
						"ground": ground_at(cx + cw * 0.5, cz + ch * 0.5),
					})
	return out


## True when a position is clear of every building footprint. Used to place the player and
## scripted actors on open ground rather than inside a wall.
static func is_open(x: float, z: float, pad: float = 0.6) -> bool:
	for lot in lots(district_at(x, z)):
		if x > lot["x"] - pad and x < lot["x"] + lot["w"] + pad \
				and z > lot["z"] - pad and z < lot["z"] + lot["h"] + pad:
			return false
	return true


## A camera position standing in a street, looking along it.
##
## Test captures kept ending up inside a building because hand-picked coordinates have no idea
## where the geometry is. Deriving the shot from the road grid means the camera is guaranteed to
## be in the open, on a real street, facing the way that street runs.
static func street_view(district_id: String, along_collector: bool, from_end: bool = false) -> Dictionary:
	var segs := road_grid(district_id)
	var chosen: Dictionary = {}
	for s in segs:
		if along_collector and s["kind"] == "collector":
			chosen = s
			break
		if not along_collector and s["kind"] == "service" and chosen.is_empty():
			chosen = s
	if chosen.is_empty() and not segs.is_empty():
		chosen = segs[0]
	if chosen.is_empty():
		return {"pos": Vector3.ZERO, "look": Vector3.FORWARD}
	var a: Vector3 = chosen["a"]
	var b: Vector3 = chosen["b"]
	var start := b if from_end else a
	var end := a if from_end else b
	var dir := (end - start).normalized()
	# Stand back from the start of the segment and look down its length.
	var pos := start + dir * 26.0
	pos.y = ground_at(pos.x, pos.z) + 1.65
	var look := pos + dir * 60.0
	look.y = ground_at(look.x, look.z) + 2.2
	return {"pos": pos, "look": look, "district": district_id, "kind": chosen["kind"]}
