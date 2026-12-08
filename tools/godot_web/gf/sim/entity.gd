extends RefCounted
## One persistent world entity.
##
## The record is the entity's identity. It outlives its view: a pedestrian whose body has been
## released to the pool, or whose tier is DORMANT, still has a record with its position, route,
## faction and counters. That is what makes "spawn, despawn, reactivate" a lifecycle rather than a
## copy, and it is the mechanism behind the milestone's persistence requirement.
##
## Records are created by `entity_registry.gd` and registered under a stable id string. Nothing
## outside the registry constructs one.

const Kind = preload("res://sim/entity_kind.gd")

var id: String = ""
var kind: int = Kind.Kind.PEDESTRIAN
## Owning faction id, or "" for unaffiliated. The registry indexes by faction so faction-wide
## queries (police response, gang sweeps, territory shifts) do not walk the whole population.
var faction: String = ""
## Named characters are never evicted from the registry. Anonymous population is. This is the
## persistent-character hook the canon requires for its ten named roles.
var named: bool = false

## District the entity calls home. Population distribution is computed per district from these.
var district: String = ""
## World-space position. Authoritative even while DORMANT: a background tick may move it, and a
## reactivated view must resume from here rather than from wherever the body was left.
var position: Vector3 = Vector3.ZERO
var facing: Vector3 = Vector3.BACK
## Patrol route in world space, as authored. Empty for entities that steer freely.
var route: Array[Vector3] = []
var route_index: int = 0
var speed: float = 1.4

## Gameplay state. Free-form so a future combat/heath/schedule system can store its own fields
## without this file — which must stay kind-agnostic — growing a field per feature.
var state: Dictionary = {}
var alive: bool = true
## Seconds the record has existed. Deterministic and testable.
var age: float = 0.0
## Set by the registry when the record enters/leaves the simulated set. Views read it; it is not
## authoritative for tier decisions, the governor is.
var tier: int = Kind.Tier.DORMANT
## True while a view (body/pooled instance) is bound to this record.
var spawned: bool = false
## Number of times a view has been bound to this record. Proves reactivation in tests.
var activations: int = 0


static func make(p_id: String, p_kind: int, p_district: String, p_pos: Vector3) -> RefCounted:
	var e = load("res://sim/entity.gd").new()
	e.id = p_id
	e.kind = p_kind
	e.district = p_district
	e.position = p_pos
	return e


func tier_name() -> String:
	return Kind.tier_name(tier)


func kind_name() -> String:
	return Kind.kind_name(kind)


## Snapshot for persistence. Vectors and arrays are converted to plain JSON-safe values by the
## caller-facing serializer in entity_registry.gd, which owns the format.
func snapshot() -> Dictionary:
	return {
		"id": id,
		"kind": kind,
		"faction": faction,
		"named": named,
		"district": district,
		"position": position,
		"facing": facing,
		"route": route,
		"route_index": route_index,
		"speed": speed,
		"state": state.duplicate(true),
		"alive": alive,
		"age": age,
		"activations": activations,
	}


func restore(d: Dictionary) -> void:
	id = String(d.get("id", id))
	kind = int(d.get("kind", kind))
	faction = String(d.get("faction", faction))
	named = bool(d.get("named", named))
	district = String(d.get("district", district))
	if d.has("position"):
		position = d["position"]
	if d.has("facing"):
		facing = d["facing"]
	route.clear()
	for p in d.get("route", []):
		route.append(p)
	route_index = int(d.get("route_index", 0))
	speed = float(d.get("speed", speed))
	if d.has("state") and d["state"] is Dictionary:
		state = (d["state"] as Dictionary).duplicate(true)
	alive = bool(d.get("alive", true))
	age = float(d.get("age", 0.0))
	activations = int(d.get("activations", 0))
