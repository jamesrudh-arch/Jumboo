extends RefCounted

## Game feel. The difference between a game that has combat and a game that
## *feels* like combat is almost entirely in this file.
##
## Ported from `game_web/src/feel.js`. Four independent channels, because a single
## "screen shake on shot" is the thing everyone builds first and it is not enough:
##
##   shake    — camera translate + rotate, with per-weapon trauma and a spring
##              back to zero, so heavy weapons are felt and pistols are not
##   haptics  — device vibration on the phone, scaled by the same trauma so both agree
##   hitstop  — the simulation freezes for 30–80 ms on a melee connect, which is
##              where the sense of impact comes from rather than damage numbers
##   decals   — impact marks with a bounded budget, so a firefight leaves a mark
##              on the street and the frame budget stays honest
##
## Everything is state plus a `tick(dt)`: no timers, no globals. A test can drive
## it deterministically and a renderer only has to read it.

## Per-weapon feel profile. Trauma is 0..1 shaken per use.
const FEEL := {
	"fists": {"trauma": 0.16, "hitstop": 0.055, "rumble": 0.35, "flash": 0.0},
	"knife": {"trauma": 0.12, "hitstop": 0.07, "rumble": 0.3, "flash": 0.0},
	"pistol": {"trauma": 0.24, "hitstop": 0.02, "rumble": 0.45, "flash": 0.5},
	"pistolSilencer": {"trauma": 0.1, "hitstop": 0.015, "rumble": 0.2, "flash": 0.22},
	"uzi": {"trauma": 0.17, "hitstop": 0.012, "rumble": 0.4, "flash": 0.42},
	"shotgun": {"trauma": 0.55, "hitstop": 0.05, "rumble": 0.85, "flash": 0.95},
	"sniper": {"trauma": 0.62, "hitstop": 0.06, "rumble": 0.9, "flash": 1.0},
	"machinegun": {"trauma": 0.22, "hitstop": 0.014, "rumble": 0.55, "flash": 0.6},
	"flamethrower": {"trauma": 0.12, "hitstop": 0.0, "rumble": 0.3, "flash": 0.8},
	"rocketlauncher": {"trauma": 1.0, "hitstop": 0.08, "rumble": 1.0, "flash": 1.0},
	"blaster": {"trauma": 0.2, "hitstop": 0.02, "rumble": 0.35, "flash": 0.7},
	"grenade": {"trauma": 0.5, "hitstop": 0.05, "rumble": 0.7, "flash": 0.6},
}

var trauma := 0.0
var decay := 1.9
var max_offset := 0.42
var max_roll := 0.055
var time := 0.0
var offset := Vector3.ZERO
var roll := 0.0


func add(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)


## Deterministic stand-in for noise: two incommensurate sines. Reproducible in
## tests and smooth enough that the camera does not strobe.
static func wobble(t: float, seed: float) -> float:
	return sin(t * 37.1 + seed) * 0.6 + sin(t * 19.7 + seed * 2.3) * 0.4


func tick(dt: float) -> void:
	time += dt
	trauma = maxf(0.0, trauma - decay * dt)
	# The *offset* is trauma squared, which is what makes a big hit read as
	# violent and a small one read as barely there.
	var s := trauma * trauma
	offset = Vector3(
		wobble(time, 0.0) * max_offset * s,
		wobble(time, 1.7) * max_offset * s * 0.7,
		wobble(time, 3.1) * max_offset * s * 0.45)
	roll = wobble(time, 5.3) * max_roll * s

var hitstop_remaining := 0.0


## Freeze the simulation while the camera keeps moving. Short, and only on
## connects, so it reads as weight rather than as a stutter.
func trigger_hitstop(seconds: float) -> void:
	# Take the longest, never the sum: stacked hits would lock the game.
	if seconds > hitstop_remaining:
		hitstop_remaining = seconds


func is_hitstopped() -> bool:
	return hitstop_remaining > 0.0


## Consume dt; returns the time the simulation is allowed to advance.
func consume(dt: float) -> float:
	if hitstop_remaining <= 0.0:
		return dt
	var used := minf(dt, hitstop_remaining)
	hitstop_remaining -= used
	return maxf(0.0, dt - used)


var muzzle_lit := 0.0
var muzzle_strength := 0.0
var decals: Array = []
const DECAL_MAX := 64
var _decal_next := 0
var events: Array = []


## A decal budget is a real constraint: unbounded marks will kill the frame
## budget of a phone before the enemy does, so this ring-buffers and recycles.
func add_decal(decal: Dictionary) -> void:
	var item := {"kind": "bullet", "size": 0.12, "life": 30.0, "age": 0.0}
	item.merge(decal, true)
	if decals.size() < DECAL_MAX:
		decals.append(item)
	else:
		decals[_decal_next % DECAL_MAX] = item
	_decal_next = (_decal_next + 1) % DECAL_MAX


## The single entry point the world calls when a weapon is used.
func on_use(weapon: Dictionary, hit: Dictionary = {}, scale: float = 1.0) -> void:
	var feel: Dictionary = FEEL.get(String(weapon["id"]), FEEL["pistol"])
	add(float(feel["trauma"]) * scale)
	muzzle_lit = 0.055
	muzzle_strength = float(feel["flash"])
	# The rumble table has been here since this file was written and was never read - the value
	# was computed and thrown away, so the game has never vibrated once. Every weapon now
	# drives the device motor, scaled by the same trauma as the shake so the hand and the eye
	# agree about how heavy a shot is.
	_rumble(float(feel.get("rumble", 0.3)) * scale, float(feel.get("rumble_ms", 0.0)))
	if not hit.is_empty():
		trigger_hitstop(float(feel["hitstop"]))
		if bool(hit.get("armoured", false)):
			add_decal({"kind": "spark", "size": 0.06, "life": 3.0})
		else:
			add_decal({"kind": "blood", "size": 0.1 + minf(0.2, float(hit.get("damage", 0)) / 400.0), "life": 22.0})
	events.append({"type": "impact" if not hit.is_empty() else "shot", "weapon": weapon["id"]})
	while events.size() > 32:
		events.pop_front()


## Device vibration.
##
## `Input.vibrate_handheld` is a no-op on desktop and in the browser, which is why this could
## look like it worked while doing nothing. It is called unconditionally and the intensity is
## derived from the same number as the screen shake, so on a phone the two agree.
##
## Duration matters as much as strength: a 40 ms buzz on every round of an automatic weapon
## merges into one continuous vibration, which is exactly right for a machine gun and exactly
## wrong for a pistol. Heavier weapons get longer motors.
var _rumble_until := 0.0
var _rumble_strength := 0.0

func _rumble(strength: float, extra_ms: float = 0.0) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if strength <= 0.02:
		return
	# A light weapon buzzes briefly; a shotgun or a launcher holds the motor for longer.
	var ms := int(35.0 + 90.0 * strength + extra_ms)
	Input.vibrate_handheld(ms, strength)
	_rumble_until = maxf(_rumble_until, time + ms / 1000.0)
	_rumble_strength = maxf(_rumble_strength, strength)


## Vibration for things that are not a weapon: landing, being hit, a car backfiring.
func buzz(strength: float, ms: int = 60) -> void:
	Input.vibrate_handheld(ms, clampf(strength, 0.0, 1.0))


## An explosion somewhere else: shake without a muzzle flash.
func on_blast(distance: float = 0.0) -> void:
	var falloff := maxf(0.0, 1.0 - distance / 30.0)
	if falloff <= 0.0:
		return
	add(0.9 * falloff)
	_rumble(0.95 * falloff, 120.0)
	add_decal({"kind": "scorch", "size": 1.2, "life": 40.0})


func tick_decal_life(dt: float) -> void:
	for d in decals:
		d["age"] = float(d["age"]) + dt
	var keep := []
	for d in decals:
		if float(d["age"]) < float(d["life"]):
			keep.append(d)
	decals = keep
