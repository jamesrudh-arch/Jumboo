extends RefCounted
## Resolves a semantic action name against the character's ACTUAL clip list.
##
## Why this exists
## ---------------
## `marcus_hero.glb` carries 46 clips named in the Universal Animation Library convention:
## `ual_Idle_Loop`, `ual_Walk_Loop`, `ual_Jog_Fwd_Loop`, `ual_Sprint_Loop`, `ual_Crouch_Idle_Loop`...
##
## Code that asked for `has_animation("Idle")` therefore never matched, silently played nothing, and left the
## character in whatever pose the importer had selected - which is how a crouched combat guard stance ended up
## as the game's default idle. Two different scripts each had their own partial guess at the naming.
##
## The import pipeline renames clips
## --------------------------------
## A second, subtler failure hid behind the first. Godot's glTF importer STRIPS the `_Loop` suffix from
## animation names on import, because in glTF the loop is expressed as an interpolation mode rather than a
## name. So the same asset presents as:
##
##     loaded straight from the .glb  ->  ual_Idle_Loop    (what character_capture.gd saw)
##     loaded through the .import    ->  ual_Idle         (what the running game sees)
##
## The candidate table was written against the first spelling, so in the actual game `resolve("idle")`
## returned "" for every action: Marcus and every NPC stood frozen in the rest A-pose while the code
## looked correct and all 46 clips were present. Any tool that loads the GLB directly (tests, captures,
## the cinematic loader) still saw the un-renamed names, which is exactly why the bug survived - the
## evidence path and the runtime path disagreed.
##
## This resolver therefore normalises both sides before comparing, so it does not care which spelling the
## importer produced. Resolution stays explicit and ordered: the semantic action maps to an ordered list
## of candidates, best first, and the first one present wins. If nothing matches it returns "" and the
## caller must leave the pose alone rather than guessing - silently playing clip 0 (`ual_A_TPose`) is
## worse than playing nothing.

## Semantic action -> candidate clip names, best first. Either spelling is accepted; see _norm().
const CANDIDATES := {
	# Standing still. NOT ual_Crouch_Idle_Loop - that is a combat guard stance, not a neutral idle.
	"idle": ["ual_Idle_Loop", "ual_Idle_Talking_Loop", "Idle"],
	# Conversation beats.
	"talk": ["ual_Idle_Talking_Loop", "ual_Idle_Loop"],
	# Locomotion ladder, slowest to fastest.
	"walk": ["ual_Walk_Loop", "ual_Jog_Fwd_Loop", "ual_Walk_Formal_Loop"],
	"run": ["ual_Jog_Fwd_Loop", "ual_Sprint_Loop", "ual_Walk_Loop"],
	"sprint": ["ual_Sprint_Loop", "ual_Jog_Fwd_Loop"],
	"crouch_walk": ["ual_Crouch_Fwd_Loop", "ual_Crouch_Idle_Loop"],
	# Deliberate crouch, used only where the design calls for it.
	"crouch": ["ual_Crouch_Idle_Loop", "ual_Crouch_Fwd_Loop"],
	# Combat.
	"attack": ["ual_Punch_Jab", "ual_Punch_Cross", "ual_Sword_Attack"],
	"attack_heavy": ["ual_Punch_Cross", "ual_Sword_Attack_RM", "ual_Punch_Jab"],
	"hit": ["ual_Hit_Chest", "ual_Hit_Head"],
	"death": ["ual_Death01"],
	"aim": ["ual_Pistol_Aim_Neutral", "ual_Pistol_Idle_Loop"],
	"shoot": ["ual_Pistol_Shoot"],
	"reload": ["ual_Pistol_Reload"],
	# Traversal.
	"jump_start": ["ual_Jump_Start"],
	"jump": ["ual_Jump_Loop"],
	"land": ["ual_Jump_Land"],
	"roll": ["ual_Roll", "ual_Roll_RM"],
	# Actions.
	"interact": ["ual_Interact"],
	"pickup": ["ual_PickUp_Table", "ual_Fixing_Kneeling"],
	"drive": ["ual_Driving_Loop"],
	"swim": ["ual_Swim_Fwd_Loop", "ual_Swim_Idle_Loop"],
	"push": ["ual_Push_Loop"],
	# Seated.
	"sit": ["ual_Sitting_Idle_Loop"],
	"sit_enter": ["ual_Sitting_Enter"],
	"sit_exit": ["ual_Sitting_Exit"],
}

## Clips that must never be chosen as a rest pose.
const FORBIDDEN_REST := ["ual_A_TPose"]

## Suffixes the glTF importer adds or removes. `_Loop` is dropped; the `_RM` mirror variant is kept.
const STRIPPED_SUFFIXES := ["_Loop"]


## Canonical form for comparison: lowercase, minus a trailing `_Loop`.
## Both `ual_Idle_Loop` and `ual_Idle` normalise to `ual_idle`.
static func _norm(clip: String) -> String:
	var s := clip.to_lower()
	for suffix in STRIPPED_SUFFIXES:
		if s.ends_with(suffix.to_lower()):
			return s.substr(0, s.length() - suffix.length())
	return s


## Returns the clip name to play for `action`, or "" if the rig has nothing suitable.
## The returned name is the spelling that ACTUALLY exists on the player, so it can be passed straight
## to `AnimationPlayer.play()`.
static func resolve(anim: AnimationPlayer, action: String) -> String:
	if anim == null:
		return ""
	var have := anim.get_animation_list()
	# Build a normalised lookup once per call. 46 entries is nothing, and correctness here decides
	# whether the whole cast animates at all.
	var lookup := {}
	for n in have:
		lookup[_norm(String(n))] = String(n)
	var keys: Array = CANDIDATES.get(action, [action])
	for candidate in keys:
		var hit: Variant = lookup.get(_norm(String(candidate)))
		if hit != null:
			return String(hit)
	# Exact match on the raw name as a last resort, still refusing a T-pose.
	if have.has(action) and not FORBIDDEN_REST.has(action):
		return action
	return ""


## Semantic actions the game itself drives every frame; if any of these cannot resolve, Marcus
## stands frozen in the imported rest pose, which is the exact failure this module exists to stop.
const CORE := ["idle", "walk", "run", "attack", "hit", "death", "jump", "land", "interact", "sit"]


## Returns the core actions that this rig cannot satisfy. Empty means every action the gameplay
## code asks for has a real clip behind it.
static func missing_core(anim: AnimationPlayer) -> Array:
	var missing := []
	if anim == null:
		return CORE.duplicate()
	for action in CORE:
		if resolve(anim, action) == "":
			missing.append(action)
	return missing


## Plays `action` if it resolves, and does nothing (loudly) otherwise.
## Returns true when a clip was actually started.
static func play(anim: AnimationPlayer, action: String) -> bool:
	if anim == null:
		return false
	var clip := resolve(anim, action)
	if clip == "":
		push_warning("AnimResolver: no clip for action '%s'" % action)
		return false
	if anim.current_animation != clip:
		anim.play(clip)
	return true
