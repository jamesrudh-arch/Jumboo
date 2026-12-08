extends RefCounted
## Animation LOD scheduler — decides WHICH characters animate this frame, and how well.
##
## WHY THIS IS SEPARATE FROM THE DIRECTOR
##
## Simulation tier and animation level fail for different reasons. Simulation cost scales with the
## number of entities receiving behaviour, and the BudgetGovernor prices it in microseconds per
## entity. Animation cost scales with joints written per frame, which is a fixed per-character cost
## that depends only on distance from the camera. A character 40 m away can be FULL-simulated (it
## still needs a route and collisions) while its animation is REDUCED, and a character 3 m away must
## be FULL-animated even if the governor has demoted it. Coupling the two would make one budget's
## pressure silently degrade the other's quality, so the scheduler never reads `tier` and the
## director never writes `level`.
##
## PHASE STAGGERING
##
## Naive scheduling writes every visible character's pose on the same frame: 24 characters x 67
## joints = 1,608 bone writes landing in one frame and nothing in the next. That produces both a
## frame-time spike and a visible "all heads turn together" artefact. Each character gets a phase
## index, and only characters whose phase matches the frame counter are written; the rest hold their
## pose (which is free — a Skeleton3D keeps its transforms). Phase comes from the entity's own
## spawn order, so two characters standing side by side are offset from each other and their walk
## cycles never line up.
##
## Nothing here is a fixed capacity. The budget is expressed in pose writes per frame and is derived
## from the governor's measured frame cost, so a faster device animates more at FULL and a
## slower one trades distance before it trades frame rate.

const SkinnedCharacter = preload("res://sim/skinned_character.gd")

## Distance bands, in metres. These are rendering decisions, not simulation ones.
const FULL_DISTANCE := 16.0
const REDUCED_DISTANCE := 45.0

var enabled := true
## Pose writes this scheduler may spend per frame. Set by the director from measured cost; 0 means
## unthrottled, which is what the headless tests use so measurements are not masked by the throttle.
var pose_budget := 0
var stats := {
	"full": 0,
	"reduced": 0,
	"static": 0,
	"written": 0,
	"skipped": 0,
	"budget_cuts": 0,
}
## Rotating cursor for phase staggering when the budget is tight.
var _cursor := 0
var _frame := 0



## Assigns an animation level from distance alone. Deliberately ignores simulation tier.
func level_for(distance: float) -> int:
	if distance <= FULL_DISTANCE:
		return SkinnedCharacter.AnimLevel.FULL
	if distance <= REDUCED_DISTANCE:
		return SkinnedCharacter.AnimLevel.REDUCED
	return SkinnedCharacter.AnimLevel.STATIC


## Chooses a clip from the character's ground speed and the clip set it actually has.
##
## Locomotion is selected by measured speed rather than by asking the simulation what the entity
## intends to do. That matters because a character's animation must match the metres it actually
## covers per second, or the feet slide. If the rig lacks the ideal clip, the nearest one is
## used rather than nothing.
func clip_for(speed: float, sc) -> String:
	var has := func(n: String) -> bool: return sc.has_clip(n)
	if speed > 4.0:
		for n in ["Sprint_Loop", "Jog_Fwd_Loop", "run", "Run", "Walk_Loop"]:
			if has.call(n):
				return n
	elif speed > 0.15:
		for n in ["Walk_Loop", "Walk_Formal_Loop", "Walk", "walk", "Jog_Fwd_Loop"]:
			if has.call(n):
				return n
	for n in ["Idle_Loop", "Idle_Talking_Loop", "Idle_Torch_Loop", "idle", "Idle", "parado"]:
		if has.call(n):
			return n
	if sc.rig != null and sc.rig.clip_names.size() > 0:
		return sc.rig.clip_names[0]
	return ""


## Advances every scheduler-managed character once for this frame.
##
## `entries` is an Array of {sc, distance, speed, phase}. Returning the table for inspection is what
## makes the scheduling decision testable instead of implied.
func update(entries: Array, delta: float) -> Dictionary:
	_frame += 1
	stats["full"] = 0
	stats["reduced"] = 0
	stats["static"] = 0
	stats["written"] = 0
	stats["skipped"] = 0
	stats["budget_cuts"] = 0
	if not enabled:
		return stats

	# Cheapest first, so a tight budget starves the characters nobody can see. Sorting by distance
	# also makes the cut deterministic rather than dependent on Dictionary iteration order.
	entries.sort_custom(func(a, b): return float(a["distance"]) < float(b["distance"]))
	var jcount := 0
	for e in entries:
		var sc = e["sc"]
		if sc == null:
			continue
		var lvl: int = level_for(float(e["distance"]))
		sc.set_anim_level(lvl)
		match lvl:
			SkinnedCharacter.AnimLevel.FULL:
				stats["full"] = int(stats["full"]) + 1
			SkinnedCharacter.AnimLevel.REDUCED:
				stats["reduced"] = int(stats["reduced"]) + 1
			_:
				stats["static"] = int(stats["static"]) + 1
				stats["skipped"] = int(stats["skipped"]) + 1
				# A STATIC character writes no poses, but it still has to be GIVEN a clip and its first
				# pose: the bind pose of every rig here is a T-pose, so a character that was never posed
				# stands with its arms straight out. It costs one write, once, and is then frozen.
				_sc_play(sc, float(e.get("speed", 0.0)))
				if not sc.has_pose():
					sc.write_first_pose()
					stats["written"] = int(stats["written"]) + sc.poses_written
				continue
		_sc_play(sc, float(e.get("speed", 0.0)))
		# Phase stagger: only one character in every STRIDE_FRAMES group writes on a given frame.
		# The group size is the number of phases the caller distributed.
		var phase: int = int(e.get("phase", 0))
		var groups: int = int(e.get("groups", 1))
		# A character that has never written a pose is in the rig's T-pose, so it is advanced before the
		# stagger can skip it. Measured on the live crowd: 55 characters bound, the stagger letting about
		# one group through per frame, and not one character had a pose - the whole street stood with its
		# arms straight out. The stagger spreads the cost of ONGOING animation; it must not withhold a
		# character's first frame.
		if not sc.has_pose():
			sc.advance(delta)
			jcount += sc.poses_written
			stats["written"] = int(stats["written"]) + sc.poses_written
			continue
		if groups > 1 and (phase + _frame) % groups != 0:
			stats["skipped"] = int(stats["skipped"]) + 1
			continue
		if int(pose_budget) > 0 and jcount >= int(pose_budget):
			stats["budget_cuts"] = int(stats["budget_cuts"]) + 1
			stats["skipped"] = int(stats["skipped"]) + 1
			continue
		sc.advance(delta)
		jcount += sc.poses_written
		stats["written"] = int(stats["written"]) + sc.poses_written
	return stats


func _sc_play(sc, speed: float) -> void:
	var want := clip_for(speed, sc)
	if want != "" and sc.current != want:
		sc.play(want)


## Convenience for callers that have views rather than entries: builds the entry array from
## a dictionary of entity id -> view, using the view's own character when it has one.
func entries_from_views(views: Dictionary, origin: Vector3) -> Array:
	var out: Array = []
	var n: int = views.size()
	var i := 0
	for id in views:
		var v = views[id]
		if v == null or v.character == null:
			i += 1
			continue
		var d: float = origin.distance_to(v.global_position)
		out.append({"sc": v.character, "distance": d, "speed": v.current_speed(),
			"phase": i, "groups": n})
		i += 1
	return out
