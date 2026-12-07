extends RefCounted
## The entity registry: persistent identity for the entire world population.
##
## This is the answer to "no arbitrary population ceiling". The registry does not have a capacity,
## a maximum, or a configured limit. It grows until the world's *own* admission policy — which is
## driven by measured frame cost, not by a constant — decides there is no room. An entity that
## cannot be admitted is not rejected forever: the population model asks again later, and the
## registry evicts the least valuable anonymous record to make room.
##
## What "valuable" means is explicit and testable (`_evict_victim`):
##   1. named characters are never evicted,
##   2. the dead are evicted before the living,
##   3. the cheapest tier is evicted first (DORMANT, then BACKGROUND, then REDUCED, then FULL),
##   4. within a tier, the entity farthest from the focus point goes first (age breaks ties).
##
## Records are keyed by a stable string id. The id survives despawn, tier changes and a save/load
## round trip, which is what the milestone's "entity persistence is verified" requirement means.

const Entity = preload("res://sim/entity.gd")
const Kind = preload("res://sim/entity_kind.gd")

var _records: Dictionary = {}          # id -> Entity
var _by_district: Dictionary = {}      # district -> Array[String]
var _by_faction: Dictionary = {}       # faction -> Array[String]
var _by_kind: Dictionary = {}          # kind -> Array[String]
var _serial := 0
var _evictions := 0
var _ever_created := 0


# ---------------------------------------------------------------- identity

## Allocates a unique, readable, stable id: `ped-Hearthline-0007`.
func next_id(kind: int, district: String) -> String:
	_serial += 1
	var slug := district.replace(" ", "") if district != "" else "world"
	return "%s-%s-%04d" % [Kind.kind_name(kind).substr(0, 3), slug, _serial]


func create(kind: int, district: String, pos: Vector3, faction := "") -> RefCounted:
	var e = Entity.make(next_id(kind, district), kind, district, pos)
	e.faction = faction
	_register(e)
	return e


func _register(e) -> void:
	_records[e.id] = e
	_index(_by_district, e.district, e.id)
	_index(_by_kind, str(e.kind), e.id)
	if e.faction != "":
		_index(_by_faction, e.faction, e.id)
	_ever_created += 1


static func _index(table: Dictionary, key: String, id: String) -> void:
	if not table.has(key):
		table[key] = []
	(table[key] as Array).append(id)


static func _unindex(table: Dictionary, key: String, id: String) -> void:
	if not table.has(key):
		return
	(table[key] as Array).erase(id)
	if (table[key] as Array).is_empty():
		table.erase(key)


func remove(id: String) -> bool:
	if not _records.has(id):
		return false
	var e = _records[id]
	_unindex(_by_district, e.district, id)
	_unindex(_by_kind, str(e.kind), id)
	if e.faction != "":
		_unindex(_by_faction, e.faction, id)
	_records.erase(id)
	return true


func get_entity(id: String):
	return _records.get(id)


func has(id: String) -> bool:
	return _records.has(id)


func size() -> int:
	return _records.size()


## Lifetime counters, for reporting and for tests. Kept in one call rather than three accessors.
func stats() -> Dictionary:
	return {"records": _records.size(), "ever_created": _ever_created, "evictions": _evictions}


# ---------------------------------------------------------------- queries

func district_ids(district: String) -> Array:
	return (_by_district.get(district, []) as Array).duplicate()


func kind_ids(kind: int) -> Array:
	return (_by_kind.get(str(kind), []) as Array).duplicate()


func faction_ids(faction: String) -> Array:
	return (_by_faction.get(faction, []) as Array).duplicate()


func district_count(district: String) -> int:
	return (_by_district.get(district, []) as Array).size()


func kind_count(kind: int) -> int:
	return (_by_kind.get(str(kind), []) as Array).size()


func faction_count(faction: String) -> int:
	return (_by_faction.get(faction, []) as Array).size()


## All records, in registration order. Used by tests and by the background tick.
func all() -> Array:
	return _records.values()


## Records within `radius` of `origin`, cheapest-tier-first is NOT applied: this is a plain
## geometric query and callers decide what to do with the order.
func near(origin: Vector3, radius: float, kind := -1) -> Array:
	var out: Array = []
	var r2 := radius * radius
	for e in _records.values():
		if kind >= 0 and e.kind != kind:
			continue
		if origin.distance_squared_to(e.position) <= r2:
			out.append(e)
	return out


## Deterministic per-kind census, used by the governor's reporting and by tests.
func census() -> Dictionary:
	var out: Dictionary = {}
	for k in Kind.KIND_NAMES.size():
		var n: int = kind_count(k)
		if n > 0:
			out[Kind.kind_name(k)] = n
	return out


func tiers() -> Dictionary:
	var out := {"FULL": 0, "REDUCED": 0, "BACKGROUND": 0, "DORMANT": 0}
	for e in _records.values():
		if e.spawned:
			out[e.tier_name()] = int(out.get(e.tier_name(), 0)) + 1
	return out


# ---------------------------------------------------------------- admission and eviction

## Makes room for one more entity of `kind` if the registry is asked to. There is no hard maximum:
## the only reason to refuse is that every existing record of this kind is protected (named, alive,
## and already simulated). In that case the caller's demand simply waits for the next frame, which
## is how a population scales with the machine instead of with a constant.
func make_room(kind: int, focus: Vector3) -> bool:
	var victim = _evict_victim(kind, focus)
	if victim == null:
		return false
	remove(victim.id)
	_evictions += 1
	return true


## Chooses which anonymous record of `kind` yields. Returns null when nothing may be evicted.
##
## Named records are excluded outright: a named character is not population, it is a character.
## Dead records go before living ones. Cheaper tiers go before expensive ones. Distance from the
## focus breaks the remaining ties, so eviction never removes something the player is standing next
## to in preference to something across the city.
func _evict_victim(kind: int, focus: Vector3):
	var best = null
	var best_score := -INF
	for id in _by_kind.get(str(kind), []):
		var e = _records[id]
		if e.named:
			continue
		var score := float(e.tier) * 1_000_000.0
		if not e.alive:
			score += 10_000_000.0
		score += e.position.distance_to(focus)
		if score > best_score:
			best_score = score
			best = e
	return best


# ---------------------------------------------------------------- persistence

## Serialises the whole registry. Vector3/Vector2 are converted explicitly because JSON has no
## vector types; the format is stable and is restored by `from_json`.
func to_json() -> String:
	var rows: Array = []
	for e in _records.values():
		var d: Dictionary = e.snapshot()
		d["position"] = _v3(e.position)
		d["facing"] = _v3(e.facing)
		d["route"] = _route_json(e.route)
		rows.append(d)
	return JSON.stringify({"version": 1, "serial": _serial, "entities": rows})


func from_json(text: String) -> int:
	var parsed = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("entity_registry: snapshot is not a JSON object")
		return 0
	_records.clear()
	_by_district.clear()
	_by_faction.clear()
	_by_kind.clear()
	_serial = int((parsed as Dictionary).get("serial", 0))
	for row in (parsed as Dictionary).get("entities", []):
		var e = Entity.make(String(row.get("id", "?")), int(row.get("kind", 0)),
			String(row.get("district", "")), _from_v3(row.get("position", null)))
		var d: Dictionary = row.duplicate(true)
		d["position"] = _from_v3(row.get("position", null))
		d["facing"] = _from_v3(row.get("facing", null))
		var route: Array = []
		for p in row.get("route", []):
			route.append(_from_v3(p))
		d["route"] = route
		e.restore(d)
		_register(e)
		_ever_created -= 1  # restoring is not a creation
	return _records.size()


static func _v3(v: Vector3) -> Dictionary:
	return {"x": v.x, "y": v.y, "z": v.z}


static func _from_v3(d) -> Vector3:
	if d == null or not (d is Dictionary):
		return Vector3.ZERO
	return Vector3(float(d.get("x", 0.0)), float(d.get("y", 0.0)), float(d.get("z", 0.0)))


static func _route_json(route: Array[Vector3]) -> Array:
	var out: Array = []
	for p in route:
		out.append(_v3(p))
	return out
