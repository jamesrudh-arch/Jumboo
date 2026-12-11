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
## One table, one resolver, used by every actor. Resolution is explicit and ordered: the semantic action maps
## to an ordered list of candidate clips, most appropriate first, and the first one present wins.
##
## If nothing matches, the resolver returns "" and the caller must leave the pose alone rather than guessing -
## silently playing clip 0 (`ual_A_TPose`) is worse than playing nothing.

## Semantic action -> candidate clip names, best first.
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


## Returns the clip name to play for `action`, or "" if the rig has nothing suitable.
static func resolve(anim: AnimationPlayer, action: String) -> String:
	if anim == null:
		return ""
	var have := anim.get_animation_list()
	var keys: Array = CANDIDATES.get(action, [action])
	for candidate in keys:
		if have.has(candidate):
			return candidate
	# Exact match on the raw name as a last resort, still refusing a T-pose.
	if have.has(action) and not FORBIDDEN_REST.has(action):
		return action
	return ""


## Plays `action` if it resolves, and does nothing (loudly) otherwise.
## Returns true when a clip was actually started.
static func play(anim: AnimationPlayer, action: String) -> bool:
	if anim == null:
		return false
	var clip := resolve(anim, action)
	if clip == "":
		push_warning("Anim: no clip for '%s'; have %d clips" % [action, anim.get_animation_list().size()])
		return false
	if anim.current_animation != clip:
		anim.play(clip)
	return true


## True when the rig can satisfy every rest-pose action; used by the character audit.
static func missing_core(anim: AnimationPlayer) -> Array:
	var missing := []
	for action in ["idle", "walk", "run", "attack", "hit", "death", "interact"]:
		if resolve(anim, action) == "":
			missing.append(action)
	return missing
