extends Node3D
## District layout test — builds the six canon districts and measures them.
##
## This is the world counterpart to core/selftest.gd. It answers questions with numbers instead of
## adjectives: did all six districts build, how many buildings, how much geometry, how many real
## lights, is the ground continuous enough to walk, and how far apart are the district centres.
##
## Run: godot --headless --path game --script world/city_test.gd  (see tools/lab/city_check.sh)

const City = preload("res://world/city.gd")

var _pass := 0
var _fail := 0


func _ok(cond: bool, name_text: String, detail := "") -> void:
	if cond:
		_pass += 1
		print("CITYTEST PASS %s %s" % [name_text, detail])
	else:
		_fail += 1
		print("CITYTEST FAIL %s %s" % [name_text, detail])


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var city: Node3D = City.new()
	city.name = "CinderCity"
	add_child(city)
	var ms := Time.get_ticks_msec() - t0

	var names: Array = city.DISTRICTS.keys()
	_ok(names.size() == 6, "six_districts", "n=%d %s" % [names.size(), str(names)])

	var canon := ["Hearthline", "Glassward", "Violet Mile", "Foundry Reach", "Low Cross",
		"Breakwater"]
	var missing := []
	for c in canon:
		if not names.has(c):
			missing.append(c)
	_ok(missing.is_empty(), "canon_names_present", "missing=%s" % str(missing))

	_ok(city.district_roots.size() == 6, "district_roots", "n=%d" % city.district_roots.size())

	var b: int = city.stats["buildings"]
	_ok(b >= 40, "building_count", "buildings=%d (expect >=40)" % b)
	var tris: int = city.stats["tris"]
	_ok(tris > 5000, "geometry_built", "tris=%d" % tris)
	var lights: int = city.stats["lights"]
	# A budget, not a floor. The first version of city.gd created 96 OmniLight3D nodes, which the
	# Mobile forward renderer cannot pay for on a phone; see LIGHTS_PER_DISTRICT.
	_ok(lights >= 12 and lights <= City.LIGHT_BUDGET_TOTAL, "light_budget",
		"lights=%d (budget %d)" % [lights, City.LIGHT_BUDGET_TOTAL])
	# Counted at build time, not by node name: Godot renames duplicate children (@LampPost@12), so a
	# name-based census undercounts. The builder's own tally is the reliable number.
	var posts: int = city.stats["lamp_posts"]
	var heads: int = city.stats["lamp_heads"]
	var emissive: int = city.stats["emissive_only"]
	_ok(posts == 96 and heads == 96, "lamp_geometry_full",
		"posts=%d heads=%d" % [posts, heads])
	_ok(lights + emissive == heads, "every_lamp_accounted",
		"%d real + %d emissive = %d heads" % [lights, emissive, heads])
	var coll: int = city.stats["colliders"]
	_ok(coll >= 40, "collision_present", "colliders=%d" % coll)
	_ok(city.interactables.size() == 6, "district_anchors_addressable",
		"n=%d" % city.interactables.size())

	# district centres must be distinct and on the layout grid, not piled on the origin
	var centres := []
	var min_sep := 1e9
	for n in names:
		var c: Vector3 = city.district_centre(n)
		centres.append(c)
		for o in centres:
			if o != c:
				min_sep = minf(min_sep, c.distance_to(o))
	_ok(min_sep >= 100.0, "districts_separated", "min centre separation=%.0f m" % min_sep)

	# every district must contain a non-trivial subtree (nothing silently empty)
	var thin := []
	for n in names:
		var root: Node3D = city.district_roots[n]
		var n_nodes := _count(root)
		if n_nodes < 30:
			thin.append("%s:%d" % [n, n_nodes])
	_ok(thin.is_empty(), "every_district_populated", "thin=%s" % str(thin))

	# the whole map must be walkable: a ray from 20 m up must hit the ground plane somewhere in
	# each district block (proves ground is continuous under the buildings, not just decorative)
	var space := get_world_3d().direct_space_state
	var holes := []
	for n in names:
		var c: Vector3 = city.district_centre(n)
		var from := c + Vector3(0, 20, 0)
		var q := PhysicsRayQueryParameters3D.create(from, c + Vector3(0, -6, 0))
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			holes.append(n)
	_ok(holes.is_empty(), "ground_continuous", "no floor under: %s" % str(holes))

	# The assertion that was missing: no road may pass through a building. The first layout put every
	# district centre on a street junction and buildings inside four-lane roads; nothing caught it
	# because no test compared the two footprints. This compares all of them.
	var overlaps: Array = []
	for r in city.road_rects:
		for f in city.footprints:
			if (r as Rect2).intersects(f as Rect2):
				overlaps.append("%s<->%s" % [r, f])
				if overlaps.size() > 4:
					break
	_ok(overlaps.is_empty(), "no_road_through_buildings",
		"%d roads x %d buildings, overlaps=%s"
		% [city.road_rects.size(), city.footprints.size(), str(overlaps.slice(0, 4))])

	# Every district entrance must be on open pavement: inside its own block and clear of every
	# building footprint. Four of six geometric centres are inside buildings, so entrances are what
	# the game and the movement tests actually aim at.
	var blocked_entrances := []
	for n in names:
		var e: Vector3 = city.district_entrance(n)
		for f in city.footprints:
			if (f as Rect2).has_point(Vector2(e.x, e.z)):
				blocked_entrances.append("%s@%s" % [n, e])
				break
	_ok(blocked_entrances.is_empty(), "district_entrances_clear",
		"6 entrances, inside a building: %s" % str(blocked_entrances))

	# ground datum: the walkable surface must be y = 0.0, the same plane the warehouse floor uses,
	# so a district and the warehouse can be co-placed without one sinking into the other.
	var g := _find_ground(city)
	_ok(g != null, "ground_exists", "StaticBody3D under city")
	if g != null:
		var top: float = (g as Node3D).position.y + _ground_half_height(g)
		_ok(absf(top) < 0.001, "ground_top_at_origin", "top y=%.3f (warehouse floor is 0.0)" % top)

	print("CITYTEST build_ms=%d nodes=%d" % [ms, _count(city)])
	print("CITYTEST SUMMARY pass=%d fail=%d" % [_pass, _fail])
	print("CITYTEST RESULT " + ("ALL_PASS" if _fail == 0 else "FAILURES"))
	get_tree().quit(0 if _fail == 0 else 1)


func _find_ground(n: Node) -> Node3D:
	if n.name == "Ground" and n is StaticBody3D:
		return n
	for c in n.get_children():
		var r := _find_ground(c)
		if r:
			return r
	return null


func _ground_half_height(body: Node3D) -> float:
	for c in body.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			return (c.shape as BoxShape3D).size.y * 0.5
	return 0.0


func _count_named(n: Node, target: String) -> int:
	var total := 0
	for c in n.get_children():
		if c.name.begins_with(target):
			total += 1
		total += _count_named(c, target)
	return total


func _count(n: Node) -> int:
	var total := 1
	for c in n.get_children():
		total += _count(c)
	return total
