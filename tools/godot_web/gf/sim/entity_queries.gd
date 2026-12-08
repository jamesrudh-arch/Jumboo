extends RefCounted
## Read-only views over the entity registry: spatial query, census and tier counts.
##
## Split out of entity_registry.gd because that file was over the project's own
## `max-public-methods` lint limit. These functions have no side effects and no state of their own;
## they read the registry's identity table directly rather than keeping a second copy of it, so
## there is still exactly one truth about who exists.

const Kind = preload("res://sim/entity_kind.gd")

var registry


func _init(p_registry) -> void:
	registry = p_registry


## Id lists and counts per district, kind and faction. These read the registry's index tables,
## which live with the identity table they index.
func district_ids(district: String) -> Array:
	return (registry._by_district.get(district, []) as Array).duplicate()


func kind_ids(kind: int) -> Array:
	return (registry._by_kind.get(str(kind), []) as Array).duplicate()


func faction_ids(faction: String) -> Array:
	return (registry._by_faction.get(faction, []) as Array).duplicate()


func district_count(district: String) -> int:
	return (registry._by_district.get(district, []) as Array).size()


func kind_count(kind: int) -> int:
	return (registry._by_kind.get(str(kind), []) as Array).size()


func faction_count(faction: String) -> int:
	return (registry._by_faction.get(faction, []) as Array).size()


## How many records of ONE kind a district holds.
##
## Needed because a district's population target is expressed in pedestrians, and counting every
## kind against it made a district short of PEOPLE look full of them: Foundry Reach held 76
## pedestrians against a target of 97 but 112 records in total, so the repair pass concluded nothing
## was missing and left the street half empty.
func district_kind_count(district: String, kind: int) -> int:
	var n := 0
	for id in registry._by_district.get(district, []):
		var e = registry._records.get(id)
		if e != null and e.kind == kind:
			n += 1
	return n


## All records, in registration order. Used by tests and by the background tick.
func all() -> Array:
	return registry._records.values()


## Records within `radius` of `origin`, cheapest-tier-first is NOT applied: this is a plain
## geometric query and callers decide what to do with the order.
func near(origin: Vector3, radius: float, kind := -1) -> Array:
	var out: Array = []
	var r2 := radius * radius
	for e in registry._records.values():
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
	for e in registry._records.values():
		if e.spawned:
			out[e.tier_name()] = int(out.get(e.tier_name(), 0)) + 1
	return out
