extends SceneTree

## The combat core, asserted. Ported alongside the code so the tuning stays put.
##
## These are the same claims the browser study made, restated in GDScript: the
## ladder is a ladder, armour degrades, blades go through it, mods are trades and
## not upgrades, and the wave curve actually rises.

const Arsenal = preload("res://combat/arsenal.gd")
const Mods = preload("res://combat/mods.gd")
const Loadout = preload("res://combat/loadout.gd")
const Roster = preload("res://combat/roster.gd")
const Feel = preload("res://combat/feel.gd")
const Steering = preload("res://combat/steering.gd")

var failures := 0
var checks := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL ", message)


func _initialize() -> void:
	print("combat_core: %d weapons, %d mods, %d archetypes, %d waves" % [
		Arsenal.WEAPONS.size(), Mods.MODS.size(),
		Roster.ARCHETYPES.size(), Roster.WAVES.size()])

	# --- the ladder exists and is ordered ---
	check(Arsenal.WEAPONS.size() == 12, "twelve weapons on the ladder")
	var tiers := []
	for w in Arsenal.WEAPONS:
		# The frag is an early side-arm deliberately listed after the heavy
		# rungs, so the *primary* ladder is what must ascend.
		if w.has("role"):
			continue
		tiers.append(int(w["tier"]))
	var sorted_tiers := tiers.duplicate()
	sorted_tiers.sort()
	check(tiers == sorted_tiers, "the primary ladder ascends by tier")
	check(int(Arsenal.weapon_by_id("grenade")["tier"]) == 3,
		"the frag is found early, not earned last")

	# The identity of each rung: noisy and strong together, quiet and weak together.
	var knife := Arsenal.weapon_by_id("knife")
	var pistol := Arsenal.weapon_by_id("pistol")
	var shotgun := Arsenal.weapon_by_id("shotgun")
	check(float(knife["noise"]) < 5.0, "the knife is quiet")
	check(float(shotgun["noise"]) > 30.0, "the shotgun is not quiet")

	# --- armour degrades, and never to free ---
	var full := Arsenal.armour_at(0.6, 0)
	check(is_equal_approx(full, 0.6), "armour starts at its listed value")
	var degraded := Arsenal.armour_at(0.6, 10)
	check(degraded < full, "ten hits leave less armour than none")
	check(Arsenal.armour_at(0.6, 100) >= 0.6 * 0.25 - 0.0001, "armour is floored at a quarter")

	# --- the armour hole the study found, still closed ---
	# Brute: 220 health, 60% armour. The machine pistol carries 32 rounds.
	var uzi := Arsenal.weapon_by_id("uzi")
	var rounds := 0
	var dealt := 0.0
	while dealt < 220.0 and rounds < 64:
		var hit := Arsenal.resolve_hit(uzi, 0.6, 5.0, rounds)
		dealt += float(hit["damage"])
		rounds += 1
	check(rounds <= 32, "a full machine-pistol magazine can kill a brute (%d rounds)" % rounds)

	# --- a blade beats armour, a single pistol round does not ---
	var knife_hit := Arsenal.resolve_hit(knife, 0.6, 1.2, 0)
	var pistol_hit := Arsenal.resolve_hit(pistol, 0.6, 1.2, 0)
	check(float(knife_hit["effective_armour"]) < float(pistol_hit["effective_armour"]),
		"the blade pierces armour the pistol respects")

	# --- range matters ---
	var far := Arsenal.resolve_hit(pistol, 0.0, 20.0, 0)
	check(not bool(far["hit"]), "a pistol cannot reach 20 m")
	var close := Arsenal.resolve_hit(pistol, 0.0, 3.0, 0)
	check(bool(close["hit"]), "a pistol reaches 3 m")
	check(float(close["damage"]) > 1.0, "a hit inside range does damage")

	# --- spread loses pellets with distance ---
	var near_shot := Arsenal.resolve_hit(shotgun, 0.0, 1.0, 0)
	var far_shot := Arsenal.resolve_hit(shotgun, 0.0, 6.5, 0)
	check(int(near_shot["landed"]) > int(far_shot["landed"]), "a shotgun lands fewer pellets far away")

	# --- every mod is a trade, not an upgrade ---
	var untraded := []
	for w in Arsenal.WEAPONS:
		for m in Mods.mods_for(w):
			var verdict := Mods.is_trade_off(w, m)
			if not bool(verdict["is_trade"]) and not Mods.COST_ONLY_ELSEWHERE.has(String(m["id"])):
				untraded.append("%s/%s" % [w["id"], m["id"]])
	check(untraded.is_empty(), "every mod is a trade-off: %s" % [untraded])

	# --- mods do not mutate the base table ---
	var before_noise := float(pistol["noise"])
	var built := Mods.apply_mods(pistol, ["suppressor"])
	check(float(built["noise"]) < before_noise, "a suppressor lowers noise")
	check(is_equal_approx(float(Arsenal.weapon_by_id("pistol")["noise"]), before_noise),
		"fitting a mod did not edit the base weapon")

	# --- one mod per slot ---
	var twice := Mods.apply_mods(pistol, ["suppressor", "longBarrel"])
	check((twice["mods"] as Array).size() == 1, "two barrel mods collapse to one")

	# --- loadout: dry fire costs time, reload moves rounds ---
	var kit := Loadout.new(3)
	check(kit.has("pistol"), "tier 3 owns the pistol")
	kit.select("pistol")
	var magazine := float(kit.rounds_left())
	var fired := 0
	while not kit.use(0.0).is_empty() and fired < 40:
		kit.tick(1.0)
		fired += 1
	check(fired > 0, "the pistol fires")
	var dry := kit.use(0.0)
	check(bool(dry.get("dry", false)) or dry.is_empty(), "an empty pistol is dry")
	var moved := kit.reload()
	check(moved > 0, "reloading moves rounds from the reserve")
	check(float(kit.rounds_left()) >= 1.0, "after reloading there is something in the magazine")
	check(float(kit.rounds_left()) <= magazine, "a reload never overfills the magazine")

	# --- auto-draw hands over the best primary, never a grenade ---
	var fresh := Loadout.new(4)
	fresh.raise_tier(9)
	check(fresh.current != "grenade", "auto-draw does not hand over a thrown weapon")
	check(fresh.current != "fists", "a rising tier does not leave the player bare-handed")

	# --- the wave curve rises ---
	var last := 0.0
	var rising := true
	for i in Roster.WAVES.size():
		var wave: Dictionary = Roster.WAVES[i]
		var threat := Roster.wave_threat(wave)
		if threat <= last:
			rising = false
		last = threat
	check(rising, "wave threat rises every wave (last %.1f)" % last)
	check(Roster.wave_health(Roster.WAVES[0]) < Roster.wave_health(Roster.WAVES[9]),
		"the last wave carries more health than the first")

	# --- endless past the table, and scaling ---
	var eleven := Roster.wave_at(11)
	check(int(eleven["n"]) == 11, "wave 11 exists")
	check(float(eleven["scale"]) > 1.0, "wave 11 is scaled up")
	var scaled := Roster.stat_line("brute", 2.0)
	check(int(scaled["health"]) > int(Roster.ARCHETYPES["brute"]["health"]), "scaling raises health")
	check(float(scaled["armour"]) <= 0.85, "armour never exceeds 85%")

	# --- clip mapping survives four authors' spellings ---
	var cyber := Roster.resolve_clip_map([
		"CharacterArmature|Attack", "CharacterArmature|Death", "CharacterArmature|Idle",
		"CharacterArmature|Run", "CharacterArmature|Walk"])
	check(cyber["move"] == "CharacterArmature|Run", "run maps to move")
	check(cyber["death"] == "CharacterArmature|Death", "Death maps to death")
	var animals := Roster.resolve_clip_map([
		"AnimalArmature|Idle", "AnimalArmature|Gallop", "AnimalArmature|Attack",
		"AnimalArmature|Death"])
	check(animals["move"] == "AnimalArmature|Gallop", "gallop maps to move")
	var wasp := Roster.resolve_clip_map([
		"WaspArmature|Wasp_Attack", "WaspArmature|Wasp_Death", "WaspArmature|Wasp_Flying"])
	check(wasp["move"] != "", "a body with no walk falls back to its hover")
	var frog := Roster.resolve_clip_map([
		"FrogArmature|Frog_Attack", "FrogArmature|Frog_Death", "FrogArmature|Frog_Idle"])
	check(frog["move"] == "FrogArmature|Frog_Idle", "idle fills in for a missing move")
	var snake := Roster.resolve_clip_map([
		"SnakeArmature|Snake_Attack", "SnakeArmature|Snake_Idle", "SnakeArmature|Snake_Walk"])
	check(snake["death"] == "", "a missing death clip is empty, not a crash")
	check(Roster.clip_suffix("RatArmature|Rat_Run") == "rat_run", "clip suffix strips the armature")

	# --- feel: trauma is bounded, offsets decay, hitstop never sums ---
	var feel := Feel.new()
	feel.add(0.6)
	feel.add(0.6)
	check(feel.trauma <= 1.0, "trauma is bounded at 1")
	var heavy := Feel.new()
	heavy.add(1.0)
	heavy.tick(0.016)
	var strong_offset := heavy.offset.length()
	heavy.tick(1.0)
	check(heavy.offset.length() < strong_offset, "shake decays")
	var stop := Feel.new()
	stop.trigger_hitstop(0.05)
	stop.trigger_hitstop(0.03)
	check(is_equal_approx(stop.hitstop_remaining, 0.05), "hitstop takes the longest, never the sum")
	var supplied := stop.consume(0.02)
	check(supplied < 0.02, "hitstop eats simulation time")
	# Spend the rest of the freeze, then the next frame is untouched.
	var remaining := 0.0
	for i in 10:
		remaining = stop.consume(0.02)
	check(not stop.is_hitstopped(), "the freeze ends")
	check(is_equal_approx(stop.consume(0.02), 0.02), "once spent, time flows again")
	for i in 200:
		feel.add_decal({"kind": "blood"})
	check(feel.decals.size() <= Feel.DECAL_MAX, "the decal budget is bounded")

	# --- steering: obstacles are avoided, not walked into ---
	var boxes := [{"x": 0.0, "z": 2.0, "hw": 1.0, "hd": 1.0}]
	check(Steering.path_blocked(0.0, 0.0, 0.0, 4.0, boxes), "a crate blocks a straight line")
	check(not Steering.path_blocked(-4.0, 0.0, -4.0, 4.0, boxes), "open ground does not")
	var dodged := Steering.avoid(0.0, 0.0, 0.0, 4.0, boxes)
	var straight := Vector2(0.0, 1.0)
	check(dodged != straight, "a blocked body steers around")
	check(dodged.length() > 0.9, "steering returns a usable direction")
	check(is_equal_approx(Steering.angle_delta(0.1, 6.2), 0.1 + TAU - 6.2), "angle wraps")

	print("combat_core: %d checks, %d failures" % [checks, failures])
	print("RESULT: ", failures)
	quit(1 if failures > 0 else 0)
