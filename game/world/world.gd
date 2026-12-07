extends Node3D
## LEVERAGE — Cinder City world shell.
##
## This is the one place the city and the warehouse are composed. It exists so that neither district
## builder nor the warehouse script has to know about the other, and so there is no second world
## system: `world.gd` owns placement, the datum, and the combined budget; `city.gd` owns the six
## districts; `warehouse.gd` owns Marcus's shop, yard and interior.
##
## Two things this file is responsible for that are easy to get wrong:
##
## 1. **The shared ground datum.** `city.gd` lays a slab whose walkable top is y = 0.0, and
##    `warehouse.gd`'s floor has its top at y = 0.0 too. Both are placed at their own local origin,
## so
##    the warehouse is simply offset in X/Z and never in Y. Placing it on a different datum would
## sink
##    it 20 cm and put its 110 colliders under the ground.
##
## 2. **The light budget.** The warehouse brings 16 omni lights and the districts bring 4 each
##    (24 across six). Godot's Mobile renderer shades a bounded set of omni lights per object, so
## the
##    shell trims district lights to fit a single project-wide cap and reports what it did rather
## than
##    letting the total drift.
##
## The warehouse site is inside Hearthline's block, west of the x = -225 street, clear of every
## building footprint and every road — asserted by tests/world_test.gd, not by eye.

const City = preload("res://world/city.gd")
const Warehouse = preload("res://world/warehouse.gd")
const NpcSpawner = preload("res://world/npc_spawner.gd")
const Director = preload("res://sim/entity_director.gd")

## Warehouse interior is 22 x 16 with a 12 m yard on +Z. This site keeps all of it inside the block,
## west of the street at x = -225 (which occupies -232..-218) and north of the avenue at z = -150.
const WAREHOUSE_ORIGIN := Vector3(-255.0, 0.0, -132.0)

## Whole-project omni light cap.
##
## Measured reality: warehouse 16 + six districts x 4 = 40. This cap sits above that so nothing is
## trimmed today, and the trimming path stays live and tested for when a district adds lights.
##
## Honesty note: 48 is a *chosen* ceiling, not a measured iPhone capability. No iPhone has run this.
## It exists so the number cannot drift upward unnoticed, and the integration test asserts both the
## ceiling and that the trim path removes exactly the excess and never touches the warehouse.
const TOTAL_LIGHT_BUDGET := 48

var city: Node3D
var warehouse: Node3D
var npc_spawner: Node3D
## The population system that owns every entity in the world. `npc_spawner` is a compatibility view
## onto it; this is the real thing, and it is what missions, events and future systems talk to.
var population: Node3D
## Aggregated interactables from every subsystem. mission_01.gd reads `level.interactables` and
## calls `level.open_roller_door()`, so the shell presents exactly that interface. Doing it here
## means neither the mission nor the player needs to know the world is split into two builders.
var interactables: Array[Node3D] = []
var stats := {"omni": 0, "directional": 0, "tris": 0, "nodes": 0, "colliders": 0,
	"trimmed_lights": 0}

## Warehouse statistics, surfaced on the shell so existing callers keep working.
##
## core/selftest.gd reads `level.assets_loaded` and `level.assets_failed`, and core/shot_cam.gd
## reads
## `level.triangles`. Those are the warehouse's numbers and they still mean exactly what they meant
## before; the shell only re-exports them. Rewriting the callers instead would have meant editing
## working tests to fit a refactor, which is backwards.
var assets_loaded: int:
	get:
		return warehouse.assets_loaded if warehouse != null else 0

var assets_failed: Array:
	get:
		return warehouse.assets_failed if warehouse != null else []

var triangles: int:
	get:
		return warehouse.triangles if warehouse != null else 0

## The roller-shutter node the selftest measures to prove the door really animates open.
var curtain: Node3D:
	get:
		return warehouse.curtain if warehouse != null else null


func _ready() -> void:
	_build_city()
	_build_warehouse()
	_build_population()
	_collect_interactables()
	_apply_light_budget()
	_measure()
	print(("WORLD districts=%d buildings=%d omni=%d directional=%d tris=%d nodes=%d "
		+ "colliders=%d trimmed=%d")
		% [city.DISTRICTS.size(), city.stats["buildings"], stats["omni"], stats["directional"],
			stats["tris"], stats["nodes"], stats["colliders"], stats["trimmed_lights"]])


func _build_city() -> void:
	city = City.new()
	city.name = "CinderCity"
	add_child(city)


func _build_warehouse() -> void:
	warehouse = Warehouse.new()
	warehouse.name = "Warehouse"
	warehouse.position = WAREHOUSE_ORIGIN
	add_child(warehouse)


## Trims district omni lights once the whole world is assembled. Emissive lamp heads stay, so the
## streets still read as lit; only the real light nodes are removed.
func _apply_light_budget() -> void:
	var omni := _collect_lights()
	var total := omni.size()
	if total <= TOTAL_LIGHT_BUDGET:
		return
	# Trim from the districts only, never the warehouse. Later districts lose their lights first so
	# the trim is deterministic rather than dependent on tree order.
	var district_lights: Array[Node] = []
	for n in omni:
		if warehouse != null and warehouse.is_ancestor_of(n):
			continue
		district_lights.append(n)
	var excess := total - TOTAL_LIGHT_BUDGET
	for i in range(district_lights.size() - 1, -1, -1):
		if excess <= 0:
			break
		var n := district_lights[i]
		n.get_parent().remove_child(n)
		n.queue_free()
		excess -= 1
		stats["trimmed_lights"] += 1


## Warehouse POIs first, then the district anchors. The warehouse ids are the ones mission_01 acts
## on (phone, rack, door, gate); district anchors carry `district_<name>` ids for future missions.
## Builds the population director first, then the pedestrian view that reads it.
##
## Tells the population system where the player is, so district population follows the player
## its records before anyone reads a body count. The director also needs the city for district
## entrances, which is why this runs after `_build_city()`.
func _build_population() -> void:
	population = Director.new()
	population.name = "Population"
	add_child(population)
	population.attach_city(city)
	_build_npcs()


func _build_npcs() -> void:
	npc_spawner = NpcSpawner.new()
	npc_spawner.name = "Pedestrians"
	npc_spawner.director = population
	add_child(npc_spawner)


## Tells the population system where the player is, so district population follows the camera rather
## than the world origin. main.gd calls this once the player exists.
func set_population_focus(node: Node3D) -> void:
	if population != null:
		population.set_focus(node)


func _collect_interactables() -> void:
	for poi in warehouse.interactables:
		if poi != null:
			interactables.append(poi)
	for poi in city.interactables:
		if poi != null:
			interactables.append(poi)


## Forwarded so mission_01's `level.open_roller_door()` call keeps working unchanged.
func open_roller_door() -> void:
	if warehouse != null and warehouse.has_method("open_roller_door"):
		warehouse.open_roller_door()


func is_door_open() -> bool:
	return warehouse != null and warehouse.has_method("is_door_open") and warehouse.is_door_open()


func _collect_lights() -> Array[Node]:
	var found: Array[Node] = []
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is OmniLight3D:
			found.append(n)
		for c in n.get_children():
			stack.append(c)
	return found


func _measure() -> void:
	var stack: Array[Node] = [self]
	var tris := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stats["nodes"] += 1
		if n is OmniLight3D:
			stats["omni"] += 1
		if n is DirectionalLight3D:
			stats["directional"] += 1
		if n is CollisionShape3D:
			stats["colliders"] += 1
		if n is MeshInstance3D and n.mesh != null:
			tris += n.mesh.get_faces().size() / 3
		for c in n.get_children():
			stack.append(c)
	stats["tris"] = tris


## Where the player wakes up: the warehouse bed, expressed in world space.
func spawn_point() -> Vector3:
	# warehouse-local (-7.0, 0.1, -4.2) is the authored wake position in warehouse.gd's main.gd caller
	return WAREHOUSE_ORIGIN + Vector3(-7.0, 0.1, -4.2)


## Centre of a named district in world space (a label position; often inside a building).
func district_centre(dname: String) -> Vector3:
	return city.district_centre(dname)


## The walkable point where a district is entered from the street.
func district_entrance(dname: String) -> Vector3:
	return city.district_entrance(dname)
