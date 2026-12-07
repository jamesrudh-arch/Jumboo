extends RefCounted
## Semantic action -> real animation clip, for the UAL rig family.
##
## Why a separate module: the game's player currently animates a purpose-built 10-clip LEVM rig with
## Portuguese clip names (`parado`, `andar`, `correr`). UAL1/UAL2 ship 43 clips with English names
## and are proven to load and PLAY natively (tools/lab/skin_bench.sh). The gap between "43 clips
## exist" and "the game's combat verbs animate" is a mapping, and this is that mapping, written
## down.
##
## Every clip name here was read out of the actual file by
##   GLTF_ONE=<file> tools/lab/gltf_bench.sh
## not guessed. `gaps()` reports verbs that have NO clip in the library, so missing animation is
## stated as missing rather than quietly mapped to something that merely looks plausible.
##
## What is genuinely absent from UAL and therefore from this map:
##   - kick / kickboxing of any kind
##   - block / guard / parry
##   - clinch, grappling, takedown, ground fighting
## Those are blockers B-12 and the animation gap in docs/BLOCKER_REGISTER.md, not oversights here.

## verb -> clip name in the UAL library
const CLIPS := {
	"idle": "Idle_Loop",
	"walk": "Walk_Loop",
	"jog": "Jog_Fwd_Loop",
	"sprint": "Sprint_Loop",
	"crouch_idle": "Crouch_Idle_Loop",
	"crouch_walk": "Crouch_Fwd_Loop",
	"jump_start": "Jump_Start",
	"jump_loop": "Jump_Loop",
	"jump_land": "Jump_Land",
	"roll": "Roll",
	"punch_jab": "Punch_Jab",
	"punch_cross": "Punch_Cross",
	"hit_chest": "Hit_Chest",
	"hit_head": "Hit_Head",
	"death": "Death01",
	"interact": "Interact",
	"pickup": "PickUp_Table",
	"push": "Push_Loop",
	"sit_enter": "Sitting_Enter",
	"sit_idle": "Sitting_Idle_Loop",
	"sit_exit": "Sitting_Exit",
	"talk_idle": "Idle_Talking_Loop",
	"drive": "Driving_Loop",
	"fix": "Fixing_Kneeling",
	"swim": "Swim_Fwd_Loop",
	"sword_attack": "Sword_Attack",
	"sword_idle": "Sword_Idle",
	"pistol_idle": "Pistol_Idle_Loop",
	"pistol_aim": "Pistol_Aim_Neutral",
	"pistol_shoot": "Pistol_Shoot",
	"pistol_reload": "Pistol_Reload",
}

## The combat verbs the design requires. Mapped where a clip exists; absent where it does not.
const REQUIRED_COMBAT := {
	"punch": "punch_jab",          # exists
	"heavy": "punch_cross",        # exists; a cross is not a real "heavy", see note below
	"kick": "",                    # NO CLIP in UAL
	"block": "",                   # NO CLIP in UAL
	"dodge": "roll",               # roll is the nearest real clip; not a step-out dodge
	"counter": "",                 # NO CLIP in UAL
	"hit_reaction": "hit_chest",   # exists
	"knockdown": "death",          # exists as Death01; there is no separate knockdown clip
	"takedown": "",                # NO CLIP (grappling family entirely absent)
	"clinch": "",                  # NO CLIP
	"ground": "",                  # NO CLIP
}

## Every state player.gd can be in, mapped to the clip that should play for the UAL rig.
const PLAYER_STATES := {
	"idle": "idle",
	"walk": "walk",
	"run": "jog",
	"sprint": "sprint",
	"attack": "punch",
	"dodge": "dodge",
	"interact": "interact",
}


## Resolve a verb to a clip name, or "" if this library has nothing for it.
static func clip_for(verb: String) -> String:
	if REQUIRED_COMBAT.has(verb):
		var sub: String = REQUIRED_COMBAT[verb]
		return String(CLIPS[sub]) if sub != "" and CLIPS.has(sub) else ""
	if CLIPS.has(verb):
		return String(CLIPS[verb])
	# a player state is a layer above a verb
	if PLAYER_STATES.has(verb):
		return clip_for(String(PLAYER_STATES[verb]))
	return ""


## Combat verbs the library genuinely cannot perform. This is the number that matters for A-02/A-03.
static func missing_combat() -> Array:
	var out: Array = []
	for verb in REQUIRED_COMBAT:
		if clip_for(verb) == "":
			out.append(verb)
	return out


## Coverage as a fraction, for honest reporting.
static func coverage() -> Dictionary:
	var total := REQUIRED_COMBAT.size()
	var have := 0
	for verb in REQUIRED_COMBAT:
		if clip_for(verb) != "":
			have += 1
	return {"have": have, "total": total, "pct": 100.0 * float(have) / float(total),
		"missing": missing_combat()}


## All clip names referenced by this map, for validating against a real file.
static func referenced_clips() -> Array:
	var out := {}
	for k in CLIPS:
		out[String(CLIPS[k])] = true
	for v in REQUIRED_COMBAT.values():
		if v != "" and CLIPS.has(v):
			out[String(CLIPS[v])] = true
	var list: Array = out.keys()
	list.sort()
	return list
