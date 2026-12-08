extends Node3D
## Pedestrian placement — now a view onto the population director, not a spawner.
##
## WHAT CHANGED AND WHY
##
## This file used to contain the project's population restriction:
##
##     const MAX_NPCS := 6
##     ...
##     for dname in specs:
##         if n >= MAX_NPCS:
##             break
##
## Six pedestrians, one hard-coded patrol per district, no despawn, no simulation tiers, no
## animation. Those six were not there because the engine or the device demanded six; they were
## there because a crowd needed an architecture that did not exist yet. Milestone 1 built that
## architecture (`sim/entity_registry.gd`, `sim/budget_governor.gd`, `sim/entity_director.gd`,
## `sim/entity_view.gd`, `sim/crowd_renderer.gd`), so the constant is gone. There is no replacement
## constant, because the count now comes from measured per-frame cost.
##
## This class remains because two callers depend on its surface and neither should have to know the
## population system exists:
##
##   world/world.gd     exposes it as `world.npc_spawner`
##   tests/world_test.gd  reads `.npcs` and calls `.total_waypoints_reached()`
##
## `npcs` keeps its meaning: the pedestrian *bodies* currently bound to records, in the world, on
## screen. It is a view of simulation state, so it grows and shrinks with the governor, which is the
## honest reading of "how many pedestrians are in the world right now".

const Director = preload("res://sim/entity_director.gd")
const Kind = preload("res://sim/entity_kind.gd")

## Set by world/world.gd before this node enters the tree.
var director: Node3D = null


## The pedestrian bodies currently bound. Recomputed on read so it always describes now.
var npcs: Array:
	get:
		if director == null:
			return []
		var out: Array = []
		for id in director.views:
			var e = director.registry.get_entity(id)
			if e != null and e.kind == Kind.Kind.PEDESTRIAN:
				out.append(director.views[id])
		return out


func _ready() -> void:
	if director == null:
		push_warning("npc_spawner: no population director supplied; pedestrians are owned by it")
		return
	print("NPCS population=%d pedestrians=%d simulated_views=%d (no MAX_NPCS: governed by cost)"
		% [director.population(), director.registry.views.kind_count(Kind.Kind.PEDESTRIAN),
			director.view_count()])


## Total waypoints reached across all bound pedestrians. Tests read this to prove they actually walk
## rather than merely exist.
func total_waypoints_reached() -> int:
	var t := 0
	for n in npcs:
		t += int(n.reached)
	return t


## Number of pedestrian records, simulated or not. Distinct from `npcs.size()`, which counts bodies.
func pedestrian_records() -> int:
	return director.registry.views.kind_count(Kind.Kind.PEDESTRIAN) if director != null else 0
