extends CharacterBody3D
## A visible body for one entity record.
##
## This is the middle layer of the architecture:
##
##     EntityRegistry   persistent identity and state   (survives everything)
##     EntityView       this file — what you can see    (pooled, cheap, re-parentable)
##     EntityDirector   decides tiers and binds views   (the governor's hands)
##
## A view is deliberately the cheapest body that is still a real body: a CharacterBody3D with a
## capsule collider and three primitive meshes, with geometry built **once per kind** and shared
## between every view of that kind through `Kit`'s cached mesh/material path. That sharing is what
## lets 250 pedestrians exist where 6 used to be capped: the per-view cost is a node and a collider,
## not a mesh, a material and a skin.
##
## Views are pooled. `release()` hides the view, parks it out of the way and drops it back on the
## director's stack; `bind()` reuses it for another record. Identity lives in the record, never in
## the view, so rebinding is not identity loss — the record keeps its id, position and state
## across any number of binds, and `Entity.activations` counts them.

const Kit = preload("res://core/kit.gd")
const Kind = preload("res://sim/entity_kind.gd")
const SkinnedCharacter = preload("res://sim/skinned_character.gd")

## Which models a pedestrian may appear as, and the chance weight of each. A pedestrian is never a
## primitive: `attach_character()` swaps the placeholder body for a real skinned human as soon as a
## model is available. The primitive stays only for kinds with no rig (vehicles) and as a marker when
## the character library cannot be loaded at all.
##
## TWO rigs ship. The other two are excluded for two DIFFERENT reasons, and both reasons are measured
## rather than assumed, because "the rig loads" is not the acceptance bar - a pedestrian has to survive
## a rendered frame.
##
##   readyplayer  ships. 10 surfaces, 7 base-colour textures, modelled head, beard, teeth and eyes.
##                Correct arm posture through the walk: measured -10..+9 deg of upper-arm elevation.
##   michelle     ships. 1 textured 512x512 surface, athletic human body. Measured -5..+17 deg.
##
##   xbot         EXCLUDED - APPEARANCE. A stylised balloon-headed android: two untextured surfaces,
##                no facial texture, no clothing geometry. It is not a human pedestrian. It passes
##                every integrity check, which is exactly why this is recorded as a decision and
##                asserted by a test rather than left to be re-litigated.
##
##   soldier      INCLUDED - ANIMATION IS NOW CORRECT. It previously held its left upper arm at
##                60..75 deg of elevation for the whole walk cycle instead of swinging. B-21: its
##                `LeftShoulder` rest frame was the only bilaterally asymmetric bone in the pack -
##                180 deg about the (1,1,0)/sqrt2 diagonal while its right partner was 180 deg about Z,
##                so the retargeted rotation delta arrived a half-turn out on that one arm. The rest
##                frame is repaired at the asset level by `tools/pipeline/repair_rest_frames.py`, which
##                derives the correction from the bind space and preserves every joint position
##                exactly, so the skin bind follows automatically. Both arms now measure -69..-62 with
##                1 deg of left/right asymmetry. Rendered evidence:
##                `docs/evidence/milestone2_visual/shot-b21_soldier_phases.png` (before) and
##                `shot-b21_soldier_phases_after.png` (after).
##
## The one excluded rig stays in `tests/skin_extent_check.gd` and the B-17/B-19 audits, so their geometry
## stays measured and a regression is still caught. Only their participation in the crowd changes.
##
## ReadyPlayerMe is weighted heavily because it is the only shipped rig with a modelled face, so a
## close-up has a readable face most of the time.
const CHARACTER_MODELS := ["readyplayer", "readyplayer", "readyplayer", "michelle", "soldier"]

static var _model_paths: Dictionary = {}

static var _shared: Dictionary = {}

var entity_id: String = ""
var kind: int = Kind.Kind.PEDESTRIAN
var tier: int = Kind.Tier.DORMANT
var bound := false
## Waypoints reached since bind. Tests read this to prove a body walked rather than teleported.
var reached := 0

## The skinned human that replaces the primitive meshes, or null for kinds without a rig.
var character = null
var _char_model := ""
## Metres per second this view travelled last frame. The scheduler picks clips from measured motion,
## not from intent, so animation and ground speed stay matched.
var _last_speed := 0.0
var _shape: CollisionShape3D = null
var _body_mesh: MeshInstance3D = null
var _head_mesh: MeshInstance3D = null
var _route: Array[Vector3] = []
var _route_index := 0
var _speed := 1.4
var _gravity := 22.0
var _tick_carry := 0.0


## Shared geometry per kind. Built on first use and reused by every view of that kind, which is the
## difference between "each pedestrian allocates a material" and "the world allocates six".
static func _assets(k: int) -> Dictionary:
	if _shared.has(k):
		return _shared[k]
	var coat := Color(0.30, 0.32, 0.38)
	var head := Color(0.62, 0.52, 0.44)
	var body: Mesh = Kit.cylinder_mesh(0.28, 1.2, 10)
	var skull: Mesh = Kit.sphere_mesh(0.16)
	var body_h := 0.95
	var head_h := 1.68
	var cap_r := 0.3
	var cap_h := 1.75
	match k:
		Kind.Kind.ENEMY, Kind.Kind.FACTION:
			coat = Color(0.34, 0.16, 0.18)
			cap_r = 0.32
		Kind.Kind.ANIMAL:
			coat = Color(0.24, 0.20, 0.17)
			body = Kit.box_mesh(Vector3(0.34, 0.5, 0.9))
			body_h = 0.45
			skull = Kit.sphere_mesh(0.13)
			head_h = 0.62
			cap_r = 0.25
			cap_h = 0.7
		Kind.Kind.VEHICLE:
			coat = Color(0.20, 0.22, 0.26)
			body = Kit.box_mesh(Vector3(1.8, 0.9, 4.2))
			body_h = 0.75
			skull = null
			cap_r = 0.9
			cap_h = 0.9
	var d := {
		"body": body,
		"head": skull,
		"coat": Kit.mat(coat, 0.9),
		"skin": Kit.mat(head, 0.85),
		"body_h": body_h,
		"head_h": head_h,
		"cap_r": cap_r,
		"cap_h": cap_h,
	}
	_shared[k] = d
	return d


func _ready() -> void:
	if _body_mesh == null:
		_build()
	set_physics_process(false)


func _build() -> void:
	var a := _assets(kind)
	_body_mesh = MeshInstance3D.new()
	_body_mesh.name = "Body"
	_body_mesh.mesh = a["body"]
	_body_mesh.material_override = a["coat"]
	_body_mesh.position = Vector3(0, float(a["body_h"]), 0)
	add_child(_body_mesh)
	if a["head"] != null:
		_head_mesh = MeshInstance3D.new()
		_head_mesh.name = "Head"
		_head_mesh.mesh = a["head"]
		_head_mesh.material_override = a["skin"]
		_head_mesh.position = Vector3(0, float(a["head_h"]), 0)
		add_child(_head_mesh)
	_shape = CollisionShape3D.new()
	_shape.name = "Collider"
	var cap := CapsuleShape3D.new()
	cap.radius = float(a["cap_r"])
	cap.height = float(a["cap_h"])
	_shape.shape = cap
	_shape.position = Vector3(0, float(a["cap_h"]) * 0.5, 0)
	add_child(_shape)


## Ground speed measured from the last simulation step, in metres per second.
func current_speed() -> float:
	return _last_speed


## A stable per-entity colour, derived from the same id hash as the model choice so a given person
## keeps the same coat across every bind/resolve cycle. Appearance is part of persistent identity.
static func tint_for(id: String) -> Color:
	var h := 0
	for i in id.length():
		h = (h * 131 + id.unicode_at(i)) & 0x7fffffff
	# Skin and cloth live in different ranges: a warm base keeps the palette from looking like a
	# random-number generator while still giving every person a distinct tone.
	var skin_tone := Color(0.92, 0.85, 0.80).lerp(Color(0.62, 0.47, 0.36), float(h % 100) / 100.0)
	var cloth := Color(0.55, 0.58, 0.68).lerp(Color(0.72, 0.60, 0.42), float((h / 100) % 100) / 100.0)
	return Color(skin_tone.r * 0.35 + cloth.r * 0.65, skin_tone.g * 0.35 + cloth.g * 0.65,
		skin_tone.b * 0.35 + cloth.b * 0.65)


## Picks a model for this view from a stable per-entity choice, so a given entity always looks the
## same across bind/resolve cycles (persistent identity includes appearance).
static func model_for(id: String) -> String:
	if id == "":
		return ""
	var h := 0
	for i in id.length():
		h = (h * 31 + id.unicode_at(i)) & 0x7fffffff
	return CHARACTER_MODELS[h % CHARACTER_MODELS.size()]


## Swaps the primitive body for a real skinned character. Returns false when no model could be
## loaded, in which case the primitive stays visible rather than leaving an invisible entity.
func attach_character(model: String) -> bool:
	if model == "":
		return false
	var path := "res://assets_skinned/%s.levmsk" % model
	# A model that failed once is not retried every bind; but it must be loaded EXACTLY once when it
	# succeeds. An earlier version called load_file() twice (once to probe, once to use) and threw the
	# first instance away without freeing it. That instance's Skeleton3D and MeshInstance3D nodes were
	# built but never entered the tree, so nothing could free them: the dummy renderer reported
	# "Pages in use exist at exit in PagedAllocator<GeometryInstanceDummy>" for every bind.
	if _model_paths.has(path) and not bool(_model_paths[path]):
		return false
	var sc = SkinnedCharacter.load_file(path)
	if sc == null:
		push_warning("LEVMSK: could not attach character '%s'" % path)
		_model_paths[path] = false
		return false
	_model_paths[path] = true
	character = sc
	_char_model = model
	sc.tint = tint_for(String(entity_id))
	# Give the rig its first pose HERE rather than leaving it to the animation scheduler. Until a pose
	# is written the skeleton is in the rig's bind pose, which for every rig in this library is a T-pose
	# with the arms straight out, so a character that is bound but not yet scheduled is a scarecrow. A
	# pedestrian is often bound well before it animates (and some are bound by a render pass that the
	# animation scheduler never sees), so the bind itself must produce a plausible standing figure.
	var stand: String = sc.idle_clip()
	if stand != "":
		sc.play(stand)
		sc.write_first_pose()
	add_child(sc.root)
	# The character is authored standing on its own origin with +Z forward, which is exactly the
	# view's convention, so no correction transform is needed.
	sc.root.position = Vector3.ZERO
	# Primitive geometry is a placeholder. Once a real human is bound, drawing a capsule inside it
	# would be a floating primitive, so it is removed from the visible set.
	if _body_mesh != null:
		_body_mesh.visible = false
	if _head_mesh != null:
		_head_mesh.visible = false
	return true


## Rebinds this view to a record. Returns false if the view could not be prepared.
func bind(e) -> bool:
	entity_id = e.id
	kind = e.kind
	var a := _assets(kind)
	if _body_mesh != null and _body_mesh.mesh != a["body"]:
		# Pooled view changed kind: swap geometry references, never rebuild nodes.
		_body_mesh.mesh = a["body"]
		_body_mesh.material_override = a["coat"]
		_body_mesh.position = Vector3(0, float(a["body_h"]), 0)
		var cap := _shape.shape as CapsuleShape3D
		cap.radius = float(a["cap_r"])
		cap.height = float(a["cap_h"])
		_shape.position = Vector3(0, float(a["cap_h"]) * 0.5, 0)
		_head_mesh.visible = a["head"] != null
		if a["head"] != null:
			_head_mesh.mesh = a["head"]
			_head_mesh.position = Vector3(0, float(a["head_h"]), 0)
	if kind == Kind.Kind.PEDESTRIAN:
		attach_character(model_for(String(e.id)))
	elif _body_mesh != null:
		_body_mesh.visible = true
		if _head_mesh != null:
			_head_mesh.visible = true
	_route = e.route.duplicate()
	_route_index = e.route_index
	_speed = e.speed
	_tick_carry = 0.0
	reached = 0
	global_position = e.position
	_snap_to_ground()
	visible = true
	bound = true
	set_physics_process(true)
	e.spawned = true
	e.activations += 1
	return true


## Releases the view for reuse. Identity is untouched: the record keeps everything that matters.
func release() -> void:
	bound = false
	entity_id = ""
	visible = false
	set_physics_process(false)
	# The character is a whole Skeleton3D plus MeshInstance3D subtree. Leaving it parented to a parked
	# pooled view leaked every character ever built: the dummy renderer reported "Pages in use exist at
	# exit in PagedAllocator<GeometryInstanceDummy>", which is exactly these nodes never being freed.
	_detach_character()
	# Park far below the world so a stale transform can never be seen or collided with.
	global_position = Vector3(0.0, -5000.0, 0.0)
	velocity = Vector3.ZERO


func _detach_character() -> void:
	if character != null:
		character.free_scene()
	character = null
	_char_model = ""
	if _body_mesh != null:
		_body_mesh.visible = true
	if _head_mesh != null:
		_head_mesh.visible = true


func set_tier(t: int) -> void:
	tier = t
	if not bound:
		return
	# Physics is the expensive half of a body, so it is switched off below REDUCED. A BACKGROUND
	# or DORMANT entity still exists, still has its record, and still reports a position.
	set_physics_process(t <= Kind.Tier.REDUCED)


# ---------------------------------------------------------------- simulation

## Called by the director only for FULL and REDUCED views.
func simulate(delta: float) -> void:
	if not bound or _route.size() < 2:
		return
	if tier == Kind.Tier.REDUCED:
		# Reduced tier integrates at a quarter rate and skips collision: cheap motion that still
		# advances the entity along its route instead of freezing it.
		_tick_carry += delta
		if _tick_carry < 0.25:
			return
		delta = _tick_carry
		_tick_carry = 0.0
		_step_route(delta, false)
		return
	_step_route(delta, true)


func _step_route(delta: float, collide: bool) -> void:
	var target := _route[_route_index]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 1.0:
		_route_index = (_route_index + 1) % _route.size()
		reached += 1
		_last_speed = 0.0
		# A body standing on its target still has to obey gravity. Returning here without settling is
		# what left bodies hovering 5 cm above the pavement, never `is_on_floor()`: measured 6 of 16
		# pedestrians in the integrated world.
		_settle(delta, collide)
		return
	var dir := to.normalized()
	velocity.x = dir.x * _speed
	velocity.z = dir.z * _speed
	rotation.y = atan2(-dir.x, -dir.z)
	_last_speed = _speed
	if not collide:
		var next := global_position + velocity * delta
		next.y = global_position.y
		global_position = next
		return
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


## Drops the body onto the pavement the moment it is bound, with a ray rather than by waiting for
## gravity. A record's y is a datum (0.05 above the slab), so a freshly bound body starts a few
## centimetres up and needs several frames to settle; a check taken inside that window sees a body
## that is not `is_on_floor()`. Snapping makes binding atomic: it is in the world or it is not,
## no ground, which is then a placement bug and not a timing artefact.
func _snap_to_ground() -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var from := global_position + Vector3(0.0, 2.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0.0, 6.0, 0.0))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		global_position.y = (hit["position"] as Vector3).y
		velocity = Vector3.ZERO


## Gravity and ground contact with no horizontal motion.
func _settle(delta: float, collide: bool) -> void:
	if not collide:
		return
	velocity.x = 0.0
	velocity.z = 0.0
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


## Where this view currently is, for the director to write back into the record.
func current_position() -> Vector3:
	return global_position
