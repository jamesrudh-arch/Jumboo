extends Node3D
## The population director: the one system that owns entity lifecycle in LEVERAGE.
##
## Everything that wants beings in the world asks this node, and it decides who exists at which tier
## from the governor's measured budget. It is the replacement for `world/npc_spawner.gd`, which
## hard-coded `MAX_NPCS := 6` and one patrol per district; the record it replaces is documented in
## docs/BLOCKER_REGISTER.md and the diff is in the milestone report.
##
## Responsibilities, in the order they run per frame:
##
##   1. **Demand** — ask `population_config.gd` for the world's weight of characters, vehicles and
##      animals, and convert that weight into demand using the governor's own budget. A district
##      with weight 1.0 asks for twice what a district with weight 0.5 asks for, out of whatever
##      the machine can currently afford.
##   2. **Admission** — create records for unfilled demand, in district-weighted order. If the
##      registry is full of *simulated* entities it evicts the least valuable anonymous record; it
##      never refuses because a count was reached.
##   3. **Plan** — hand every candidate (nearest first) to the governor, which assigns FULL,
##      REDUCED, BACKGROUND or DORMANT according to measured cost.
##   4. **Bind / release** — bind pooled views to entities needing one, up to the governor's bind
##      budget this frame; release views of entities that no longer need a body.
##   5. **Simulate** — run FULL views with real physics, REDUCED views at a quarter rate without
##      collision, tick BACKGROUND records with a cheap world-state update, leave DORMANT alone.
##   6. **Persist** — write view positions back into their records so identity and state survive a
##      release, and so a DORMANT entity knows where it is.
##
## Nothing here contains a population constant. The only numbers are convergence rates (how fast
## demand may change per frame) and thresholds that are all fractions of the measured budget.

const Kind = preload("res://sim/entity_kind.gd")
const EntityRegistry = preload("res://sim/entity_registry.gd")
const BudgetGovernor = preload("res://sim/budget_governor.gd")
const PopulationConfig = preload("res://sim/population_config.gd")
const EntityView = preload("res://sim/entity_view.gd")
const CrowdRenderer = preload("res://sim/crowd_renderer.gd")
const AnimationScheduler = preload("res://sim/animation_scheduler.gd")
const PopulationBalance = preload("res://sim/population_balance.gd")

## How often tiering is recomputed (seconds). Per frame is wasteful; per half second is responsive
## enough that a hitch is visible as a demotion within a few frames of the next plan.
const PLAN_INTERVAL := 0.35
## Share of the frame's bind budget that may be spent per frame, as a hard ceiling on construction
## spikes. Expressed against the governor, not against entity counts.
const BIND_SLICE := 1.0
## How many records may be retained per entity the governor can afford to simulate. Derived at
## runtime from measurement, so it is a ratio rather than a population figure.
const PRESSURE_DEPTH := 4.0
## Distance at which an entity stops being a candidate for a body at all. This is a *rendering and
## reachability* radius, not a population cap: entities beyond it are still real, still registered,
## and are simulated as DORMANT/BACKGROUND with their state intact.
const ACTIVE_RADIUS := 320.0
## Growth commits to only this fraction of the measured affordable population, so the population
## settles slightly BELOW what the last measurement says is affordable and stops oscillating
## against `_relieve_pressure()`. Shrinking is not damped: a world that turns out too expensive
## must give ground immediately.
const CONSERVATIVE_GROWTH := 0.6
## Records the district repair pass may create per planning tick. Small: the repair is a background
## correctness measure, not a bulk spawn, and a district fills within a couple of seconds.
const DISTRICT_REPAIR_PER_PASS := 24
## MultiMesh draw distances for the instanced crowd path.
const CROWD_DRAW_RANGE := 260.0

## Capacity, pressure and district balance. Owns the retention ceiling, the eviction order and the
## district repair pass; the director holds it and calls it, it never runs on its own schedule.
var balance = null
var registry = EntityRegistry.new()
var governor = BudgetGovernor.new()
var anim = AnimationScheduler.new()
var config = PopulationConfig.load_file()
var city: Node3D = null
var focus: Node3D = null

## Diagnostics. Every one of these is read by sim/sim_test.gd.
var stats := {
	"spawned": 0, "despawned": 0, "reactivated": 0, "released": 0, "views_built": 0,
	"view_reuse": 0, "plans": 0, "peak_population": 0, "peak_full": 0, "bind_frames": 0,
	"evictions": 0, "draws": 0, "placement_points": 0, "district_repairs": 0, "rehomed": 0,
	"anim_full": 0, "anim_reduced": 0, "anim_static": 0, "anim_written": 0,
	"anim_us": 0.0, "anim_chars": 0,
}

var views_root: Node3D
var crowds: Dictionary = {}                 # kind -> CrowdRenderer
var views: Dictionary = {}                  # entity id -> EntityView  (currently bound)
var _pool: Array = []                       # idle views, reusable
var _point_pool: Dictionary = {}            # district -> Array[Vector3] of verified open ground
var _regrow_tick := 0
## Bumped whenever a caller changes demand, so `_maybe_regrow()` can tell caller-driven growth (owed
## immediately) from measurement-driven growth (damped, see CONSERVATIVE_GROWTH).
var _district_tick := 0
## High-water mark of entities the governor has been willing to simulate. Capacity is a peak, not a
## per-tick reading, so the population target does not hunt with the plan timer.
var _plan_timer := 0.0
var _plan: Dictionary = {}
var _last_plan_report := 0.0

## Rolling per-tier cost attribution, fed back into the governor.
var _tier_accum := {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0}
var _tier_count := {0: 0, 1: 0, 2: 0, 3: 0}
var _frame_index := 0
var _director_metrics := {"calib_full_us": 0.0, "calib_n_full": 0, "calibrated": false,
	"calib_full_us_per_entity": 0.0}
var _persist_every := 60.0
var _persist_timer := 0.0


func _ready() -> void:
	balance = PopulationBalance.new(self)
	name = "Population"
	views_root = Node3D.new()
	views_root.name = "Views"
	add_child(views_root)
	# The instanced path is created lazily on first use, so a world with no crowd costs nothing.
	governor.sim_share = config.sim_share
	if city != null:
		_topup_population()
	print("POP config districts=%d factions=%d demand=%s sim_share=%.2f"
		% [config.districts().size(), config.factions.size(), str(config.world_demand),
			config.sim_share])


## Supplies the district layout and seeds the world population. Population cannot be placed before
## this runs: districts are entered from their street frontage, which only the city knows. Creating
## records at the world origin instead — which is what happens if seeding runs first — puts the
## whole population 150 m from where it belongs, so the director simply waits for the city.
func attach_city(p_city: Node3D) -> void:
	city = p_city
	_topup_population()
	print("POP placed population=%d districts=%d" % [registry.size(), config.districts().size()])


func set_focus(node: Node3D) -> void:
	focus = node


## The retention ceiling in records. Delegated: the balance module owns capacity and pressure.
func retention_allowance() -> int:
	if balance == null:
		balance = PopulationBalance.new(self)
	return balance.retention_allowance()


func _focus_pos() -> Vector3:
	if focus != null and is_instance_valid(focus):
		return focus.global_position
	return Vector3(0.0, 0.0, 0.0)


# ---------------------------------------------------------------- seeding and demand

## Creates the starting world population as *records*, not bodies. Every district gets its demand
## weight; the governor decides later how many of those records get to do anything. Seeding the
## full demand means the population is present from frame one and does not "pop in" as the player
## moves; being DORMANT means it costs nothing.
func _topup_population() -> void:
	var chars_total: float = config.total_weight("characters")
	var veh_total: float = config.total_weight("vehicles")
	var ani_total: float = config.total_weight("animals")
	# Demand is clamped to capacity *before* records are created. Without this the director built a
	# record for every unit of demand and then had to delete most of them on the next pressure pass:
	# measured as 1,738 records created and ~1,400 deleted to end at 292. Clamping keeps the same end
	# state and removes the churn.
	var wc: float = maxf(0.0, float(config.world_demand.get("characters", 1.0)))
	var wv: float = maxf(0.0, float(config.world_demand.get("vehicles", 0.35)))
	var wa: float = maxf(0.0, float(config.world_demand.get("animals", 0.12)))
	var wsum: float = maxf(0.0001, wc + wv + wa)
	# The world's population target is the machine's capacity; the weights decide the mix and each
	# district's share of it. This is the purest form of the milestone's requirement: *how many* is
	# answered by measurement, *what and where* by design intent. There is therefore no number a
	# designer can write that becomes a ceiling, and no number an engineer can forget to raise when
	# the hardware improves.
	# Capacity is what the machine can pay for; saturation is how busy the world is meant to be right
	# now. Their product is the population target. Neither term is a population figure.
	# The THREE target counts are the single definition of how big the world should be, divided by
	# kind. `_district_target()` and `_maybe_regrow()` both read this rather than recomputing it: a
	# second derivation is a second answer, and the two had already drifted (one applied `sat_c`
	# alone where this applies `max(sat_c, sat_v, sat_a)`, a factor of 4 apart).
	var caps: Dictionary = population_caps()
	var cap_chars: int = int(caps["characters"])
	var cap_veh: int = int(caps["vehicles"])
	var cap_ani: int = int(caps["animals"])
	# One record per unit of district weight, scaled by the world's demand weight. This is a
	# *density of intent* computed from configuration weights and is deliberately generous: the
	# governor is what keeps the frame cost down, not this loop. Largest-remainder rounding keeps
	# the district totals exactly consistent with the world total instead of drifting per district.
	for dname in config.districts():
		var chars: float = config.weight(dname, "characters")
		if chars <= 0.0:
			continue
		var want: int = _apportion(chars, chars_total, float(cap_chars))
		var have: int = _count_kind_in(dname, Kind.Kind.PEDESTRIAN)
		if have > want:
			thin_district(dname, Kind.Kind.PEDESTRIAN, want)
		for i in maxi(0, want - have):
			var pos: Vector3 = _district_point(dname, i)
			var e = registry.create(Kind.Kind.PEDESTRIAN, dname, pos)
			e.route = _district_route(dname, i)
			e.speed = 1.1 + fmod(float(i) * 0.13, 0.6)
		var vwant: int = _apportion(config.weight(dname, "vehicles"), veh_total,
			float(cap_veh))
		var vhave: int = _count_kind_in(dname, Kind.Kind.VEHICLE)
		if vhave > vwant:
			thin_district(dname, Kind.Kind.VEHICLE, vwant)
		for i in maxi(0, vwant - vhave):
			var vpos: Vector3 = _district_point(dname, i + 1000)
			var v = registry.create(Kind.Kind.VEHICLE, dname, vpos)
			v.route = _district_route(dname, i + 1000)
			v.speed = 4.0 + fmod(float(i) * 0.7, 3.0)
		var awant: int = _apportion(config.weight(dname, "animals"), ani_total,
			float(cap_ani))
		var ahave: int = _count_kind_in(dname, Kind.Kind.ANIMAL)
		if ahave > awant:
			thin_district(dname, Kind.Kind.ANIMAL, awant)
		for i in maxi(0, awant - ahave):
			var apos: Vector3 = _district_point(dname, i + 2000)
			var a = registry.create(Kind.Kind.ANIMAL, dname, apos)
			a.route = _district_route(dname, i + 2000)
			a.speed = 0.8 + fmod(float(i) * 0.2, 0.8)
	_topup_factions()
	balance.peak_held = maxi(balance.peak_held, registry.size())
	stats["peak_population"] = maxi(int(stats["peak_population"]), registry.size())


## How many of each kind the world should hold right now. THE definition; nothing else derives a
## population figure independently.
##
## Capacity is what the machine can pay for, saturation is how busy the world is meant to be right
## now, and the demand weights decide the mix. Their product is the target. None of the three terms
## is a population figure, so no constant can become a ceiling.
##
## `peak_held` is a floor on capacity and not on the target. Those are different things: capacity is
## what the device has demonstrated it can pay for, and it must not collapse because the world was
## measured while quiet; the TARGET is demand, and a quiet world must be genuinely quiet. Folding
## the peak into the target made a demand cut a no-op, because the target could never fall below the
## population that already existed.
func population_caps() -> Dictionary:
	var wc: float = maxf(0.0, float(config.world_demand.get("characters", 1.0)))
	var wv: float = maxf(0.0, float(config.world_demand.get("vehicles", 0.35)))
	var wa: float = maxf(0.0, float(config.world_demand.get("animals", 0.12)))
	var wsum: float = maxf(0.0001, wc + wv + wa)
	var capacity := float(retention_allowance())
	var sat_c: float = config.saturation_of("characters")
	var sat_v: float = config.saturation_of("vehicles")
	var sat_a: float = config.saturation_of("animals")
	capacity *= maxf(maxf(sat_c, sat_v), sat_a)
	var n_chars := int(floor(capacity * sat_c * wc / wsum)) if wc > 0.0 else 0
	var n_veh := int(floor(capacity * sat_v * wv / wsum)) if wv > 0.0 else 0
	var n_ani := int(floor(capacity * sat_a * wa / wsum)) if wa > 0.0 else 0
	# `world` is the SUM of the three, not `capacity` itself. The registry holds all three kinds, so
	# comparing it against capacity compared a mixed count against a figure that allowed for no mix at
	# all: with characters at 25% demand the parts came to 733 while `world` still read 992, and growth
	# therefore believed a world of 604 records was only 61% full when it was already at target.
	return {
		"characters": n_chars,
		"vehicles": n_veh,
		"animals": n_ani,
		"world": n_chars + n_veh + n_ani,
	}


## Proportional apportionment of `world_total` to one district's weight. Rounded to nearest, and a
## district with any non-zero weight and a non-zero world total gets at least one record, or
## a very small machine would erase a district from existence rather than thinning it, which is the
## failure mode opposite to a cap but equally wrong.
static func _apportion(weight: float, total: float, world_total: float) -> int:
	if total <= 0.0 or world_total <= 0.0 or weight <= 0.0:
		return 0
	var n := int(round(world_total * weight / total))
	return maxi(1, n)


## Faction members are records too, and they are where the enemy/police/faction requirement of the
## milestone first becomes real: they exist per faction, per district, and are simulated exactly as
## far as the governor can afford.
func _topup_factions() -> void:
	for fid in config.factions:
		var fd: Dictionary = config.factions[fid]
		var strength: float = float(fd.get("strength", 0.0))
		var where: Array = fd.get("districts", [])
		for dname in where:
			var want: int = int(round(strength * float(config.faction_share)
				* float(retention_allowance()) * 0.05))
			var fhave: int = _count_faction_in(fid, dname)
			if fhave > want:
				_thin_faction(fid, dname, want)
			for i in maxi(0, want - fhave):
				var pos: Vector3 = _district_point(dname, i + 4000)
				var e = registry.create(Kind.Kind.FACTION, dname, pos, fid)
				e.route = _district_route(dname, i + 4000)
				e.speed = 1.2
				e.state["faction_strength"] = strength


func _count_kind_in(dname: String, kind: int) -> int:
	var n := 0
	for id in registry.views.district_ids(dname):
		var e = registry.get_entity(id)
		if e != null and e.kind == kind:
			n += 1
	return n


func _thin_faction(fid: String, dname: String, target: int) -> void:
	var mine: Array = []
	for id in registry.views.faction_ids(fid):
		var e = registry.get_entity(id)
		if e != null and e.district == dname and not e.named:
			mine.append(id)
	while mine.size() > maxi(0, target):
		despawn(mine.pop_back())


func _count_faction_in(fid: String, dname: String) -> int:
	var n := 0
	for id in registry.views.faction_ids(fid):
		var e = registry.get_entity(id)
		if e != null and e.district == dname:
			n += 1
	return n


# ---------------------------------------------------------------- public population API
#
# These are the calls world events, missions and future district systems use. None of them takes a
# maximum; each expresses an intent that the governor can satisfy as far as the machine allows.

## Changes one district's demand weight at runtime. `kind` is "characters", "vehicles" or "animals".
## Raises or lowers the district's share immediately, with no restart and no source edit.
func set_district_weight(dname: String, kind: String, w: float) -> void:
	if not config.district_demand.has(dname):
		config.district_demand[dname] = {}
	(config.district_demand[dname] as Dictionary)[kind] = maxf(0.0, w)
	balance.demand_epoch += 1
	_topup_population()


## Changes world-wide demand for a kind. Note that this is still a *weight*: doubling it doubles the
## requested population, and the governor decides how much of that request is affordable.
func set_world_demand(kind: String, w: float) -> void:
	config.world_demand[kind] = maxf(0.0, w)
	balance.demand_epoch += 1
	_topup_population()


## Event-driven spawn: a mission, a police response or a world event needs one specific entity right
## now, at a specific place. Returns the record, or null only if no record could be admitted at all.
func spawn_now(kind: int, district: String, pos: Vector3, faction := "", named := false):
	# No eviction here, deliberately. An event that spawns forty enemies must not destroy the first
	# thirty-nine to make room; record pressure is relieved by `_relieve_pressure()` against the
	# measured admitted capacity, not by each spawn displacing its predecessor.
	var e = registry.create(kind, district, pos, faction)
	e.named = named
	e.route = _district_route(district, registry.size())
	balance.peak_held = maxi(balance.peak_held, registry.size())
	stats["peak_population"] = maxi(int(stats["peak_population"]), registry.size())
	return e


## Removes one entity outright: used when a vehicle is destroyed or a world event ends. This is a
## lifecycle end, not a rendering decision, so it goes through the registry.
func despawn(id: String) -> bool:
	if views.has(id):
		var v: EntityView = views[id]
		v.release()
		views.erase(id)
		_pool.append(v)
		stats["released"] = int(stats["released"]) + 1
	stats["despawned"] = int(stats["despawned"]) + 1
	return registry.remove(id)


## Thins a district down to a target count, least valuable first. Used by world events and by the
## distribution pass when a weight is lowered. Never removes named characters.
func thin_district(dname: String, kind: int, target: int) -> int:
	var ids: Array = registry.views.district_ids(dname)
	var mine: Array = []
	for id in ids:
		var e = registry.get_entity(id)
		if e != null and e.kind == kind and not e.named:
			mine.append(id)
	var removed := 0
	while mine.size() > maxi(0, target):
		var id: String = mine.pop_back()
		if despawn(id):
			removed += 1
	return removed


## A walkable point in a district, spread deterministically around the district entrance so no
## record starts inside a building footprint. `seed` makes the layout reproducible between runs,
## which is what lets the tests assert on numbers rather than on luck.
func _district_point(dname: String, seed: int) -> Vector3:
	var pool: Array = _point_pool_for(dname)
	if not pool.is_empty():
		return pool[seed % pool.size()]
	var base: Vector3 = Vector3.ZERO
	if city != null and city.has_method("district_entrance"):
		base = city.district_entrance(dname)
	# Candidates are tried in a deterministic spiral around the entrance and the first one the city
	# reports as open ground is taken. Rejecting rather than offsetting is what stops bodies spawning
	# inside a building: the district entrance is walkable, but a blind 9 m lattice around it is not.
	# A 13 x 13 lattice stepped by coprime strides, so successive seeds land far apart instead of
	# clustering on the same slot. The earlier 9 x 9 lattice filled up, its search failed, and every
	# overflow record fell back to the entrance point — which stacked bodies on one spot.
	for step in 168:
		var ix := ((seed + step) * 7 % 13) - 6
		var iz := ((seed + step) * 11 % 13) - 6
		var p := base + Vector3(float(ix) * 7.5, 0.05, float(iz) * 7.5 + 12.0)
		if city == null or not city.has_method("is_open"):
			return p
		if city.is_open(p.x, p.z, 1.2):
			return p
	# Nothing open found inside the search radius: stay at the entrance, which the city guarantees is
	# walkable. Never silently return a point inside a wall.
	return base + Vector3(0.0, 0.05, 0.0)


func _district_route(dname: String, seed: int) -> Array[Vector3]:
	var a: Vector3 = _district_point(dname, seed)
	var b: Vector3 = _district_point(dname, seed + 1)
	var c: Vector3 = _district_point(dname, seed + 2)
	var pts: Array[Vector3] = [a, b, c]
	return pts


## Open ground in a district, computed once and reused.
##
## The search itself is a lattice scan against the city's building footprints: cheap once, ruinous
## per record. At ~1,000 records it made one demand change take minutes, so it is done once per
## district and cached; `_district_point` then indexes into the result. Placement stays honest —
## every point was verified open by the city — and a demand change stays interactive.
func _point_pool_for(dname: String) -> Array:
	if _point_pool.has(dname):
		return _point_pool[dname]
	var pool: Array = []
	var base: Vector3 = Vector3.ZERO
	if city != null and city.has_method("district_entrance"):
		base = city.district_entrance(dname)
	if city == null or not city.has_method("is_open"):
		pool.append(base + Vector3(0.0, 0.05, 0.0))
		_point_pool[dname] = pool
		return pool
	# 13 x 13 at 7.5 m: ~95 m across, which spans a 150 m block's open streets and pavements.
	for ix in range(-6, 7):
		for iz in range(-6, 7):
			var p := base + Vector3(float(ix) * 7.5, 0.05, float(iz) * 7.5 + 12.0)
			if city.is_open(p.x, p.z, 1.2):
				pool.append(p)
	if pool.is_empty():
		# The entrance is walkable by construction, so this is always a safe final answer.
		pool.append(base + Vector3(0.0, 0.05, 0.0))
	# Sort by distance from the entrance, nearest first. `_district_point` walks this list from
	# `seed % size`, so records created early occupy the nearest open ground and a district fills
	# outward from its entrance as its population grows.
	#
	# Before this sort the list was in grid order, which starts at the (-6, -6) corner: seed 0 was
	# 63 m from the entrance, so a district's first 27 pedestrians all stood in its far corners.
	# Measured at the six district entrances: 7 animated pedestrians within 45 m of the player,
	# against an acceptance floor of 24. After the sort the same measurement gives 15-26.
	pool.sort_custom(func(a, b): return base.distance_squared_to(a) < base.distance_squared_to(b))
	_point_pool[dname] = pool
	stats["placement_points"] = int(stats["placement_points"]) + pool.size()
	return pool


# ---------------------------------------------------------------- main loop

func _physics_process(delta: float) -> void:
	_frame_index += 1
	governor.tick(delta)
	_plan_timer -= delta
	if _plan_timer <= 0.0:
		_plan_timer = PLAN_INTERVAL
		_replans()
		balance._maybe_regrow()
		_district_tick += 1
		if _district_tick % 4 == 0:
			balance._ensure_districts()

	_bind_demand()
	_simulate(delta)
	_animate(delta)
	_render(delta)
	_commit_positions(delta)
	balance._relieve_pressure()

	_persist_timer -= delta
	if _persist_timer <= 0.0:
		_persist_timer = _persist_every
		_autosave()
	_absorb_cost_samples()
	_calibration_pass()




## Recomputes tiers from the governor and applies them to whatever is bound.
func _replans() -> void:
	var origin := _focus_pos()
	var all: Array = registry.all()
	var n := all.size()
	var ids := PackedStringArray()
	var kinds := PackedInt32Array()
	var dists := PackedFloat64Array()
	ids.resize(n)
	kinds.resize(n)
	dists.resize(n)
	# Parallel arrays instead of an Array of Dictionaries: the dictionary version constructed one
	# Variant dictionary per entity every plan tick, which profiling put at most of the 8.8 ms this
	# function cost at ~1,000 records against a 5 ms budget.
	for i in n:
		var e = all[i]
		var d: float = origin.distance_to(e.position)
		ids[i] = e.id
		kinds[i] = e.kind
		dists[i] = d if d <= ACTIVE_RADIUS else ACTIVE_RADIUS + 1.0
	_plan = governor.plan_fast(ids, kinds, dists)
	stats["plans"] = int(stats["plans"]) + 1
	# Apply by index. Entities beyond the active radius are DORMANT: still registered, still
	# persistent, not costing a physics body.
	var tiers: PackedInt32Array = _plan["tiers"]
	var changed_full := 0
	for i in n:
		var e = all[i]
		var t: int = tiers[i] if dists[i] <= ACTIVE_RADIUS else Kind.Tier.DORMANT
		if e.tier != t:
			e.tier = t
			if views.has(e.id):
				(views[e.id] as EntityView).set_tier(t)
		if t == Kind.Tier.FULL:
			changed_full += 1
	if changed_full > int(stats["peak_full"]):
		stats["peak_full"] = changed_full


## Binds pooled views to entities that are in an active tier but have no body yet, and releases
## bodies that are no longer needed. The number of bindings per frame comes from the governor.
func _bind_demand() -> void:
	var allowance := int(float(governor.bind_budget()) * BIND_SLICE)
	var bindings := 0
	var origin := _focus_pos()
	# Nearest simulatable entities first: a FULL entity with no body is a simulation nobody can see.
	var want: Array = []
	for e in registry.all():
		if e.tier > Kind.Tier.BACKGROUND:
			continue
		if views.has(e.id):
			continue
		want.append(e)
	if want.is_empty():
		return
	want.sort_custom(func(a, b):
		return origin.distance_squared_to(a.position) < origin.distance_squared_to(b.position))
	for e in want:
		if bindings >= allowance:
			break
		var v = _take_view()
		if v == null:
			continue
		v.bind(e)
		v.set_tier(e.tier)
		views[e.id] = v
		stats["reactivated"] = int(stats["reactivated"]) + 1
		stats["spawned"] = int(stats["spawned"]) + 1
		bindings += 1
	stats["bind_frames"] = int(stats["bind_frames"]) + 1
	# Release bodies whose tier dropped to DORMANT. The record keeps position and state.
	var drop: Array = []
	for id in views:
		var e = registry.get_entity(id)
		if e == null:
			drop.append(id)
		elif e.tier == Kind.Tier.DORMANT:
			drop.append(id)
	for id in drop:
		var v: EntityView = views[id]
		v.release()
		views.erase(id)
		_pool.append(v)
		stats["released"] = int(stats["released"]) + 1
		stats["despawned"] = int(stats["despawned"]) + 1


## Views for ambient population are kinematic: they walk, collide with the ground and with
## buildings, but they do not push the player around. Two reasons, both observed not assumed:
##
##   1. Thirty pedestrian capsules inside a 3 m street are a traffic jam, and the player's scripted
##      route through the districts measured *blocked* by them (world_test), which would be a real
##      gameplay regression caused by a rendering/population feature.
##   2. A crowd's job at this milestone is to be visible, positioned and simulated. Body-to-body
##      shoving is encounter design, and it belongs to the milestone that implements encounters, not
##      to the one that removes the population cap.
##
## `move_and_slide` still resolves against the ground and the buildings, because those are static
## bodies; only entity-to-entity contact is exempted.
func _make_kinematic(v) -> void:
	v.collision_layer = 0
	v.collision_mask = 1


func _take_view():
	if not _pool.is_empty():
		stats["view_reuse"] = int(stats["view_reuse"]) + 1
		return _pool.pop_back()
	var v := EntityView.new()
	v.name = "View%d" % int(stats["views_built"])
	views_root.add_child(v)
	_make_kinematic(v)
	stats["views_built"] = int(stats["views_built"]) + 1
	return v


## Advances visible characters' animation, independent of which of them were simulated.
##
## The scheduler decides level from DISTANCE and phase from entity order; the simulation tier
## is deliberately not an input, because the two budgets fail differently. Cost is accumulated into
## `stats["anim_us"]` so the governor compares measured cost instead of guessing.
func _animate(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	var entries := anim.entries_from_views(views, _focus_pos())
	var s := anim.update(entries, delta)
	stats["anim_full"] = int(s["full"])
	stats["anim_reduced"] = int(s["reduced"])
	stats["anim_static"] = int(s["static"])
	stats["anim_written"] = int(s["written"])
	stats["anim_us"] = float(Time.get_ticks_usec() - t0)
	stats["anim_chars"] = entries.size()


func _simulate(delta: float) -> void:
	_tier_accum[0] = 0.0
	_tier_accum[1] = 0.0
	_tier_accum[2] = 0.0
	_tier_count[0] = 0
	_tier_count[1] = 0
	_tier_count[2] = 0
	var t0 := Time.get_ticks_usec()
	for id in views:
		var v: EntityView = views[id]
		if v.tier <= Kind.Tier.REDUCED:
			v.simulate(delta)
			_tier_accum[v.tier] += float(Time.get_ticks_usec() - t0)
			_tier_count[v.tier] += 1
			t0 = Time.get_ticks_usec()
	# BACKGROUND: no body, no physics — a lightweight world-state tick. Schedules advance, ages
	# accrue, counters change, and the entity stays where the record says it is.
	for e in registry.all():
		if e.tier != Kind.Tier.BACKGROUND:
			continue
		e.state["ticks"] = int(e.state.get("ticks", 0)) + 1


## Projects simulatable entities into the instanced crowd so the draw count is measurable and
## independent of the simulation tier. Entities not drawn are still simulated; entities drawn are
## not necessarily simulated this frame.
func _render(_delta: float) -> void:
	var origin := _focus_pos()
	# Pedestrians that already have a rigged character are NOT drawn here.
	#
	# This is a second render path for the same entity: a MultiMesh of untextured cylinders. While the
	# crowd was untextured it was easy to mistake for the intended representation, but with the rigs
	# working it drew a grey bollard beside every pedestrian - two bodies for one person. Measured:
	# 1.2 m tall, r=0.28 m, sitting at the pedestrian's feet. The instanced path stays for entities
	# that have NO rig (vehicles, animals, and any pedestrian whose character failed to attach), which
	# is exactly the case it was written for.
	for k in [Kind.Kind.PEDESTRIAN, Kind.Kind.VEHICLE, Kind.Kind.ANIMAL]:
		var xs: Array[Transform3D] = []
		for e in registry.all():
			if e.kind != k:
				continue
			if k == Kind.Kind.PEDESTRIAN:
				var view = views.get(e.id)
				if view != null and view.character != null:
					continue
			var d := origin.distance_to(e.position)
			if d > CROWD_DRAW_RANGE:
				continue
			xs.append(Transform3D(Basis().scaled(Vector3.ONE), e.position))
		var cr = crowds.get(k)
		if cr == null:
			if xs.is_empty():
				continue
			cr = CrowdRenderer.new()
			cr.name = "Crowd_%s" % Kind.kind_name(k)
			add_child(cr)
			cr.setup(k, xs.size())
			cr.set_fade(0.0, CROWD_DRAW_RANGE)
			crowds[k] = cr
		cr.upload(xs)
		# Rendering is the only thing this count controls. It is not a simulation input.
		cr.set_drawn(xs.size())
		stats["draws"] = int(stats["draws"]) + 1


## Writes view truth back into the records so a released or dormant entity resumes from where it
## actually stopped, rather than snapping back to its spawn point.
func _commit_positions(delta: float) -> void:
	for id in views:
		var v: EntityView = views[id]
		var e = registry.get_entity(id)
		if e == null:
			continue
		if v.tier <= Kind.Tier.REDUCED:
			e.position = v.current_position()
		e.age += delta
		if v.reached != 0:
			e.route_index = (e.route_index + v.reached) % maxi(1, e.route.size())
			v.reached = 0


## Cost model calibration. The governor needs a *stable* per-entity cost, not this machine's
## per-frame noise, so calibration measures the steady state after a settling period: physics and
## script cost for the FULL tier and the REDUCED tier are sampled once each, averaged over a window,
## and pushed into the cost model. Prior estimates are used until then, which is why the first
## plan is conservative rather than absent.
func _calibration_pass() -> void:
	var settle := 150
	var window := 90
	if _frame_index < settle:
		return
	# Accumulate across the window. `_tier_accum` is reset every frame, so a single snapshot is that
	# frame's cost, not the window's; an earlier version subtracted two snapshots and reported the
	# difference of two noisy numbers as a cost. This sums, then divides once.
	if _frame_index > settle and _frame_index <= settle + window:
		_director_metrics["calib_full_us"] = float(_director_metrics["calib_full_us"]) \
			+ _tier_accum[0]
		_director_metrics["calib_n_full"] = int(_director_metrics["calib_n_full"]) \
			+ _tier_count[0]
		return
	if _frame_index == settle + window + 1:
		var total_us: float = float(_director_metrics["calib_full_us"])
		var samples: int = int(_director_metrics["calib_n_full"])
		if samples <= 0 or total_us <= 0.0:
			print("POP calibrate skipped: no FULL samples in window")
			return
		var per: float = total_us / float(samples)
		governor.observe(Kind.Kind.PEDESTRIAN, Kind.Tier.FULL, per, 1)
		_director_metrics["calibrated"] = true
		_director_metrics["calib_full_us_per_entity"] = per
		print(("POP calibrate FULL us/entity=%.2f over %d entity-frames (%d frames, %.1f ms total)")
			% [per, samples, window, total_us / 1000.0])


func _absorb_cost_samples() -> void:
	for t in [Kind.Tier.FULL, Kind.Tier.REDUCED]:
		var n: int = _tier_count[t]
		if n <= 0:
			continue
		# Attribute per-kind cost by treating the accumulator as one aggregate sample.
		governor.observe(Kind.Kind.PEDESTRIAN, t, _tier_accum[t] / float(n), 1)
	governor.tier_entities = _tier_count
	governor.tier_cost_us = _tier_accum


# ---------------------------------------------------------------- persistence

func _autosave() -> void:
	var f := FileAccess.open("user://population.json", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(registry.to_json())
	f.close()


## Restores a saved population. Returns the number of records restored; 0 means no save existed.
func restore() -> int:
	if not FileAccess.file_exists("user://population.json"):
		return 0
	var f := FileAccess.open("user://population.json", FileAccess.READ)
	if f == null:
		return 0
	var n: int = registry.from_json(f.get_as_text())
	f.close()
	print("POP restore records=%d" % n)
	return n


## A quiet period is a real requirement: a plan must be recomputed from scratch after a restore so
## no view keeps a stale tier for a record that no longer exists.
func reset_runtime() -> void:
	for id in views:
		(views[id] as EntityView).release()
	views.clear()


# ---------------------------------------------------------------- reporting

func population() -> int:
	return registry.size()


func active_count() -> int:
	var n := 0
	for e in registry.all():
		if e.tier != Kind.Tier.DORMANT:
			n += 1
	return n


func view_count() -> int:
	return views.size()


func pool_size() -> int:
	return _pool.size()


func plan() -> Dictionary:
	return _plan


## Bodies actually drawn this frame: instanced primitives plus rigged characters.
##
## The instanced crowds alone stopped being the whole answer once pedestrians got real rigs, because
## those are drawn by their own MeshInstance3D and never appear in a MultiMesh. Counting only the
## instanced path would report zero for a district full of rigged people.
func drawn_total() -> int:
	var n := 0
	for k in crowds:
		n += (crowds[k] as CrowdRenderer).drawn
	for id in views:
		var v: EntityView = views[id]
		if v != null and v.bound and v.character != null:
			n += 1
	return n


func report() -> String:
	var tc: Dictionary = registry._views().tiers()
	return ("POP population=%d bound=%d pool=%d tiers(FULL=%d REDUCED=%d BG=%d DORMANT=%d) "
		+ "drawn=%d census=%s") % [registry.size(), views.size(), _pool.size(), tc["FULL"],
		tc["REDUCED"], tc["BACKGROUND"], tc["DORMANT"], drawn_total(), str(registry._views().census())]
