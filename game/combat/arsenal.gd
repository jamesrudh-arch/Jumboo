extends RefCounted

## The arsenal, ported from the browser study so the tuning survives.
##
## The numbers here are the ones that were measured in `game_web/src/arsenal.js`
## (the study that shipped before this Godot build). They are not re-derived:
## a weapon ladder is a physics problem about reach and noise, and it was
## already solved and tested there. What this file changes is the language.
##
## Design intent, unchanged:
##  1. The game opens with nothing. A player who starts with a rifle has already
##     skipped the part of a fight that is about nerve.
##  2. Every step up the ladder changes *how* a fight is won, not just how much
##     damage a hit does.
##  3. Louder and stronger are the same trade.
##  4. Nothing here is a reskin: `model` names a real GLB in
##     `res://assets/arsenal/weapons` (Kenney CC0 packs, recovered from the
##     study's own tree).
##
## `noise` is the radius in metres within which collectors are alerted by a use.
## `reach` is effective range. `rate` is seconds between uses.

const MODE := {
	"MELEE": "melee",
	"THROWN": "thrown",
	"SIDEARM": "sidearm",
	"AUTO": "auto",
	"SPREAD": "spread",
	"SCOPE": "scope",
	"HEAVY": "heavy",
}

const DAMAGE := {
	"BLUNT": "blunt",
	"BLADE": "blade",
	"BALLISTIC": "ballistic",
	"ENERGY": "energy",
	"EXPLOSIVE": "explosive",
}

## The ladder. `tier` is when it becomes available.
const WEAPONS := [
	{
		"id": "fists", "name": "Fists", "mode": "melee", "damage": "blunt",
		"power": 8, "reach": 1.3, "rate": 0.55, "noise": 2, "ammo": INF,
		"tier": 0, "model": "", "sound": "swing", "stamina": 6,
	},
	{
		"id": "knife", "name": "Utility knife", "mode": "melee", "damage": "blade",
		"power": 22, "reach": 1.6, "rate": 0.42, "noise": 3, "ammo": INF,
		"tier": 1, "model": "knife_sharp.glb", "sound": "blade", "stamina": 4,
		# Blades ignore half of a target's armour: that is why the quiet route is
		# also the route that works on the armoured enemy.
		"armour_pierce": 0.5,
	},
	{
		"id": "pistol", "name": "Pistol", "mode": "sidearm", "damage": "ballistic",
		"power": 26, "reach": 12, "rate": 0.45, "noise": 26, "ammo": 12,
		"reserve": 60, "tier": 2, "model": "pistol.glb", "sound": "pistolShot",
	},
	{
		"id": "pistolSilencer", "name": "Silenced pistol", "mode": "sidearm",
		"damage": "ballistic", "power": 22, "reach": 11, "rate": 0.5,
		"noise": 7, "ammo": 12, "reserve": 48, "tier": 3,
		"model": "pistolSilencer.glb", "sound": "silencedShot",
	},
	{
		"id": "uzi", "name": "Machine pistol", "mode": "auto", "damage": "ballistic",
		"power": 14, "reach": 9, "rate": 0.11, "noise": 30, "ammo": 32,
		"reserve": 160, "tier": 4, "model": "uzi.glb", "sound": "autoShot",
		"spread": 0.055,
	},
	{
		"id": "shotgun", "name": "Shotgun", "mode": "spread", "damage": "ballistic",
		"power": 13, "pellets": 7, "reach": 7, "rate": 0.85, "noise": 38,
		"ammo": 6, "reserve": 36, "tier": 5, "model": "shotgun.glb",
		"sound": "shotgunBlast", "spread": 0.16,
	},
	{
		"id": "sniper", "name": "Rifle", "mode": "scope", "damage": "ballistic",
		"power": 120, "reach": 60, "rate": 1.15, "noise": 55, "ammo": 5,
		"reserve": 25, "tier": 6, "model": "sniper.glb", "sound": "rifleCrack",
	},
	{
		"id": "machinegun", "name": "Machine gun", "mode": "auto",
		"damage": "ballistic", "power": 18, "reach": 14, "rate": 0.09,
		"noise": 44, "ammo": 75, "reserve": 300, "tier": 7,
		"model": "machinegun.glb", "sound": "autoShot", "spread": 0.07,
	},
	{
		"id": "flamethrower", "name": "Burner", "mode": "auto", "damage": "energy",
		"power": 9, "reach": 6, "rate": 0.08, "noise": 20, "ammo": 120,
		"reserve": 240, "tier": 8, "model": "flamethrower_long.glb",
		"sound": "flame", "spread": 0.12, "burn": 3.5,
	},
	{
		"id": "rocketlauncher", "role": "heavy", "name": "Launcher", "mode": "heavy",
		"damage": "explosive", "power": 90, "splash": 6, "reach": 30,
		"rate": 1.6, "noise": 70, "ammo": 1, "reserve": 8, "tier": 9,
		"model": "rocketlauncher.glb", "sound": "launcherThump",
	},
	{
		"id": "blaster", "name": "Salvaged blaster", "mode": "sidearm",
		"damage": "energy", "power": 34, "reach": 16, "rate": 0.34, "noise": 12,
		"ammo": 20, "reserve": 100, "tier": 10, "model": "blaster-d.glb",
		"sound": "energyZap",
	},
	{
		"id": "grenade", "role": "thrown", "name": "Frag", "mode": "thrown",
		"damage": "explosive", "power": 70, "splash": 5, "reach": 18,
		"rate": 1.2, "noise": 60, "ammo": 1, "reserve": 6, "tier": 3,
		"model": "grenade-a.glb", "sound": "launcherThump",
	},
]


static func weapon_by_id(id: String) -> Dictionary:
	for w in WEAPONS:
		if w["id"] == id:
			return w
	return WEAPONS[0]


static func unlocked_at(tier: int) -> Array:
	var out := []
	for w in WEAPONS:
		if int(w["tier"]) <= tier:
			out.append(w)
	return out


## Armour is not a constant. A vest stops the first rounds and then stops
## stopping them: plates crack, padding compresses.
##
## This exists because without it the ladder has a hole. The brute carries 60%
## armour, so a wave-6 uzi needed 37 rounds to kill one and carried 32 — the
## weapon the game had just handed the player could not finish the fight it was
## for. Decking the brute's armour instead would have broken the knife's
## identity, which is that a blade goes *through* armour. The correct answer is
## that sustained fire degrades armour, so:
##   - the knife still ignores half of it on the first hit (its identity)
##   - volume of fire strips it (the machine pistol's identity)
##   - a single pistol round does not (the pistol's identity)
static func armour_at(base_armour: float, prior_hits: int = 0) -> float:
	if base_armour == 0.0:
		return 0.0
	return base_armour * maxf(0.25, pow(0.88, float(prior_hits)))


## What a use of this weapon actually delivers, after armour and range.
## Pure, so the tests can check the ladder makes sense.
static func resolve_hit(weapon: Dictionary, armour: float = 0.0,
		distance: float = 0.0, prior_hits: int = 0) -> Dictionary:
	var reach := float(weapon["reach"])
	if distance > reach:
		return {"damage": 0, "hit": false, "reason": "out of range"}
	var pierce := float(weapon.get("armour_pierce", 0.0))
	var degraded := armour_at(armour, prior_hits)
	var effective_armour := maxf(0.0, degraded * (1.0 - pierce))
	# Damage falls off past half range for everything except melee.
	var falloff := 1.0
	if String(weapon["mode"]) != "melee" and distance > reach * 0.5:
		falloff = 1.0 - 0.45 * ((distance - reach * 0.5) / (reach * 0.5))
	var per := float(weapon["power"]) * falloff
	var hits := int(weapon.get("pellets", 1))
	# At long range a spread weapon loses pellets to the spread, not damage each.
	var landed := hits
	if String(weapon["mode"]) == "spread":
		landed = maxi(1, int(round(float(hits) * (1.0 - 0.5 * (distance / maxf(reach, 0.001))))))
	var raw := per * float(landed)
	var damage := maxi(1, int(round(raw * (1.0 - effective_armour))))
	return {
		"damage": damage, "hit": true, "landed": landed,
		"falloff": falloff, "effective_armour": effective_armour,
		"degraded": degraded,
	}
