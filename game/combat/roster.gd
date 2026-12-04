extends RefCounted

## The roster: who comes for the player, and why each one is a different problem.
## Ported from `game_web/src/enemies.js`.
##
## The failure mode this file exists to avoid is the one where every enemy is the
## same body with a different colour and more health. Health scaling alone
## produces a game that gets *slower*, not harder. So each archetype changes one
## thing the player has to do:
##
##   watcher — sees far, hits weakly, calls others. Punishes standing in the open.
##   runner  — fast, fragile, closes distance. Punishes reloading in the open.
##   brute   — slow, armoured. Blades beat it; bullets mostly do not.
##   flyer   — above the street lamps, ignores ground cover.
##   pack    — small, many, cheap. Punishes fighting one at a time.
##   heavy   — ranged, explosive, slow to turn. Punishes standing still.
##   sniper  — long range, one shot, glints before firing. Punishes open lanes.
##
## Every archetype names a real rigged model from `res://assets/arsenal/enemies`
## (Quaternius and Kenney packs, CC0, recovered from the study's tree). The clip
## mapping is by *suffix* because the packs spell the same idea four ways.

const ARCHETYPE := {
	"WATCHER": "watcher", "RUNNER": "runner", "BRUTE": "brute",
	"FLYER": "flyer", "PACK": "pack", "HEAVY": "heavy", "SNIPER": "sniper",
}

const GANG := "collector"

const ARCHETYPES := {
	"watcher": {
		"label": "Watcher", "health": 60, "armour": 0.1, "speed": 0.95,
		"sight": 16.0, "fov": 0.62, "attack": {}, "calls": true,
		"model": "cyberpunk_pack__Enemy_2Legs.glb", "height": 1.8,
		"tone": Color("6f8fa8"),
	},
	"runner": {
		"label": "Runner", "health": 40, "armour": 0.0, "speed": 2.4,
		"sight": 13.0, "fov": 0.7,
		"attack": {"kind": "melee", "power": 14, "reach": 1.5, "rate": 0.9},
		"model": "platformer_game_pack__Character.glb", "height": 1.75,
		"tone": Color("a86f6f"),
	},
	"brute": {
		"label": "Brute", "health": 220, "armour": 0.6, "speed": 0.85,
		"sight": 12.0, "fov": 0.55,
		"attack": {"kind": "melee", "power": 34, "reach": 1.9, "rate": 1.4},
		"model": "cyberpunk_pack__Enemy_Large.glb", "height": 2.4,
		"tone": Color("8a7a6a"),
	},
	"flyer": {
		"label": "Flyer", "health": 45, "armour": 0.0, "speed": 2.0,
		"sight": 18.0, "fov": 0.8, "fly_height": 3.2,
		"attack": {"kind": "ranged", "power": 9, "reach": 14.0, "rate": 1.1},
		"model": "cyberpunk_pack__Enemy_Flying.glb", "height": 1.2,
		"tone": Color("8f6fa8"),
	},
	"pack": {
		"label": "Pack", "health": 18, "armour": 0.0, "speed": 2.8,
		"sight": 11.0, "fov": 0.9,
		"attack": {"kind": "melee", "power": 6, "reach": 1.2, "rate": 0.7},
		"model": "easy_enemies_pack__Spider.glb", "height": 0.5,
		"tone": Color("6a8a6a"), "spawns": 5,
	},
	"heavy": {
		"label": "Heavy", "health": 160, "armour": 0.35, "speed": 0.7,
		"sight": 15.0, "fov": 0.5, "turn_rate": 0.9,
		"attack": {"kind": "explosive", "power": 45, "reach": 22.0, "rate": 2.4, "splash": 4.0},
		"model": "cyberpunk_pack__Enemy_Large_Gun.glb", "height": 2.3,
		"tone": Color("a86f8a"),
	},
	"sniper": {
		"label": "Sniper", "health": 55, "armour": 0.15, "speed": 0.9,
		"sight": 45.0, "fov": 0.35,
		"attack": {"kind": "ranged", "power": 55, "reach": 45.0, "rate": 3.0},
		"model": "cyberpunk_pack__Enemy_2Legs_Gun.glb", "height": 1.8,
		"tone": Color("8a8a6a"),
		# A glint gives the player a warning and a direction: without it a 45 m
		# one-shot kill is an unfair death, and unfair is not difficulty.
		"tells": {"glint": 1.1},
	},
}

## What the player faces at each wave.
const WAVES := [
	{"n": 1, "name": "The street notices", "spawn": [{"a": "pack", "count": 1}], "reward": 1},
	{"n": 2, "name": "Watchers", "spawn": [{"a": "watcher", "count": 1}, {"a": "pack", "count": 1}], "reward": 1},
	{"n": 3, "name": "Runners", "spawn": [{"a": "runner", "count": 3}, {"a": "watcher", "count": 1}], "reward": 2},
	{"n": 4, "name": "Eyes and teeth", "spawn": [
		{"a": "watcher", "count": 2}, {"a": "runner", "count": 2}, {"a": "pack", "count": 1}], "reward": 2},
	{"n": 5, "name": "From above", "spawn": [{"a": "flyer", "count": 2}, {"a": "pack", "count": 2}], "reward": 3},
	{"n": 6, "name": "The brute", "spawn": [
		{"a": "brute", "count": 1}, {"a": "runner", "count": 2},
		{"a": "watcher", "count": 1}, {"a": "flyer", "count": 3}], "reward": 3},
	{"n": 7, "name": "Crossfire", "spawn": [
		{"a": "sniper", "count": 1}, {"a": "heavy", "count": 1}, {"a": "brute", "count": 1},
		{"a": "runner", "count": 2}, {"a": "watcher", "count": 1}], "reward": 4},
	{"n": 8, "name": "The block", "spawn": [
		{"a": "brute", "count": 2}, {"a": "watcher", "count": 2}, {"a": "heavy", "count": 1},
		{"a": "sniper", "count": 1}, {"a": "runner", "count": 2}], "reward": 4},
	{"n": 9, "name": "Air and ground", "spawn": [
		{"a": "flyer", "count": 4}, {"a": "pack", "count": 3},
		{"a": "brute", "count": 1}, {"a": "heavy", "count": 1}], "reward": 5},
	{"n": 10, "name": "Everything at once", "spawn": [
		{"a": "brute", "count": 1}, {"a": "heavy", "count": 1}, {"a": "sniper", "count": 1},
		{"a": "runner", "count": 2}, {"a": "flyer", "count": 3}, {"a": "pack", "count": 2}], "reward": 6},
]

const THREAT_WEIGHT := {
	"pack": 0.6, "watcher": 1.0, "runner": 1.2, "flyer": 1.8,
	"brute": 2.2, "sniper": 2.4, "heavy": 2.6,
}

const CLIP_SYNONYMS := {
	"idle": ["idle", "idle_neutral", "idle_gun", "idle_2", "flying", "float"],
	"move": ["run", "walk", "gallop", "crawl", "swim"],
	"attack": ["attack", "shoot", "gun_shoot", "punch", "punch_left", "punch_right",
		"kick_left", "kick_right", "bite"],
	"hit": ["hitrecieve", "hit_recieve", "hitreact", "hitreact_left", "hitreact_right",
		"hitrecieve_2"],
	"death": ["death", "dead", "die"],
}


## Every enemy in a wave, expanded to individual spawns.
static func wave_enemies(wave: Dictionary) -> Array:
	var out := []
	for group in wave["spawn"]:
		var key := String(group["a"])
		var def: Dictionary = ARCHETYPES[key]
		var count := int(def.get("spawns", 1)) * int(group["count"])
		for i in count:
			out.append({"archetype": key, "def": def})
	return out


static func wave_health(wave: Dictionary) -> int:
	var total := 0
	for e in wave_enemies(wave):
		total += int(e["def"]["health"])
	return total


## Difficulty as a single number: health is not the whole story, so this weights
## what each archetype actually forces the player to do. A flyer is worth more
## than its 45 health because ground cover does not apply to it.
static func wave_threat(wave: Dictionary) -> float:
	var total := 0.0
	for e in wave_enemies(wave):
		var key := String(e["archetype"])
		var weight := float(THREAT_WEIGHT.get(key, 1.0))
		total += weight * (1.0 + float(e["def"]["armour"]))
	return roundf(total * 10.0) / 10.0


## Waves are endless past the table: the table repeats with a rising scale.
static func wave_at(n: int) -> Dictionary:
	var base: Dictionary = WAVES[(n - 1) % WAVES.size()]
	var lap := int(floor(float(n - 1) / float(WAVES.size())))
	var out := base.duplicate(true)
	out["n"] = n
	if lap == 0:
		out["scale"] = 1.0
		return out
	# Escalation is health and count, but the *mix* is what makes it harder; so
	# repeat the same shape with tougher bodies rather than throwing new types in.
	out["name"] = "%s (%s)" % [base["name"], "again" if lap == 1 else "x%d" % (lap + 1)]
	out["scale"] = 1.0 + float(lap) * 0.45
	return out


## Stat line for one enemy of an archetype at a given wave scale.
static func stat_line(archetype: String, scale: float = 1.0) -> Dictionary:
	var d: Dictionary = ARCHETYPES[archetype].duplicate(true)
	d["archetype"] = archetype
	d["health"] = int(round(float(d["health"]) * scale))
	d["armour"] = minf(0.85, float(d["armour"]) * (1.0 + (scale - 1.0) * 0.35))
	if d.has("attack") and not (d["attack"] as Dictionary).is_empty():
		var attack: Dictionary = (d["attack"] as Dictionary).duplicate()
		attack["power"] = int(round(float(attack["power"]) * (1.0 + (scale - 1.0) * 0.3)))
		d["attack"] = attack
	return d


## The part of a clip name after the armature prefix, lowercased.
static func clip_suffix(clip_name: String) -> String:
	var bar := clip_name.find("|")
	return (clip_name.substr(bar + 1) if bar >= 0 else clip_name).to_lower()


## Map a pack's clip list onto the five states a combat body needs.
##
## Returns `{idle, move, attack, hit, death, all}`, where any state may be empty:
## the wasp has no death clip and the snake has none either, and the view layer's
## job is to fade out instead of throwing. Missing `hit` is common and is not an
## error — a beast that flinches on every bullet looks worse than one that does
## not flinch at all.
static func resolve_clip_map(names: Array) -> Dictionary:
	var map := {"idle": "", "move": "", "attack": "", "hit": "", "death": "", "all": names}
	var lower := []
	for n in names:
		lower.append(String(n))
	for state in CLIP_SYNONYMS:
		var synonyms: Array = CLIP_SYNONYMS[state]
		# Prefer an exact synonym match, then a suffix match, so `Idle_Gun_Shoot`
		# does not get picked for `idle` just because it contains the word.
		var exact := ""
		for n in lower:
			if synonyms.has(clip_suffix(n)):
				exact = n
				break
		if exact != "":
			map[state] = exact
			continue
		var partial := ""
		for n in lower:
			var s := clip_suffix(n)
			for syn in synonyms:
				if s == syn or s.ends_with("_" + syn) or s.begins_with(syn + "_"):
					partial = n
					break
			if partial != "":
				break
		if partial != "" and not map.values().has(partial):
			map[state] = partial
	# A body with no idle still needs a resting pose, and a hovering body has no
	# walk cycle because hovering *is* its walk: fill whichever one is missing
	# from the other.
	if map["idle"] == "" and map["move"] != "":
		map["idle"] = map["move"]
	if map["move"] == "" and map["idle"] != "":
		map["move"] = map["idle"]
	return map


## Enemy bodies above their humanoid kits are authored at unknown scale. A body
## is normalised by its *measured* height rather than trusted to be in metres.
static func scale_to_height(measured_height: float, target_height: float) -> float:
	if not is_finite(measured_height) or measured_height <= 0.0:
		return 1.0
	return target_height / measured_height
