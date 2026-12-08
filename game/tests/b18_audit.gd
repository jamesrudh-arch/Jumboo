extends SceneTree
## B-18 audit: does the district balance actually hold under pressure, or does it just pass the P5
## gate on a lucky settle?
##
## The P5 gate measures one thing: >=24 animated within 45 m. That can be satisfied while a district
## is starved or grossly over-filled, because the gate only looks at where the player is standing.
## This audit checks the property the fix claims: EVERY district holds a share of the population
## proportional to its target, through a demand spike and back down, with the player moving.
##
## It runs the real main.tscn, so it measures the same system the player gets.

const DISTRICTS := ["Hearthline", "Glassward", "Violet Mile", "Foundry Reach", "Low Cross",
	"Breakwater"]
## A district must hold at least this fraction of its target. Below this it is starved: the player
## walks in and finds an empty street. The repair pass runs every 4 planning ticks, so it has a few
## seconds to catch up; the audit samples after settling, not during the transient.
const MIN_FILL := 0.5
## And must not be grossly over target, which would mean pressure relief is not spreading across
## districts.
const MAX_FILL := 2.5


func _initialize() -> void:
	var main = load("res://main.tscn").instantiate()
	get_root().add_child(main)
	await process_frame
	var w = main.get_node_or_null("World")
	var dir = w.get_node_or_null("Population")
	var player = main.get_node_or_null("Marcus")
	if dir == null or player == null:
		print("B18AUDIT FAIL no director or player")
		quit(1)
		return
	var bad := 0
	# 1. Settle, then check every district while the player stands somewhere specific.
	player.global_position = w.city.district_entrance("Violet Mile")
	dir.set_focus(player)
	for i in 480:
		await physics_frame
	bad += _check(dir, "settled")
	# 2. Teleport to a distant district and check again: does the world rebalance, or does the
	#    arrival district stay empty?
	player.global_position = w.city.district_entrance("Breakwater")
	dir.set_focus(player)
	for i in 480:
		await physics_frame
	bad += _check(dir, "after_travel")
	# 3. Demand spike: ask for a much busier world, then check nobody was drained to pay for it.
	dir.set_world_demand("characters", 2.0)
	for i in 480:
		await physics_frame
	bad += _check(dir, "demand_spike")
	# 4. Demand collapse and recovery: a quiet world must not delete a district, and returning to
	#    busy must restore it.
	dir.set_world_demand("characters", 0.25)
	for i in 480:
		await physics_frame
	bad += _check(dir, "demand_collapse")
	dir.set_world_demand("characters", 1.0)
	for i in 480:
		await physics_frame
	bad += _check(dir, "recovered")
	print("B18AUDIT RESULT %s" % ("ALL_PASS" if bad == 0 else "FAILURES=%d" % bad))
	quit(0 if bad == 0 else 1)


## Every district must hold a share of its target, and the shares must be roughly proportional to
## the configured weights - that is what "district-specific targets" means.
func _check(dir, label: String) -> int:
	var rows := ""
	var bad := 0
	var total := 0
	for d in DISTRICTS:
		# PEDESTRIANS only. `district_count` counts every kind, and the district target describes
		# pedestrians: comparing all kinds against a pedestrian target inflated the fill ratio.
		var n: int = 0
		for id in dir.registry.views.district_ids(d):
			var e = dir.registry.get_entity(id)
			if e != null and e.kind == 0:
				n += 1
		var target: int = maxi(1, dir.balance._district_target(d))
		total += n
		var fill := float(n) / float(target)
		var ok := fill >= MIN_FILL and fill <= MAX_FILL
		if not ok:
			bad += 1
		rows += "%s %d/%d(%.2f)%s " % [d.substr(0, 4), n, target, fill, "" if ok else "!"]
	print("B18AUDIT %s %-16s total=%d %s" % ["PASS" if bad == 0 else "FAIL", label, total, rows])
	return bad
