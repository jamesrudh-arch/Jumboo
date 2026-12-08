extends RefCounted
## Population capacity, pressure and district balance: how many people the world keeps, and where.
##
## Split out of entity_director.gd because that file had reached the project's own 1,000-line limit
## and this section is a self-contained concern: it decides the RETENTION ceiling, decides which
## records give way when the world is over it, decides which district is short of people and puts
## them back. None of it touches views, animation or rendering.
##
## It reaches back into the director for the registry, the governor, the configuration, the spawn
## point cache and the view table, and that is deliberate: those are the director's domain objects
## and duplicating them here would be the worse coupling. What it does NOT do is run on its own
## schedule; the director calls it.

const Kind = preload("res://sim/entity_kind.gd")

var director
## High-water mark of records this world has held. Capacity never falls below it, so a busy world
## that is measured while it is quiet is not reduced to the quiet measurement.
var peak_held := 0
## High-water mark of entities the governor has been willing to simulate. Capacity is a peak, not a
## per-tick reading, so the population target does not hunt with the governor's plan timer.
var peak_admitted := 0
## Bumped whenever a caller changes demand, so growth can tell caller-driven growth (owed at once)
## from measurement-driven growth (damped).
var demand_epoch := 0
var demand_epoch_seen := 0
var _regrow_tick := 0
var _district_tick := 0


func _init(p_director) -> void:
	director = p_director

## Record pressure relief.
##
## Simulation cost is bounded by the governor, but a registry that grows without any limit would
## eventually be a memory problem. The bound here is **derived, not configured**: the number of
## records the world may retain is a multiple of the number of entities the governor can currently
## admit. On a device that admits 40 entities, retention is 4 x 40 records; on one that admits 400,
## 4 x 400. Nothing is a fixed number, so a faster machine can hold a bigger world and a slower
## one holds a smaller world, both without a source change.
##
## The multiple is depth headroom: dormant records are what make the population persistent, so the
## registry keeps several times more than it simulates. Only anonymous records are ever evicted.

## Records the world may retain, derived from what the governor can measure it can afford.
##
## "Admitted" is the count the governor believes it can simulate from the current budget and the
## measured cost per entity. Retention is a multiple of that, because dormant records are what make
## the population persistent and cheap. Nothing here is a constant: change the device, the budget or
## the measured cost, and the allowance moves with it.
## The retention ceiling, in records. See entity_director.retention_allowance() for the contract.
func retention_allowance() -> int:
	var per: float = director.governor.cost_of(Kind.Kind.PEDESTRIAN, Kind.Tier.FULL)
	var projected := int(director.governor.budget_us() / maxf(1.0, per))
	# `_plan["admitted"]` is a per-tick count and is therefore noisy: it changes whenever the governor
	# re-plans, which is every 0.35 s. Taking it into the allowance made the retention figure jitter by
	# hundreds of records between plans, which in turn made the population hunt. The PEAK admitted
	# count is used instead: capacity is a high-water mark of what the governor has demonstrably been
	# willing to simulate, and it does not oscillate.
	peak_admitted = maxi(peak_admitted, int(director._plan.get("admitted", 0)))
	var admitted := maxi(projected, peak_admitted)
	# The high-water mark is part of the RETENTION ceiling, not a separate floor applied somewhere
	# else. It used to be applied by the growth path only, so growth filled towards
	# `max(allowance, peak_held)` while relief deleted back down to `allowance`: measured after a
	# teleport, the registry fell 848 -> 580 while the four districts away from the player dropped to
	# 38-71 pedestrians against targets of 75-124. Repair kept re-creating records that relief kept
	# deleting, and the districts never refilled. One capacity number, used by both directions.
	var ceiling := int(maxf(64.0, float(admitted) * director.PRESSURE_DEPTH))
	return maxi(ceiling, peak_held)


func _relieve_pressure() -> void:
	var allowance := retention_allowance()
	if director.registry.size() <= allowance:
		return
	var origin: Vector3 = director._focus_pos()
	# Pressure is spread ACROSS districts, one record at a time, taking each record from whichever
	# district is furthest over its own target rather than from whichever district happens to be
	# furthest from the player.
	#
	# Evicting purely by distance from the player was a real, visible bug: the player is only ever
	# in one district, so the other five were always at the top of the eviction order and were
	# drained first. Sweeping the six district entrances of the real game, that left a district
	# standing empty over and over - measured THREE successive sweeps with one district at exactly
	# zero bound and zero animated within 45 m, a different district each time, while the registry
	# held 500-800 records. Nothing refilled them, because "the world has enough people" was true.
	#
	# Distance is still the tie-break within a district, so within any one place the player's own
	# neighbours are the last thing to go, which is the property the distance rule was there for.
	var victims: Dictionary = {}
	for e in director.registry.all():
		if e.named:
			continue
		if not victims.has(e.district):
			victims[e.district] = []
		victims[e.district].append(e)
	if victims.is_empty():
		return
	for dname in victims:
		victims[dname].sort_custom(func(a, b):
			if a.tier != b.tier:
				return a.tier > b.tier
			if a.alive != b.alive:
				return not a.alive
			# Tie-break: entities far from the player go before entities near, WITHIN the district.
			return origin.distance_squared_to(a.position) > origin.distance_squared_to(b.position))
	var excess: int = director.registry.size() - allowance
	while excess > 0:
		# The most over-target district gives up one record, then the ranking is recomputed. This is
		# what makes the removal proportional to what each district is supposed to hold instead of
		# proportional to how far away it is.
		var worst := ""
		var worst_ratio := -INF
		for dname in victims:
			var list: Array = victims[dname]
			if list.is_empty():
				continue
			var target: int = maxi(1, _district_target(dname))
			var ratio := float(list.size()) / float(target)
			if ratio > worst_ratio:
				worst_ratio = ratio
				worst = dname
		if worst == "":
			break
		var pool: Array = victims[worst]
		var e = pool.pop_front()
		if director.despawn(e.id):
			excess -= 1


## Lets the population grow once the governor has MEASURED what an entity actually costs.
##
## `_topup_population()` was only ever called at boot and on explicit demand changes, so the world
## was sized exactly once — against the governor's opening prior, which prices a pedestrian at
## 124 us. That prior is deliberately conservative because nothing has been timed yet, but its
## consequence was that the population was fixed by a guess and never revisited: measured cost is
## ~16 us, so the world was running at roughly an eighth of the population it could afford and no
## amount of running would correct it. Measured at the district entrances: 14 pedestrians within
## 45 m of a player who should see at least 24.
##
## The target is `retention_allowance()` scaled by SATURATION, which is exactly the expression
## `_topup_population()` uses for its population target. Using the raw allowance here made
## a deliberately quiet world grow back to its busy size, which is wrong: demand, not measurement,
## decides how busy the world is meant to be, and measurement only decides whether that demand is
## affordable. Saturation is part of demand, so it has to be part of the comparison.
##
## Growth is only attempted with real samples and only when the target has risen by a meaningful
## fraction, so this cannot oscillate against `_relieve_pressure()`.
## Growth is capped at a CONSERVATIVE percentile of everything measured so far, not at the latest
## running average.
##
## The live system oscillated: the population tracks `budget / measured_cost`, the running
## average is computed from the cost of the population it just created, and the two feed each
## other. Measured
## over 1,100 real frames, records swung 644 -> 1,020 -> 704 -> 892 -> 412 while the governor's
## average drifted between them, releasing hundreds of views it then re-bound. `_relieve_pressure()`
## acts on the current average (correct: it must respond when the device gets slower), but growth
## should only ever commit to a figure that the CHEAPEST observed frame supports. That turns the
## feedback loop into a ratchet that opens slowly and closes fast, which is what a frame budget
## should do.
## Ensures every district that is DESIGNATED to hold people actually holds its share of them.
##
## This exists because the population objective was global and the world's districts are not: the
## target compared one registry-wide count against one registry-wide number, so a district could be
## emptied and never refilled as long as the rest of the city was at target. Measured on the real
## game, sweeping the six district entrances in order: standing in Violet Mile with 496 records
## alive, ZERO of them were in Violet Mile. Its records had been taken by the retention sweep while
## the player was elsewhere, and no code path ever put them back, because "the world has enough
## people" was true. The player teleported 158 m into a district that had been quietly deleted.
##
## Three separate mechanisms were each emptying a district and are each answered here:
##
##   1. `retention_allowance()` is pumped up by the recent peak population, so a demand change on a
##      busy world raised the target, created hundreds of records, then the allowance fell back and
##      `_relieve_pressure()` deleted from the far districts first — always the districts the player
##      is not standing in. The per-district target can therefore exceed the world target; that is
##      not an inconsistency, it is what keeps the other five districts inhabited.
##   2. `_apportion()` gives 1 record to any district with any weight, and a district whose open
##      ground is exhausted can end up with zero.
##   3. Spawning only ever happens inside a district's entrance pool, so a district that fell to
##      zero came back only if something noticed.
##
## The fix is generation, not spawn-on-arrival: the player sees a district that has been populated
## all along. It runs on its own, slower cadence because it is a correctness repair and not a
## performance response, and it is one record at a time from the cheapest end so it cannot recreate
## the churn this file spent so long removing.
func _ensure_districts() -> void:
	var repaired := 0
	for dname in director.config.districts():
		if repaired >= director.DISTRICT_REPAIR_PER_PASS:
			break
		var want: int = _district_target(dname)
		if want <= 0:
			continue
		var cap: int = director.DISTRICT_REPAIR_PER_PASS
		while director.registry.views.district_kind_count(dname, Kind.Kind.PEDESTRIAN) < want \
				and repaired < cap:
			var have: int = director.registry.views.district_kind_count(dname, Kind.Kind.PEDESTRIAN)
			var seed_i: int = director.registry.size() + have
			if director.registry.size() < peak_held:
				var pos: Vector3 = director._district_point(dname, seed_i)
				var e = director.registry.create(Kind.Kind.PEDESTRIAN, dname, pos)
				e.route = director._district_route(dname, seed_i)
				e.speed = 1.1 + fmod(float(seed_i) * 0.13, 0.6)
				repaired += 1
			elif not _rehome_into(dname, seed_i):
				# The world is at its high-water mark and no record can be moved: stop rather than
				# spinning on a district that currently cannot be helped.
				break
			else:
				repaired += 1
	if repaired > 0:
		director.stats["district_repairs"] = int(director.stats["district_repairs"]) + repaired


## Moves an unbound record from the most over-target district into `dname`.
##
## Used when the world is already holding as many records as it has ever held. Creating another
## record there would only hand `_relieve_pressure()` something to delete on the same frame, which
## is exactly the create-and-delete churn that took a long time to remove from this file. Moving a
## record keeps the record count constant while fixing the distribution, and it is honest at the
## level the milestone cares about: a dormant pedestrian has a persistent identity, not a fixed
## home. Only records with no bound body are eligible, so nothing visible ever teleports.
func _rehome_into(dname: String, seed_i: int) -> bool:
	var donor := ""
	var donor_ratio := 1.0
	for other in director.config.districts():
		if other == dname:
			continue
		var target: int = maxi(1, _district_target(other))
		var have: int = director.registry.views.district_kind_count(other, Kind.Kind.PEDESTRIAN)
		var ratio := float(have) / float(target)
		if ratio > donor_ratio:
			donor_ratio = ratio
			donor = other
	if donor == "":
		return false
	for id in director.registry.views.district_ids(donor):
		if director.views.has(id):
			continue
		var e = director.registry.get_entity(id)
		if e == null or e.named:
			continue
		director.registry.move_to_district(id, dname, director._district_point(dname, seed_i),
			director._district_route(dname, seed_i))
		director.stats["rehomed"] = int(director.stats["rehomed"]) + 1
		return true
	return false


## How many pedestrians this district is currently supposed to hold.
##
## Reads `director.population_caps()` - the one definition of the world's size - and apportions it by
## district weight. This function has no arithmetic of its own beyond that apportionment, because the
## first version did: it recomputed capacity with `sat_c` alone where `_topup_population()` used
## `max(sat_c, sat_v, sat_a)`, and the two answers differed by a factor of four. Shares are taken
## from the population the world SHOULD hold, not from the current count, because the current count
## is the thing being repaired.
func _district_target(dname: String) -> int:
	var chars_total: float = director.config.total_weight("characters")
	var w: float = director.config.weight(dname, "characters")
	if w <= 0.0 or chars_total <= 0.0:
		return 0
	var cap_chars: int = int(director.population_caps()["characters"])
	return maxi(1, director._apportion(w, chars_total, float(cap_chars)))


## Lets the population grow once the governor has MEASURED what an entity actually costs.
##
## `_topup_population()` was only ever called at boot and on explicit demand changes, so the world
## was sized exactly once, against the governor's opening prior, which prices a pedestrian at
## 124 us. That prior is deliberately conservative because nothing has been timed yet, but its
## consequence was that the population was fixed by a guess and never revisited: measured cost is
## ~16 us, so the world was running at roughly an eighth of the population it could afford and no
## amount of running would correct it. Measured at the district entrances: 14 pedestrians within
## 45 m of a player who should see at least 24.
##
## The target is `retention_allowance()` scaled by SATURATION, which is exactly the expression
## `_topup_population()` uses for its population target. Using the raw retention allowance here made
## a deliberately quiet world grow back to its busy size, which is wrong: demand, not measurement,
## decides how busy the world is meant to be, and measurement only decides whether that demand is
## affordable. Saturation is part of demand, so it has to be part of the comparison.
func _maybe_regrow() -> void:
	if director.governor.samples() <= 0:
		return
	# Cadence: consider growth every 8 planning passes (~2.8 s at 0.35 s per plan), not every pass.
	# A scheduling interval, not a limit. It is deliberately short because a player who walks into a
	# district must see a crowd promptly, and it is not 1 because evaluating growth every pass is
	# what made the population oscillate.
	_regrow_tick += 1
	if _regrow_tick % 8 != 0:
		return
	# Growth is measured against the WORLD'S OWN TARGET, not against a saturation-scaled capacity.
	# The difference is not cosmetic: capacity is floored at `peak_held`, so comparing the whole
	# registry to `capacity * saturation` meant a world that had ever been busy could never be
	# considered full enough, and a demand cut was undone within a couple of seconds. Measured with
	# the old expression: at 25% demand every district held ~27x its target (83 records against a
	# target of 3) and the quiet world was never quiet.
	var target := int(float(director.population_caps()["world"]) * director.CONSERVATIVE_GROWTH)
	var have: int = director.registry.size()
	# Rising demand must be honoured AT ONCE; it is the caller's intent and the world is allowed to
	# grow into it. Only MEASUREMENT-driven growth is damped, because that is the path that feeds
	# back on itself. Without this split, a world quietened by demand and then made busy again grew
	# back only as fast as the damped ratchet, and the scale bench - which asks for the crowd back on
	# the frame after it measures the quiet world - measured 78% of its previous population against
	# the 80% it requires.
	if demand_epoch != demand_epoch_seen:
		demand_epoch_seen = demand_epoch
		# Measured capacity decides how much is affordable; it does not cap what the caller is
		# allowed to ask for, and it must not shrink the world on a demand change. Re-asking for a
		# busy world therefore restores it rather than returning a reduced share of it.
		_restore_population()
		return
	# Measurement-driven growth is damped: it settles below what the last measurement says is
	# affordable, so it cannot fight `_relieve_pressure()`. Not damping it produced a live
	# oscillation of 644 -> 1,020 -> 704 -> 892 records with hundreds of views released and rebound.
	if target <= int(float(have) * 1.15):
		return
	director._topup_population()


## Rebuilds the population for the current demand WITHOUT letting the live measurement shrink it.
##
## On a demand change the question is "how much of this request is affordable", and the answer must
## not depend on how busy the world is at this instant: the measured cost right now is the cost of
## the population being replaced. Using it made a busy world's re-request return less than the same
## request had produced before (measured: 78% of the earlier figure against a requirement of 80%,
## purely because the measurement taken while quiet differed). Capacity is therefore taken as at
## least what the world has already been able to hold.
func _restore_population() -> void:
	peak_held = maxi(peak_held, director.registry.size())
	director._topup_population()
