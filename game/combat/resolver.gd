extends RefCounted

## Combat, wired together. Ported from `game_web/src/combat.js`.
##
## Everything below this file is a rule, a table, a state machine or a mesh. This
## is where a trigger pull becomes: a cooldown spent, a hit resolved against
## armour and range, a noise that pulls the street toward you, a body that
## flinches, a camera that kicks and a weapon that makes a sound.
##
## It talks to four plain interfaces — player, bodies, feel, events — so a whole
## firefight can be simulated without a scene tree and asserted on.

const Arsenal = preload("res://combat/arsenal.gd")
const Feel = preload("res://combat/feel.gd")

## Aim assist: how generous the hit test is, in metres, per weapon mode.
const AIM_SLOP := {
	"melee": 0.9, "sidearm": 0.55, "auto": 0.8, "spread": 1.1,
	"scope": 0.3, "heavy": 0.9, "thrown": 0.7,
}

## How far off-centre a target may be before a use cannot reach it, as a half
## angle in radians. There is no free aim in this game — the player faces where
## they look — so this is the whole of "aiming", and it has to be generous enough
## to feel like intent and tight enough that facing away means missing.
##
## 60 degrees is a 120-degree arc in front: roughly the width of the view, so what
## is on screen is what can be hit. Aim-down-sights halves it.
const AIM_CONE := 1.05
const AIM_CONE_AIMED := 0.52
const POINT_BLANK := 2.6

## How far above or below the player's eye a weapon can still be pointed, metres.
const VERTICAL_REACH := {
	"melee": 1.4, "sidearm": 3.4, "auto": 3.0, "spread": 2.6,
	"scope": 4.0, "heavy": 4.0, "thrown": 3.5,
}


## The cone widens to a near half-circle at contact range: without this, a body
## 60 degrees off centre at 0.65 m is unhittable, which means standing next to a
## pack animal and being unable to kick it.
static func cone_for(weapon: Dictionary, distance: float, aiming: bool = false) -> float:
	var base := AIM_CONE_AIMED if aiming else AIM_CONE
	# An absolute contact radius, not a fraction of reach: "beside me" means the
	# same distance with a knife as with a rifle.
	var contact := minf(1.9, float(weapon["reach"]))
	var taper_end := contact * 3.0
	if distance <= contact:
		return POINT_BLANK
	if distance >= taper_end:
		return base
	var t := (distance - contact) / maxf(0.001, taper_end - contact)
	return POINT_BLANK + (base - POINT_BLANK) * t


static func angle_delta(a: float, b: float) -> float:
	var d := a - b
	while d > PI:
		d -= TAU
	while d < -PI:
		d += TAU
	return d


var loadout: RefCounted = null
var feel: RefCounted = null
var bodies: Array = []
var player: Node3D = null
var aiming := false
var hits := 0
var misses := 0
var quiet_kills := 0
var last_target: Node3D = null
var events: Array = []
## Per-body hit counts, so armour degradation is per target rather than a global
## counter a player could farm on one body and spend on another.
var prior_hits := {}


func setup(player_node: Node3D, kit: RefCounted, feel_ref: RefCounted = null) -> void:
	player = player_node
	loadout = kit
	feel = feel_ref if feel_ref != null else Feel.new()


## Nearest body in front of the player, within the weapon's reach.
func find_target(weapon: Dictionary, require_aim: bool = false) -> Node3D:
	if player == null:
		return null
	var reach := float(weapon["reach"]) + float(AIM_SLOP.get(String(weapon["mode"]), 0.6))
	var best: Node3D = null
	var best_score := INF
	var eye := player.global_position + Vector3(0.0, 1.1, 0.0)
	for body in bodies:
		if not _usable(body) or bool(body.dead):
			continue
		var centre: Vector3 = body.global_position + Vector3(0.0, float(body.height) * 0.5, 0.0)
		var flat := Vector2(centre.x - player.global_position.x, centre.z - player.global_position.z)
		var dist := flat.length()
		if dist > reach:
			continue
		# Vertical reach: a flyer 3 m up cannot be punched, and a launcher does
		# not care because it splashes.
		var dy: float = centre.y - eye.y
		if absf(dy) > float(VERTICAL_REACH.get(String(weapon["mode"]), 3.0)):
			continue
		# Aim, not body heading: `rotation.y` is where the body faces, and this is
		# where the player is pointing.
		var facing := player.rotation.y
		var angle := absf(angle_delta(atan2(flat.x, flat.y), facing))
		var cone := cone_for(weapon, dist, require_aim or aiming)
		if angle > cone:
			continue
		var score := dist / reach + angle * 0.6
		if score < best_score:
			best_score = score
			best = body
	return best


## Pull the trigger. Returns what happened, so the HUD and the tests can see it.
func fire(dt: float = 0.0) -> Dictionary:
	var kit := loadout
	kit.tick(dt)
	var use: Dictionary = kit.use(dt)
	if use.is_empty():
		return {}
	var weapon: Dictionary = use["weapon"]

	if bool(use.get("dry", false)):
		if feel:
			feel.add(0.04)
		return {"weapon": weapon, "dry": true}

	var target := find_target(weapon)
	var result := {"weapon": weapon, "target": "", "hit": {}, "killed": false, "dry": false}

	if String(weapon["mode"]) == "melee" and feel:
		feel.add(0.06)

	if target and (target as Node).is_inside_tree():
		var dist := player.global_position.distance_to(target.global_position)
		var prior := int(prior_hits.get(target, 0))
		var hit := Arsenal.resolve_hit(weapon, float(target.stats.get("armour", 0.0)), dist, prior)
		prior_hits[target] = prior + 1
		result["hit"] = hit
		result["distance"] = dist
		result["target"] = String(target.stats.get("archetype", ""))

		if bool(hit["hit"]):
			hits += 1
			# The impact, at the target rather than at the player, so a shot across a street
			# lands across a street. Mode decides the timbre: a blade opens flesh, a round
			# hits whatever is behind the target.
			var mode := String(weapon.get("mode", ""))
			var impact_at: Vector3 = target.global_position if (target as Node).is_inside_tree() else player.global_position
			if mode == "melee":
				Sound.play("knife_hit" if String(weapon.get("damage", "")) == "blade" else "melee_hit",
					impact_at, -4.0)
			else:
				Sound.play("impact_flesh", impact_at, -6.0)
			# The shell landing, a beat later, on the ground under the shooter.
			if mode != "melee":
				var ground := player.global_position + Vector3(randf_range(-0.3, 0.3), 0.0,
					randf_range(-0.3, 0.3))
				Sound.play("shell_road", ground, -18.0, 0.2)
			# Spread and splash: every body near the target takes a share, which is
			# what makes a shotgun feel like a shotgun in a corridor.
			var splash := float(weapon.get("splash", 1.4 if String(weapon["mode"]) == "spread" else 0.0))
			var collateral := []
			if splash > 0.0:
				for other in bodies:
					if other == target or not _usable(other) or bool(other.dead):
						continue
					var d := target.global_position.distance_to(other.global_position)
					if d <= splash:
						collateral.append({"enemy": other, "falloff": 1.0 - d / maxf(splash, 0.01)})

			var verdict: String = target.take_damage(float(hit["damage"]))
			result["killed"] = verdict == "killed"
			for c in collateral:
				var share := int(round(float(hit["damage"]) * 0.55 * float(c["falloff"])))
				if share > 0 and is_instance_valid(c["enemy"]):
					c["enemy"].take_damage(float(share))

			var armoured := float(target.stats.get("armour", 0.0)) > 0.4
			if feel:
				feel.on_use(weapon, {"damage": hit["damage"], "armoured": armoured})
			if result["killed"]:
				if float(weapon["noise"]) <= 4.0:
					quiet_kills += 1
				if float(weapon.get("splash", 0.0)) >= 4.0 and feel:
					feel.on_blast(0.0)
		else:
			misses += 1
			if feel:
				feel.on_use(weapon, {})
	else:
		misses += 1
		if feel:
			feel.on_use(weapon, {})

	# Noise is the bridge back into stealth: a shot is a loud event the street
	# reacts to, and the radius is the weapon's own.
	if float(weapon["noise"]) > 0.0:
		_emit_noise(float(weapon["noise"]), String(weapon.get("sound", "")))
	elif String(weapon["mode"]) == "melee":
		events.append({"type": "swing", "sound": weapon.get("sound", "")})

	events.append({"type": "fire", "id": weapon["id"], "hit": not (result["hit"] as Dictionary).is_empty()})
	while events.size() > 32:
		events.pop_front()
	last_target = target
	return result


func _emit_noise(radius: float, sound: String) -> void:
	var at := player.global_position
	for body in bodies:
		if _usable(body) and not bool(body.dead):
			body.hear_noise(at, radius)
	events.append({"type": "noise", "at": at, "radius": radius, "sound": sound})


func reload() -> int:
	var moved: int = loadout.reload()
	events.append({"type": "reload", "moved": moved})
	return moved


func cycle(direction: int = 1) -> String:
	var id: String = loadout.cycle(direction)
	events.append({"type": "select", "id": id})
	return id


func select(id: String) -> String:
	var got: String = loadout.select(id)
	events.append({"type": "select", "id": got})
	return got


## Everything the HUD needs, in one object.
func hud() -> Dictionary:
	var snap: Dictionary = loadout.snapshot()
	snap["crosshair"] = String(loadout.weapon()["mode"]) != "melee"
	snap["aiming"] = aiming
	snap["accuracy"] = float(hits) / float(hits + misses) if hits + misses > 0 else -1.0
	return snap


## Valid **and** still in the tree.
##
## `is_instance_valid` answers the wrong question: a node that has been killed this frame is
## still a valid object while it is already out of the tree, and reading `.global_position` on
## it raises "Condition !is_inside_tree() is true". That aborted the physics step and froze the
## run at the exact moment a collector died mid-chase.
static func _usable(n: Object) -> bool:
	return n != null and is_instance_valid(n) and (n as Node).is_inside_tree()
