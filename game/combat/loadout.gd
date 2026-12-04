extends RefCounted

## The player's held kit: which weapon is out, what ammo is left, what has been
## unlocked and what is fitted. Ported from `game_web/src/arsenal.js`.
##
## Deliberately independent of the world so it can be tested, and so a run can be
## replayed from a seed plus a list of uses.

const Arsenal = preload("res://combat/arsenal.gd")
const Mods = preload("res://combat/mods.gd")

var tier := 0
var owned := {}
var current := "fists"
var ammo := {}
var reserve := {}
var cooldown := 0.0
var swinging := 0.0
## True while the held weapon is the one the game gave the player rather than one
## they asked for. Starts true: the opening loadout is not a choice.
var auto_picked := true
## Mods fitted per weapon, so a build is a property of the gun rather than of the
## run.
var fitted := {}


func _init(start_tier: int = 0, starting_ammo: Dictionary = {}) -> void:
	tier = start_tier
	for w in Arsenal.unlocked_at(tier):
		owned[String(w["id"])] = true
	current = "pistol" if owned.has("pistol") else "fists"
	for w in Arsenal.WEAPONS:
		var id := String(w["id"])
		ammo[id] = float(starting_ammo[id]) if starting_ammo.has(id) else float(w["ammo"])
		reserve[id] = float(w.get("reserve", 0))


## The weapon as it actually is: base stats with any fitted mods applied.
## Everything downstream reads this, so fitting a suppressor changes what the
## combat loop sees rather than being a number on a sheet.
func weapon() -> Dictionary:
	var base := Arsenal.weapon_by_id(current)
	var ids: Array = fitted.get(base["id"], [])
	if ids.is_empty():
		return base
	return Mods.apply_mods(base, ids)


func fit_mod(weapon_id: String, mod_id: String) -> bool:
	var mod = Mods.mod_by_id(mod_id)
	if mod == null:
		return false
	var base := Arsenal.weapon_by_id(weapon_id)
	if base.is_empty():
		return false
	var allowed := false
	for m in Mods.mods_for(base):
		if String(m["id"]) == mod_id:
			allowed = true
	if not allowed:
		return false
	# Mods compete by `kind`, which is the slot. Reading the wrong key here
	# compared null to null and let every mod stack, which silently turned a
	# choice into a shopping list.
	var keep := []
	for id in fitted.get(weapon_id, []):
		var other = Mods.mod_by_id(String(id))
		if other != null and String(other["kind"]) != String(mod["kind"]):
			keep.append(String(id))
	keep.append(mod_id)
	fitted[weapon_id] = keep
	return true


func mods_on(weapon_id: String) -> Array:
	return (fitted.get(weapon_id, []) as Array).duplicate()


## Unlock everything up to a tier, without touching ammo already spent.
func raise_tier(new_tier: int) -> void:
	tier = maxi(tier, new_tier)
	for w in Arsenal.unlocked_at(tier):
		owned[String(w["id"])] = true
	# Draw the best thing that just became available, unless the player has
	# deliberately chosen something.
	#
	# Without this the player keeps whatever they were holding when the tier
	# rose — which in practice is fists, because the opening weapon is fists and
	# nothing ever put a gun in their hands. `auto_picked` is what separates "the
	# game handed me this" from "I chose this".
	if auto_picked:
		# The last thing *worth drawing*, not the last thing unlocked: handing a
		# player a grenade as their primary because it sorts last is how an
		# auto-equip quietly ruins a run.
		var best := ""
		for w in Arsenal.unlocked_at(tier):
			if w.has("role") and String(w["role"]) != "primary":
				continue
			best = String(w["id"])
		if best != "" and owned.has(best) and best != current:
			current = best


func has(id: String) -> bool:
	return owned.has(id)


## Switch to a weapon by id. Returns the id now held.
func select(id: String, by_player: bool = true) -> String:
	if owned.has(id):
		current = id
		if by_player:
			auto_picked = false
	return current


func cycle(direction: int = 1) -> String:
	var list := []
	for w in Arsenal.unlocked_at(tier):
		if owned.has(String(w["id"])):
			list.append(String(w["id"]))
	if list.is_empty():
		return current
	var at := list.find(current)
	var idx := posmod(at + direction, list.size())
	current = String(list[idx])
	return current


## Rounds left for the held weapon. Melee is always ready.
func rounds_left() -> float:
	var w := weapon()
	if not is_finite(float(w["ammo"])):
		return INF
	return float(ammo.get(w["id"], 0))


func reserve_left() -> float:
	return float(reserve.get(current, 0))


## Consume one use of the held weapon. Returns what the use was worth, or an
## empty Dictionary when it could not happen (cooldown, empty magazine).
func use(_dt: float = 0.0) -> Dictionary:
	if cooldown > 0.0:
		return {}
	var w := weapon()
	if is_finite(float(w["ammo"])):
		var left := float(ammo.get(w["id"], 0))
		if left <= 0.0:
			# Dry fire still takes time, so an empty gun is not a free pass.
			cooldown = 0.25
			return {"weapon": w, "dry": true}
		ammo[w["id"]] = left - 1.0
	cooldown = float(w["rate"])
	if String(w["mode"]) == "melee":
		swinging = 0.22
	return {"weapon": w, "dry": false}


## Reload: top up from reserve. Returns rounds moved.
func reload() -> int:
	var w := weapon()
	if not is_finite(float(w["ammo"])):
		return 0
	var left := float(ammo.get(w["id"], 0))
	var pool := float(reserve.get(w["id"], 0))
	var need := float(w["ammo"]) - left
	if need <= 0.0 or pool <= 0.0:
		return 0
	var moved := mini(need, pool)
	ammo[w["id"]] = left + moved
	reserve[w["id"]] = pool - moved
	cooldown = maxf(cooldown, 0.7)
	return int(moved)


func tick(dt: float) -> void:
	cooldown = maxf(0.0, cooldown - dt)
	swinging = maxf(0.0, swinging - dt)


## Plain snapshot for the HUD and for the tests.
func snapshot() -> Dictionary:
	var w := weapon()
	return {
		"id": w["id"],
		"name": w["name"],
		"tier": w["tier"],
		"mode": w["mode"],
		"ammo": rounds_left(),
		"reserve": reserve_left(),
		"owned": owned.keys(),
		"reloading": cooldown > 0.0 and float(w["rate"]) > 0.6,
	}
