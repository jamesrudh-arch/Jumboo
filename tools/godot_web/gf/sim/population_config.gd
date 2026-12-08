extends RefCounted
## Population intent, loaded from `game/data/population.cfg`.
##
## This file holds *demand*, never capacity. A district declares how strongly it wants characters,
## vehicles and animals relative to every other district, and a faction declares how present it is.
## There is no maximum anywhere in the format, and the loader actively refuses one.
##
## The distinction matters, because it is exactly the mistake the milestone forbids. If the config
## said "Hearthline gets 6 pedestrians", the ceiling would simply have moved from a constant in
## GDScript into a text file, and the world would still be capped. Instead a district's demand is a
## weight: the population director asks for the world's worth of entities that the governor says the
## machine can currently pay for, and distributes them by weight. Increase the weight, the district
## gets busier. Change nothing, and a faster device still fills it more.
##
## Refused keys: `max`, `maximum`, `limit`, `cap`, `ceiling`, `max_*`. Writing one is a loud
## error at boot rather than a quiet reinstatement of the old restriction.

const FORBIDDEN := ["max", "maximum", "limit", "cap", "ceiling", "max_count", "max_entities",
	"max_peds", "max_npcs", "budget_count"]

## Per-district demand weights. Missing districts default to the mean of the declared ones.
var district_demand := {}
## Faction presence weights: id -> {"strength": float, "districts": Array[String]}.
var factions := {}
## Baseline demand for the whole world, in relative weight units. This is a weight, not a count:
## the director converts it to entity demand proportionally to the governor's budget.
var world_demand := {"characters": 1.0, "vehicles": 0.35, "animals": 0.12}
## The demand weight at which the world is considered *fully busy*. These are reference points for a
## ratio, not counts: demand above a reference cannot produce more than the machine's capacity, and
## demand below it thins the world out proportionally. So "night" can be configured as 0.3 and the
## streets are genuinely quieter, while no value of any weight can raise the population past
## what the device can pay for.
## device can pay for.
var saturation := {"characters": 1.0, "vehicles": 0.35, "animals": 0.12}
var sim_share := 0.30
## Fraction of a district's demand that must be focused (enemies, faction activity) rather than
## ambient. Purely a distribution hint.
var faction_share := 0.30
var path := ""
var refused: Array[String] = []
var loaded := false


static func load_file(p := "res://data/population.cfg"):
	var cfg = new()
	cfg.path = p
	cfg._parse(p)
	return cfg


func _parse(p: String) -> void:
	var f := FileAccess.open(p, FileAccess.READ)
	if f == null:
		push_warning("population: no config at " + p + " — using built-in defaults")
		_defaults()
		return
	var section := ""
	for raw in f.get_as_text().split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with("#") or line.begins_with(";"):
			continue
		if line.begins_with("[") and line.ends_with("]"):
			section = line.substr(1, line.length() - 2).strip_edges()
			continue
		var eq := line.find("=")
		if eq <= 0:
			continue
		var key := line.substr(0, eq).strip_edges()
		var val := line.substr(eq + 1).strip_edges()
		if _is_forbidden(key):
			push_error("population: '%s' is a population limit, which this format does not allow. "
				% key + "Use a demand weight instead — the governor decides how many exist.")
			refused.append(key)
			continue
		_assign(section, key, val)
	loaded = true
	if district_demand.is_empty():
		_defaults()


func _is_forbidden(key: String) -> bool:
	var low := key.to_lower()
	for bad in FORBIDDEN:
		if low == bad or low.begins_with(bad + "_"):
			return true
	return false


func _assign(section: String, key: String, val: String) -> void:
	var parts := section.split(".", false)
	if parts.size() == 2 and parts[0] == "district":
		if not district_demand.has(parts[1]):
			district_demand[parts[1]] = {}
		(district_demand[parts[1]] as Dictionary)[key] = val.to_float()
		return
	if parts.size() == 2 and parts[0] == "faction":
		if not factions.has(parts[1]):
			factions[parts[1]] = {"strength": 0.0, "districts": []}
		var fd: Dictionary = factions[parts[1]]
		if key == "districts":
			var names: Array[String] = []
			for d in val.split(",", false):
				names.append(d.strip_edges())
			fd["districts"] = names
		else:
			fd[key] = val.to_float()
		return
	match key:
		"sim_share":
			sim_share = val.to_float()
		"faction_share":
			faction_share = val.to_float()
		"characters", "vehicles", "animals":
			world_demand[key] = val.to_float()


## Fallback intent should the config be missing. Weights only — never counts.
func _defaults() -> void:
	district_demand = {
		"Hearthline": {"characters": 0.55, "vehicles": 0.20, "animals": 0.04},
		"Glassward": {"characters": 1.00, "vehicles": 0.60, "animals": 0.02},
		"Violet Mile": {"characters": 0.85, "vehicles": 0.50, "animals": 0.02},
		"Foundry Reach": {"characters": 0.60, "vehicles": 0.70, "animals": 0.03},
		"Low Cross": {"characters": 0.75, "vehicles": 0.35, "animals": 0.08},
		"Breakwater": {"characters": 0.45, "vehicles": 0.55, "animals": 0.05},
	}
	factions = {
		"iron_grit": {"strength": 0.6, "districts": ["Low Cross", "Foundry Reach"]},
		"harbour_watch": {"strength": 0.4, "districts": ["Breakwater"]},
	}


## How saturated the world is for one kind, 0..1. 1.0 means "as populated as the hardware allows".
func saturation_of(kind: String) -> float:
	var ref: float = maxf(0.0001, float(saturation.get(kind, 1.0)))
	return clampf(float(world_demand.get(kind, 0.0)) / ref, 0.0, 1.0)


## Relative weight of one kind in one district. Never a count.
func weight(district: String, kind: String) -> float:
	if district_demand.has(district):
		var d: Dictionary = district_demand[district]
		if d.has(kind):
			return maxf(0.0, float(d[kind]))
	return 0.0


func districts() -> Array:
	return district_demand.keys()


func total_weight(kind: String) -> float:
	var t := 0.0
	for d in district_demand:
		t += weight(d, kind)
	return t


## How many of `kind` this district should hold, given how many the world can currently afford.
## Pure proportional distribution — no rounding up to a floor, because a floor would be a minimum
## population and a minimum is a ceiling seen from the other side.
func share_of(district: String, kind: String, world_total: int) -> float:
	var total := total_weight(kind)
	if total <= 0.0:
		return 0.0
	return float(world_total) * weight(district, kind) / total
