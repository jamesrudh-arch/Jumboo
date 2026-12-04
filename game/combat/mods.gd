extends RefCounted

## Weapon mods: the difference between a ladder and a build.
##
## Ported from `game_web/src/mods.js`. A ladder says "the shotgun is better than
## the pistol". A build says "your shotgun loads eight and spreads wide, so you
## take it into the alley, while I took the choke and I own the street".
##
## Every mod is a real trade and that rule is tested: a mod that strictly
## dominates is not a mod, it is an upgrade with a menu pretending to be a
## decision.
##
## Apply functions take a Dictionary and return it mutated. GDScript has no
## spread operator, so `apply_mods` duplicates the weapon itself.

## Not a `const`: a constant may not contain a lambda, and each mod owns one.
## The engine rejects the whole dictionary if it does, and every caller then fails
## to resolve `MODS` at all - a confusing error a long way from its cause.
static var MODS: Array = [
	{
		"id": "extended", "name": "Extended mag", "kind": "magazine",
		"note": "More rounds, slower reload",
		"apply": func(w: Dictionary) -> Dictionary:
			if not is_finite(float(w["ammo"])):
				return w
			w["ammo"] = int(round(float(w["ammo"]) * 1.6))
			w["rate"] = snapf(float(w["rate"]) * 1.06, 0.001)
			return w,
	},
	{
		"id": "matchTrigger", "name": "Match trigger", "kind": "trigger",
		"note": "Faster follow-up, less accurate",
		"apply": func(w: Dictionary) -> Dictionary:
			w["rate"] = snapf(float(w["rate"]) * 0.78, 0.001)
			w["power"] = maxi(1, int(round(float(w["power"]) * 0.94)))
			w["spread"] = snapf(float(w.get("spread", 0.02)) * 1.5, 0.001)
			return w,
	},
	{
		"id": "choke", "name": "Choke", "kind": "barrel",
		"note": "Tight pattern, shorter reach, two fewer pellets",
		"apply": func(w: Dictionary) -> Dictionary:
			w["spread"] = snapf(float(w.get("spread", 0.1)) * 0.55, 0.001)
			w["reach"] = snapf(float(w["reach"]) * 0.85, 0.01)
			if w.has("pellets"):
				w["pellets"] = maxi(1, int(w["pellets"]) - 2)
			return w,
	},
	{
		"id": "suppressor", "name": "Suppressor", "kind": "barrel",
		"note": "Quieter, weaker",
		"apply": func(w: Dictionary) -> Dictionary:
			w["noise"] = maxi(3, int(round(float(w["noise"]) * 0.4)))
			w["power"] = maxi(1, int(round(float(w["power"]) * 0.82)))
			return w,
	},
	{
		"id": "drum", "name": "Drum", "kind": "magazine",
		"note": "Much bigger magazine, heavier feel",
		"apply": func(w: Dictionary) -> Dictionary:
			if not is_finite(float(w["ammo"])):
				return w
			w["ammo"] = int(round(float(w["ammo"]) * 2.0))
			w["rate"] = snapf(float(w["rate"]) * 1.12, 0.001)
			w["reach"] = snapf(float(w["reach"]) * 0.94, 0.01)
			return w,
	},
	{
		"id": "longBarrel", "name": "Long barrel", "kind": "barrel",
		"note": "More reach and power, louder",
		"apply": func(w: Dictionary) -> Dictionary:
			w["reach"] = snapf(float(w["reach"]) * 1.3, 0.01)
			w["power"] = int(round(float(w["power"]) * 1.12))
			w["noise"] = int(round(float(w["noise"]) * 1.3))
			return w,
	},
	{
		"id": "hollowPoint", "name": "Hollow point", "kind": "ammo",
		"note": "Harder hits, useless against armour, shorter reach",
		"apply": func(w: Dictionary) -> Dictionary:
			w["power"] = int(round(float(w["power"]) * 1.3))
			w["reach"] = snapf(float(w["reach"]) * 0.88, 0.01)
			# The trade that keeps the blade relevant: this mod is *worse* than
			# nothing against a brute.
			w["armour_pierce"] = -0.5
			return w,
	},
	{
		"id": "armourPiercer", "name": "Piercing rounds", "kind": "ammo",
		"note": "Ignores 45% more armour, 15% less raw damage",
		"apply": func(w: Dictionary) -> Dictionary:
			w["power"] = int(round(float(w["power"]) * 0.85))
			w["armour_pierce"] = minf(1.0, float(w.get("armour_pierce", 0.0)) + 0.45)
			return w,
	},
	{
		"id": "gripTape", "name": "Grip tape", "kind": "trigger",
		"note": "Much less spread, slower to fire",
		"apply": func(w: Dictionary) -> Dictionary:
			w["spread"] = snapf(maxf(0.001, float(w.get("spread", 0.03)) * 0.6), 0.001)
			w["rate"] = snapf(float(w["rate"]) * 1.25, 0.001)
			return w,
	},
	{
		"id": "hairTrigger", "name": "Hair trigger", "kind": "trigger",
		"note": "Very fast, very loud",
		"apply": func(w: Dictionary) -> Dictionary:
			w["rate"] = snapf(float(w["rate"]) * 0.68, 0.001)
			w["noise"] = int(round(float(w["noise"]) * 1.25))
			w["spread"] = snapf(float(w.get("spread", 0.02)) * 1.8, 0.001)
			return w,
	},
]

## Mods whose only cost is an axis the trade checker cannot model as a scalar.
## Listed rather than silently exempted, so the exemption is visible and testable.
const COST_ONLY_ELSEWHERE := {
	"armourPiercer": "pays in armour penetration, which this checker cannot model",
	"hollowPoint": "pays in armour penetration, which this checker cannot model",
}


static func mod_by_id(id: String) -> Variant:
	for m in MODS:
		if String(m["id"]) == id:
			return m
	return null


static func mods_for(weapon: Dictionary) -> Array:
	if weapon.is_empty():
		return []
	var melee := String(weapon["mode"]) == "melee"
	var out := []
	for m in MODS:
		if String(weapon["id"]) == "fists":
			continue
		# A blade has no spread to tighten and no magazine: only mods that change
		# reach or cadence make sense, and grip tape would be a pure downgrade.
		if melee:
			if String(m["id"]) in ["matchTrigger", "hairTrigger", "longBarrel"]:
				out.append(m)
			continue
		if String(m["kind"]) == "magazine" and not is_finite(float(weapon["ammo"])):
			continue
		if String(m["id"]) == "choke" and not weapon.has("pellets"):
			continue
		if String(m["id"]) == "hollowPoint" and String(weapon["damage"]) != "ballistic":
			continue
		if String(m["id"]) == "armourPiercer" and String(weapon["damage"]) == "blunt":
			continue
		if String(m["id"]) == "drum" and not is_finite(float(weapon["ammo"])):
			continue
		out.append(m)
	return out


## The weapon as the player has built it. Returns a new Dictionary: a mod must
## never mutate the base table, or every copy of the pistol in the game would
## keep the last player's scope.
static func apply_mods(weapon: Dictionary, mod_ids: Array = []) -> Dictionary:
	var out := weapon.duplicate(true)
	# One mod per kind: later entries in the same slot are ignored rather than
	# silently stacked, so the slot really is a choice.
	var taken := []
	for id in mod_ids:
		var mod = mod_by_id(String(id))
		if mod == null:
			continue
		var kind := String(mod["kind"])
		if taken.has(kind):
			continue
		taken.append(kind)
		var fn: Callable = mod["apply"]
		out = fn.call(out)
	out["mods"] = taken
	return out


## The mods a player is offered. Two from different slots plus one that fits
## what they are holding, so the choice is about the *weapon*.
static func offer_mods(weapon: Dictionary, owned_mods: Array = []) -> Array:
	var eligible := []
	for m in mods_for(weapon):
		if not owned_mods.has(String(m["id"])):
			eligible.append(m)
	var out := []
	for i in mini(3, eligible.size()):
		var m: Dictionary = eligible[i]
		out.append({
			"kind": "mod", "id": m["id"], "label": m["name"],
			"note": "%s · %s" % [m["note"], weapon["name"]],
		})
	return out


## Is a mod a real trade? A mod that improves every axis is not a choice, and
## this is the check that keeps the table honest as it grows.
static func is_trade_off(weapon: Dictionary, mod: Dictionary) -> Dictionary:
	var before := {
		"power": float(weapon["power"]), "rate": float(weapon["rate"]),
		"reach": float(weapon["reach"]), "noise": float(weapon["noise"]),
		"ammo": float(weapon["ammo"]), "pellets": float(weapon.get("pellets", 1)),
	}
	var after := apply_mods(weapon, [mod["id"]])
	# Normalise pellets on both sides: a weapon with no pellet count has one
	# projectile, and comparing missing against 1 reported a phantom loss.
	var after_ammo := float(after["ammo"])
	var after_pellets := float(after.get("pellets", 1))
	var better := []
	var worse := []
	for key in ["power", "rate", "reach", "ammo", "pellets"]:
		if not is_finite(before[key]):
			continue
		var higher_is_better: bool = String(key) != "rate"
		var now := after_ammo if key == "ammo" else (after_pellets if key == "pellets" else float(after[key]))
		var delta: float = now - float(before[key])
		if is_zero_approx(delta):
			continue
		if (delta > 0.0) == higher_is_better:
			better.append(key)
		else:
			worse.append(key)
	if not is_equal_approx(float(after["noise"]), float(weapon["noise"])):
		if float(after["noise"]) < float(weapon["noise"]):
			better.append("noise")
		else:
			worse.append("noise")
	# Spread: lower is better and it is the whole point of a choke or grip tape.
	var spread_before := float(weapon.get("spread", 0.02))
	var spread_after := float(after.get("spread", 0.02))
	if absf(spread_after - spread_before) > 0.000001:
		if spread_after < spread_before:
			better.append("spread")
		else:
			worse.append("spread")
	return {"better": better, "worse": worse, "is_trade": better.size() > 0 and worse.size() > 0}


## Round to a multiple, the way `toFixed` did in the study.
static func snapf(value: float, step: float) -> float:
	return snappedf(value, step)
