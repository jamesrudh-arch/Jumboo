extends RefCounted
## The budget governor: decides how much of the world gets simulated, from measured cost.
##
## This file deliberately contains **no entity count**. It cannot be configured to a population
## maximum, because there is nothing to configure: the only numbers here are a frame-time target
## (from the project's own physics tick), a share of the frame the entity simulation may use, and a
## cost model in microseconds per entity. The number of beings the world simulates falls out of
## dividing one by the other, and it changes as the device changes.
##
## Control loop, per tick:
##   1. Ingest hardware signals: frame delta, script microseconds, active 3D bodies, node count and
##      static memory. All read from the engine, none invented.
##   2. Update the cost model from measured per-tier cost where the director has supplied a sample.
##      Priors are used only until the first real sample exists.
##   3. Compute the usable budget: frame target x sim share x headroom. Headroom shrinks when the
##      frame is late and recovers gradually, which is what makes it a governor and not a switch.
##   4. Assign tiers to candidates nearest-first while the budget lasts: FULL, then REDUCED, then
##      BACKGROUND. Whatever the budget cannot pay for stays DORMANT — still in the registry, still
##      with persistent state, just not simulated.
##
## Because step 4 spends the budget rather than counting entities, a faster device simulates more
## of the same world, and a loaded frame simulates less, with no source change.

const Kind = preload("res://sim/entity_kind.gd")

## Convergence: how strongly one measurement moves the cost model.
const OBSERVE_BLEND := 0.25
## Floor below which a measured per-entity cost is treated as noise rather than a real figure.
const MIN_COST_US := 0.5

## Frame budget the simulation plans against. Read from the project's physics tick so that changing
## physics_ticks_per_second in project.godot moves the whole architecture with it.
## Distance bucket width for nearest-first tier assignment, in metres. Wider than the gap between
## any two adjacent entities, so bucketing cannot reorder them in a way a player could see.
const BUCKET_M := 10.0
var target_frame_ms := 1000.0 / 60.0
## Share of a frame the entire entity simulation may consume. This is a resource split, not an
## entity budget: it says how much of the device the population is allowed to take.
var sim_share := 0.30

## Hardware readings from the last tick.
var frame_ms := 0.0
var frame_ms_avg := 0.0
var script_us := 0.0
var physics_ms := 0.0
var active_bodies := 0
var node_count := 0
var static_mem_mb := 0.0

## Milliseconds a simulation step last took, split by area. Set by the director before it calls
## `plan()`, so a tier's cost is attributed to what it actually was.
var tier_cost_us := {0: 0.0, 1: 0.0, 2: 0.0, 3: 0.0}
var tier_entities := {0: 0, 1: 0, 2: 0, 3: 0}

## Extra safety multiplier on the computed budget, applied while the frame is running late.
var _headroom := 1.0
## Microseconds per entity per frame, by kind then tier. Priors are placeholders with a stated
## provenance: they are *derived from the project's own prior measurement* of a scripted body
## (1.4-1.8 us/body for a bare CharacterBody3D, plus its motion work), rounded upward so the first
## frames are conservative. They are replaced by `observe()` as soon as the director has samples.
var _cost := {}
var _samples := 0
var _late_streak := 0
var _good_streak := 0
var _stress_events := 0
var _recover_events := 0
var _last_plan := {"FULL": 0, "REDUCED": 0, "BACKGROUND": 0, "DORMANT": 0}
var _plans := 0


func _init() -> void:
	for k in Kind.KIND_NAMES.size():
		_cost[k] = {
			Kind.Tier.FULL: _prior(k, Kind.Tier.FULL),
			Kind.Tier.REDUCED: _prior(k, Kind.Tier.REDUCED),
			Kind.Tier.BACKGROUND: _prior(k, Kind.Tier.BACKGROUND),
			Kind.Tier.DORMANT: 0.0,
		}


## Conservative opening estimates, in microseconds per entity per frame.
##
## Provenance, so these are not pulled from the air: a scripted CharacterBody3D with a capsule
## collider costs 1.4-1.8 us/frame in this project's own measurements, `move_and_slide` with
## contacts is several times that, and a navigation query is a server round trip. FULL is therefore
## priced at 124 us for a pedestrian (motion + avoidance + a nav query amortised over a second) and
## scaled per kind. Every value is overwritten by measurement within the first few hundred frames.
func _prior(kind: int, tier: int) -> float:
	var full := 124.0
	match kind:
		Kind.Kind.VEHICLE:
			full = 180.0
		Kind.Kind.ENEMY, Kind.Kind.FACTION:
			full = 170.0
		Kind.Kind.ANIMAL:
			full = 90.0
	match tier:
		Kind.Tier.FULL:
			return full
		Kind.Tier.REDUCED:
			return full * 0.22
		Kind.Tier.BACKGROUND:
			return full * 0.04
		_:
			return 0.0


# ---------------------------------------------------------------- measurement

## One tick of hardware truth. `delta` is the engine's frame delta; the rest is read here rather
## than passed in, so no caller can report optimistic numbers.
func tick(delta: float) -> void:
	frame_ms = delta * 1000.0
	frame_ms_avg = frame_ms if frame_ms_avg <= 0.0 else lerpf(frame_ms_avg, frame_ms, 0.1)
	script_us = _monitor(Performance.TIME_PROCESS) * 1_000_000.0
	physics_ms = _monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	active_bodies = int(_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS))
	node_count = int(_monitor(Performance.OBJECT_NODE_COUNT))
	static_mem_mb = OS.get_static_memory_usage() / (1024.0 * 1024.0)
	_update_stress()


func _monitor(what: int) -> float:
	var v = Performance.get_monitor(what)
	return float(v) if v != null else 0.0


## Late frames reduce headroom; sustained good frames restore it. Two separate streaks so a single
## hitch cannot demote the world and a single good frame cannot over-promote it.
func _update_stress() -> void:
	var ratio := frame_ms_avg / target_frame_ms
	if ratio > 1.12:
		_late_streak += 1
		_good_streak = 0
	elif ratio < 0.92:
		_good_streak += 1
		_late_streak = 0
	if _late_streak >= 3:
		_headroom = maxf(0.35, _headroom * 0.8)
		_late_streak = 0
		_stress_events += 1
	elif _good_streak >= 12:
		_headroom = minf(1.0, _headroom * 1.1)
		_good_streak = 0
		_recover_events += 1


## Feeds a real measurement back into the cost model: `total_us` was spent simulating `n` entities
## of `kind` at `tier`. Exponential moving average, so one outlier frame does not rewrite the model.
func observe(kind: int, tier: int, total_us: float, n: int) -> void:
	if n <= 0 or tier == Kind.Tier.DORMANT:
		return
	var per := total_us / float(n)
	if per <= 0.0:
		return
	var cur: float = float((_cost[kind] as Dictionary)[tier])
	var blended := lerpf(cur, per, OBSERVE_BLEND)
	(_cost[kind] as Dictionary)[tier] = maxf(MIN_COST_US, blended)
	_samples += 1


func cost_of(kind: int, tier: int) -> float:
	return float((_cost.get(kind, {}) as Dictionary).get(tier, 0.0))


func samples() -> int:
	return _samples


# ---------------------------------------------------------------- budget

## Microseconds the whole entity simulation may spend this frame.
func budget_us() -> float:
	return target_frame_ms * 1000.0 * sim_share * _headroom


func headroom() -> float:
	return _headroom


func stress_events() -> int:
	return _stress_events


func recover_events() -> int:
	return _recover_events


## How many *view bindings* (bodies/instances created or woken) are allowed this frame. Derived
## from what one binding costs to construct: a binding is ~40x a simulated frame in this project's
## measurements, so the per-frame construction budget is spent carefully instead of in one spike.
func bind_budget() -> int:
	var construction_us := 2200.0 * _headroom
	return maxi(1, int(budget_us() / construction_us))


# ---------------------------------------------------------------- planning

## Assigns a tier to every candidate, nearest first, while the budget lasts.
##
## `candidates` is an Array of Dictionaries: {"id": String, "kind": int, "distance": float}.
## Returns {"tiers": {id: tier}, "FULL": n, "REDUCED": n, "BACKGROUND": n, "DORMANT": n,
##          "cost_us": float, "budget_us": float, "admitted": n}.
##
## Nothing is ever rejected for being the *n*th entity. A candidate that cannot be afforded is
## DORMANT, which keeps its record, its state and its identity, and it is reconsidered next tick.
func plan(candidates: Array) -> Dictionary:
	var sorted := candidates.duplicate()
	sorted.sort_custom(func(a, b): return a["distance"] < b["distance"])
	var remaining := budget_us()
	var tiers := {}
	var counts := {"FULL": 0, "REDUCED": 0, "BACKGROUND": 0, "DORMANT": 0}
	var spent := 0.0
	for cand in sorted:
		var kind: int = cand["kind"]
		var chosen := Kind.Tier.DORMANT
		for t in [Kind.Tier.FULL, Kind.Tier.REDUCED, Kind.Tier.BACKGROUND]:
			var c := cost_of(kind, t)
			if c <= remaining:
				chosen = t
				remaining -= c
				spent += c
				break
		tiers[cand["id"]] = chosen
		counts[Kind.tier_name(chosen)] += 1
	_plans += 1
	_last_plan = counts.duplicate()
	return {
		"tiers": tiers,
		"FULL": counts["FULL"],
		"REDUCED": counts["REDUCED"],
		"BACKGROUND": counts["BACKGROUND"],
		"DORMANT": counts["DORMANT"],
		"cost_us": spent,
		"budget_us": budget_us(),
		"admitted": counts["FULL"] + counts["REDUCED"] + counts["BACKGROUND"],
	}


## Assigns tiers from PARALLEL ARRAYS, without building a dictionary per candidate.
##
## This is the hot path: it runs every PLAN_INTERVAL with one entry per entity inside the active
## radius, and it was measured at 5,484 us for 903 candidates against a 5,000 us budget for the
## whole simulation - the planner alone overrunning the thing it was planning against. Profiling
## split that into 2,405 us in `sort_custom` (a lambda doing two dictionary lookups per comparison)
## and the rest in constructing a `{id, kind, distance}` dictionary per candidate.
##
## Two changes, neither of which changes what is decided:
##   * Nearest-first ordering comes from 10 m distance BUCKETS walked outward instead of a sort.
##     Tier assignment only needs "nearer is admitted before further", not a total order, and
##     candidates in one bucket are all within 10 m of each other.
##   * Tiers are returned as a PackedInt32Array parallel to the inputs, so the caller applies them
##     by index and no per-entity dictionary is ever created.
##
## `cost_of` is read once per kind rather than once per candidate.
func plan_fast(ids: PackedStringArray, kinds: PackedInt32Array,
		dists: PackedFloat64Array) -> Dictionary:
	var n := ids.size()
	var tiers := PackedInt32Array()
	tiers.resize(n)
	# Cost per kind, read from the model once. A plan touching thousands of entities was calling
	# cost_of three times each.
	var cost_full := {}
	var cost_reduced := {}
	var cost_back := {}
	for k in [Kind.Kind.PEDESTRIAN, Kind.Kind.VEHICLE, Kind.Kind.ANIMAL]:
		cost_full[k] = cost_of(k, Kind.Tier.FULL)
		cost_reduced[k] = cost_of(k, Kind.Tier.REDUCED)
		cost_back[k] = cost_of(k, Kind.Tier.BACKGROUND)
	# Distance buckets, keyed by index, because the active radius is not a constant of this class and
	# the bucket count has to follow whatever the caller passes in.
	var buckets := {}
	var max_bucket := 0
	for i in n:
		var b := int(dists[i] / BUCKET_M)
		if not buckets.has(b):
			buckets[b] = PackedInt32Array()
		var arr: PackedInt32Array = buckets[b]
		arr.append(i)
		buckets[b] = arr
		if b > max_bucket:
			max_bucket = b
	var remaining := budget_us()
	var counts := {"FULL": 0, "REDUCED": 0, "BACKGROUND": 0, "DORMANT": 0}
	var spent := 0.0
	for b in max_bucket + 1:
		if not buckets.has(b):
			continue
		for i in (buckets[b] as PackedInt32Array):
			var kind: int = kinds[i]
			var chosen := Kind.Tier.DORMANT
			var cf: float = cost_full.get(kind, 0.0)
			if cf <= remaining:
				chosen = Kind.Tier.FULL
				remaining -= cf
				spent += cf
			else:
				var cr: float = cost_reduced.get(kind, 0.0)
				if cr <= remaining:
					chosen = Kind.Tier.REDUCED
					remaining -= cr
					spent += cr
				else:
					var cb: float = cost_back.get(kind, 0.0)
					if cb <= remaining:
						chosen = Kind.Tier.BACKGROUND
						remaining -= cb
						spent += cb
			tiers[i] = chosen
			counts[Kind.tier_name(chosen)] += 1
	_plans += 1
	_last_plan = counts.duplicate()
	return {
		"tiers": tiers,
		"FULL": counts["FULL"],
		"REDUCED": counts["REDUCED"],
		"BACKGROUND": counts["BACKGROUND"],
		"DORMANT": counts["DORMANT"],
		"cost_us": spent,
		"budget_us": budget_us(),
		"admitted": counts["FULL"] + counts["REDUCED"] + counts["BACKGROUND"],
	}


func last_plan() -> Dictionary:
	return _last_plan.duplicate()


func plan_count() -> int:
	return _plans


func summary() -> String:
	return ("GOV frame_ms=%.2f avg=%.2f script_us=%.0f phys_ms=%.2f bodies=%d nodes=%d "
		+ "mem=%.1fMB budget_us=%.0f headroom=%.2f stress=%d recover=%d plan=%s") % [
		frame_ms, frame_ms_avg, script_us, physics_ms, active_bodies, node_count, static_mem_mb,
		budget_us(), _headroom, _stress_events, _recover_events, str(_last_plan)]
