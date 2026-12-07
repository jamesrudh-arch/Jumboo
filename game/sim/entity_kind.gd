extends RefCounted
## Entity taxonomy and simulation tiers for the LEVERAGE world simulation.
##
## Two enums live here and nowhere else, because the whole population architecture depends on them
## meaning exactly one thing:
##
##   Kind  — what a thing IS. Pedestrian, enemy, faction member, animal, vehicle, future types.
##   Tier  — how much of the world's per-frame budget that thing is currently being given.
##
## The distinction between Kind and Tier is the central design decision of Milestone 1. A kind is
## permanent and does not carry a limit; a tier is a runtime resource allocation that changes every
## time the governor rebalances. No mapping from Kind to a maximum count exists anywhere in this
## project, deliberately: an entity kind is not a budget.

enum Kind {
	PEDESTRIAN,
	ENEMY,
	FACTION,
	ANIMAL,
	VEHICLE,
	OTHER,
}

## Simulation tiers, ordered by descending cost. The integer value is the tier's rank, so
## `a.tier > b.tier` means "a is cheaper than b", which is what the governor's comparisons need.
##
##   FULL        complete behaviour: navigation, decision making, animation, interaction, combat.
##   REDUCED     simplified movement and decisions; no per-frame animation, no navigation queries.
##   BACKGROUND  world-state tick only (timers, schedule advances, state counters). No motion.
##   DORMANT     persistent state only. Nothing is simulated; identity and state survive.
enum Tier {
	FULL,
	REDUCED,
	BACKGROUND,
	DORMANT,
}

const TIER_NAMES := ["FULL", "REDUCED", "BACKGROUND", "DORMANT"]
const KIND_NAMES := ["pedestrian", "enemy", "faction", "animal", "vehicle", "other"]


static func tier_name(t: int) -> String:
	return TIER_NAMES[clampi(t, 0, TIER_NAMES.size() - 1)]


static func kind_name(k: int) -> String:
	return KIND_NAMES[clampi(k, 0, KIND_NAMES.size() - 1)]


## Parses a tier from configuration text. Returns -1 for anything unrecognised so a typo in
## config cannot silently become FULL.
static func tier_from_name(s: String) -> int:
	var up := s.to_upper().strip_edges()
	return TIER_NAMES.find(up)


static func kind_from_name(s: String) -> int:
	var low := s.to_lower().strip_edges()
	return KIND_NAMES.find(low)
