extends RefCounted
## Snapshot and restore of the entity registry: the persistent population as JSON.
##
## Split out of entity_registry.gd because that file was over the project's own
## `max-public-methods` lint limit, and this is a self-contained concern at its boundary: it writes
## every record's state down and reads it back, and does nothing else. The registry passed in is the
## one being written, so there is still a single truth about who exists.
##
## Identity is what survives: id, kind, district, faction, name, position, route index and state.
## A snapshot taken before a save and restored after a load must describe the same population, which
## is what the milestone's "persistent identity" requirement means.


static func to_json(registry) -> String:
	var rows: Array = []
	for e in registry._records.values():
		var d: Dictionary = e.snapshot()
		d["position"] = _v3(e.position)
		d["facing"] = _v3(e.facing)
		d["route"] = _route_json(e.route)
		rows.append(d)
	return JSON.stringify({"version": 1, "serial": registry._serial, "entities": rows})


static func from_json(registry, text: String) -> int:
	var parsed = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("entity_registry: snapshot is not a JSON object")
		return 0
	registry._records.clear()
	registry._by_district.clear()
	registry._by_faction.clear()
	registry._by_kind.clear()
	registry._serial = int((parsed as Dictionary).get("serial", 0))
	for row in (parsed as Dictionary).get("entities", []):
		var e = registry.ENTITY_CLASS.make(String(row.get("id", "?")), int(row.get("kind", 0)),
			String(row.get("district", "")), _from_v3(row.get("position", null)))
		var d: Dictionary = row.duplicate(true)
		d["position"] = _from_v3(row.get("position", null))
		d["facing"] = _from_v3(row.get("facing", null))
		var route: Array = []
		for p in row.get("route", []):
			route.append(_from_v3(p))
		d["route"] = route
		e.restore(d)
		registry._register(e)
		registry._ever_created -= 1  # restoring is not a creation
	return registry._records.size()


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
