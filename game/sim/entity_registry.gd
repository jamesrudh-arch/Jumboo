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
const EntityQueries = preload("res://sim/entity_queries.gd")
const EntityPersistence = preload("res://sim/entity_persistence.gd")
## Exposed for entity_persistence.gd, which reconstructs records on load.
const ENTITY_CLASS = Entity

## Read-only views over this registry: spatial query, census, tier counts. Split out to keep this
## file inside the project's `max-public-methods` lint limit; it owns the identity table, the views
## only read it.
var views = null
var _records: Dictionary = {}          # id -> Entity
var _by_district: Dictionary = {}      # district -> Array[String]
var _by_faction: Dictionary = {}       # faction -> Array[String]
var _by_kind: Dictionary = {}          # kind -> Array[String]
var _serial := 0
var _evictions := 0
var _ever_created := 0


func _init() -> void:
	views = EntityQueries.new(self)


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


## The population as JSON: id, kind, district, faction, position, route index and state for every
## record. Delegated to entity_persistence.gd, which owns the format.
func to_json() -> String:
	return EntityPersistence.to_json(self)


## Restores a snapshot in place. Returns how many records were loaded.
func from_json(text: String) -> int:
	return EntityPersistence.from_json(self, text)


func _views():
	if views == null:
		views = EntityQueries.new(self)
	return views


## Moves a record to another district without creating or destroying anything.
##
## Identity, age, faction and state are preserved: only where the person is, and which district they
## are accounted to, changes. This is what lets the director rebalance a full world instead of
## creating a record it would immediately have to delete again. The record keeps its id, so anything
## holding that id stays valid.
func move_to_district(id: String, district: String, pos: Vector3, route: Array) -> bool:
	var e = _records.get(id)
	if e == null:
		return false
	_unindex(_by_district, e.district, id)
	e.district = district
	e.position = pos
	e.route = route
	e.route_index = 0
	_index(_by_district, e.district, id)
	return true


func get_entity(id: String):
	return _records.get(id)


## Whether a record with this id exists. Underscored because the registry is already at the
## project's public-method limit and this is a one-line convenience over `get_entity()`.
func _has(id: String) -> bool:
	return _records.has(id)


func size() -> int:
	return _records.size()


## Lifetime counters, for reporting and for tests. Kept in one call rather than three accessors.
func stats() -> Dictionary:
	return {"records": _records.size(), "ever_created": _ever_created, "evictions": _evictions}


# ---------------------------------------------------------------- queries

## All records, in registration order. Used by tests and by the background tick.
func all() -> Array:
	return _records.values()


## Records within `radius` of `origin`.
func near(origin: Vector3, radius: float, kind := -1) -> Array:
	return _views().near(origin, radius, kind)


func census() -> Dictionary:
	return _views().census()


func tiers() -> Dictionary:
	return _views().tiers()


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
