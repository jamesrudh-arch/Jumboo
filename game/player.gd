extends CharacterBody3D

## Marcus, in the street.
##
## The body is a realistic scanned human: `man-rigged` (the scan mapped to Marcus
## by `docs/THE_CAST_AS_IT_EXISTS.md`), retargeted with CC0 clips and cooked to
## 66k triangles at a 1024 atlas by `tools/retarget_animations.py`. Nothing
## low-poly is used for a person.
##
## Movement is camera-relative and works from a phone thumbstick and from WASD
## without either knowing about the other. The camera is third-person over the
## shoulder; combat aims down the shoulder axis, which is why `aim_point()` exists
## and nothing guesses a direction from an animation pose.

signal health_changed(health: float, maximum: float)
signal died
signal weapon_changed(weapon: Dictionary)

const Arsenal = preload("res://combat/arsenal.gd")
const Loadout = preload("res://combat/loadout.gd")
const Resolver = preload("res://combat/resolver.gd")

## Weapon id to bank entry. A lookup, not a `match`: the arsenal already names every weapon,
## and duplicating that list in a second `match` is how the two drift apart.
const WEAPON_SFX := {
	"fists": "melee_swing",
	"knife": "knife_swing",
	"pistol": "gun_pistol",
	"pistolSilencer": "gun_silenced",
	"uzi": "gun_uzi",
	"shotgun": "gun_shotgun",
	"sniper": "gun_sniper",
	"machinegun": "gun_mg",
	"flamethrower": "gun_mg",
	"rocketlauncher": "gun_shotgun",
	"blaster": "gun_uzi",
	"grenade": "gun_pistol",
}
const Feel = preload("res://combat/feel.gd")
const BodyFactory = preload("res://combat/body_factory.gd")

@export var walk_speed := 2.6
@export var run_speed := 5.4
@export var crouch_speed := 1.3
@export var acceleration := 14.0
@export var jump_velocity := 5.2
@export var gravity := 22.0
@export var mouse_sensitivity := 0.0022
@export var touch_look_sensitivity := 0.004
@export_group("Camera")
@export var camera_distance := 5.2
@export var camera_height := 2.35
@export var camera_shoulder := 0.45
@export var camera_pitch_min := -0.9
@export var camera_pitch_max := 0.55

var model: Node3D = null
var anim: AnimationPlayer = null
var clips: Dictionary = {}
var _current_clip := ""

var camera: Camera3D = null
var camera_yaw := 0.0
var camera_pitch := -0.16

var health := 100.0
var max_health := 100.0
var down := false
var crouching := false
var sprinting := false
var _locomotion := "idle"

## The car this player is sitting in, or null. Set by `driveable_car.gd`.
var vehicle: Node3D = null
## Where the interact prompt would put them: the nearest car door, if any.
var nearby_vehicle: Node3D = null
var _enter_held := false

var loadout: Loadout = null
var resolver: Resolver = null
var feel: Feel = null
var weapon_view: Node3D = null

var move_vector := Vector2.ZERO
var look_vector := Vector2.ZERO
var touch_move := Vector2.ZERO
var touch_look := Vector2.ZERO
var control_enabled := true
var _auto_fire := false
var _fire_held := false
var spawn_point := Vector3.ZERO


func _ready() -> void:
	# Layer 1 is the world: the street floor, kerbs and building shells. Explicit
	# values rather than defaults, because "the player falls through the floor" is
	# almost always a mask that excludes the thing it is standing on.
	collision_layer = 2
	collision_mask = 1
	spawn_point = Vector3(global_position.x, 0.15, global_position.z)
	global_position = spawn_point
	loadout = Loadout.new(0)
	resolver = Resolver.new()
	feel = Feel.new()
	resolver.setup(self, loadout, feel)
	_build_body()
	_build_camera()
	_build_weapon_view()
	weapon_changed.emit(loadout.weapon())


func _build_body() -> void:
	var holder := BodyFactory.spawn_scan("marcus")
	if holder.get_child_count() > 0:
		model = holder.get_child(0) as Node3D
		# The scanned rig faces +Z (Blender's forward), so a body on a Godot-stage
		# character looks away from the camera. Turning the model is bookkeeping, not
		# a fix for a bad scan.
		(model as Node3D).rotation.y = PI
		# spawn_scan hands back a wrapper so callers can position a body before it is
		# in the tree; the body itself still belongs to that wrapper. Adding a node
		# that already has a parent fails, and the failure is quiet enough to leave the
		# player as an invisible capsule, so detach first.
		holder.remove_child(model)
		add_child(model)
		anim = BodyFactory.find_animation_player(model)
		if anim:
			clips = _map_clips(anim.get_animation_list())
			_play_state("idle")
	if model == null:
		# No glTF in this build: a readable placeholder rather than an invisible
		# player. It is obviously a placeholder, which is honest.
		var mesh := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.32
		capsule.height = 1.8
		mesh.mesh = capsule
		mesh.position.y = 0.9
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("8B9B9B")
		mesh.material_override = mat
		add_child(mesh)


## Retargeted clips are named plainly ("walk", "idle", "shoot"); the imported
## scan's own two clips are "walk_Armature" and "run_Armature". Both map.
func _map_clips(names: Array) -> Dictionary:
	var out := {}
	for n in names:
		var s := String(n).to_lower()
		var bar := s.find("|")
		if bar >= 0:
			s = s.substr(bar + 1)
		for suffix in ["_armature", "_rig"]:
			if s.ends_with(suffix):
				s = s.substr(0, s.length() - suffix.length())
		out[s] = String(n)
	return out


func _play_state(state_name: String) -> void:
	var key := state_name
	var clip := String(clips.get(key, ""))
	if clip == "":
		# Fall back rather than freeze: a missing shoot clip is not a reason to
		# stand still.
		match key:
			"jog": clip = String(clips.get("run", ""))
			"sprint": clip = String(clips.get("run", ""))
			"shoot": clip = String(clips.get("pistol_idle", ""))
			"punch": clip = String(clips.get("idle", ""))
			"hit": clip = String(clips.get("idle", ""))
			_: clip = String(clips.get("idle", ""))
	if clip == "" or anim == null:
		return
	if clip == _current_clip and state_name in ["idle", "walk", "jog", "sprint", "crouch_walk", "pistol_idle"]:
		return
	_current_clip = clip
	var a := anim.get_animation(clip)
	if a:
		a.loop_mode = Animation.LOOP_LINEAR if state_name in [
			"idle", "walk", "jog", "sprint", "crouch_idle", "crouch_walk",
			"pistol_idle", "talking"] else Animation.LOOP_NONE
	anim.play(clip)


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "PlayerCamera"
	# 72 degrees, not 62: a phone held in landscape at arm's length subtends a wider angle
	# than a monitor, and a narrow FOV in that format reads as looking through a drainpipe.
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 400.0
	# Top-level so the follow camera does not inherit the body's yaw: the player
	# turns to face movement and the camera turns to face where the thumb says.
	camera.top_level = true
	add_child(camera)
	# A Camera3D that is never made current renders nothing at all, and the failure
	# is a black screen with a perfectly working HUD - which is exactly how this
	# first shipped. Being the only camera in the tree is not enough, and neither is
	# the flag: `Camera3D.current` only reaches the viewport once the node is inside
	# the tree, so this has to come after the add_child above.
	camera.current = true


func _build_weapon_view() -> void:
	weapon_view = Node3D.new()
	weapon_view.name = "WeaponView"
	camera.add_child(weapon_view)
	_refresh_weapon_mesh()


## The held weapon is real geometry from the recovered CC0 weapon pack, scaled to
## the hand and offset into the lower right of frame. Melee shows nothing, because
## a fist has its own silhouette.
func _refresh_weapon_mesh() -> void:
	for child in weapon_view.get_children():
		child.queue_free()
	var weapon: Dictionary = loadout.weapon()
	var model_name := String(weapon.get("model", ""))
	if model_name == "":
		return
	var inner := BodyFactory.load_glb(BodyFactory.WEAPON_DIR + model_name)
	if inner == null:
		return
	var measured := BodyFactory.measure_height(inner)
	# Normalise the longest axis to a hand-held length.
	var box := _model_bounds(inner)
	var longest := maxf(maxf(box.size.x, box.size.y), maxf(box.size.z, 0.05))
	var want := 0.42 if String(weapon["mode"]) == "sidearm" else 0.85
	if String(weapon["mode"]) == "melee":
		want = 0.32
	if longest > 0.001:
		inner.scale = Vector3.ONE * (want / longest)
	inner.position = Vector3(0.18, -0.16, -0.42)
	inner.rotation = Vector3(0.0, PI * 0.5, 0.0)
	weapon_view.add_child(inner)


func _model_bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and (node as MeshInstance3D).mesh:
			var aabb := (node as MeshInstance3D).get_aabb()
			box = aabb if first else box.merge(aabb)
			first = false
		for c in node.get_children():
			stack.append(c)
	return box


func _unhandled_input(event: InputEvent) -> void:
	if not control_enabled:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_yaw -= event.relative.x * mouse_sensitivity
		camera_pitch = clampf(camera_pitch - event.relative.y * mouse_sensitivity,
			camera_pitch_min, camera_pitch_max)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_fire_held = true
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			resolver.aiming = true
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_fire_held = false
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			resolver.aiming = false


## Called by the on-screen stick. Values are -1..1 in screen space.
func set_touch_move(v: Vector2) -> void:
	# Rescale past a dead zone instead of using the raw offset. Without this a thumb
	# resting a couple of pixels off centre reports a small constant vector, Marcus
	# creeps forward and the animation flickers between idle and walk - the "glitches
	# while walking" the playtest saw is partly this. Inside the zone it is zero, and
	# outside it ramps from zero so there is no jump when it leaves.
	const DEAD := 0.18
	var mag := v.length()
	if mag < DEAD:
		touch_move = Vector2.ZERO
		return
	var scaled := (mag - DEAD) / (1.0 - DEAD)
	touch_move = v.normalized() * minf(scaled, 1.0)


## Called by the look area on the right half of the screen.
func add_touch_look(delta: Vector2) -> void:
	touch_look += delta


func set_fire_held(held: bool) -> void:
	_fire_held = held


func set_crouch(on: bool) -> void:
	crouching = on


func cycle_weapon(direction: int = 1) -> void:
	var id := resolver.cycle(direction)
	_refresh_weapon_mesh()
	weapon_changed.emit(Arsenal.weapon_by_id(id))


func reload() -> void:
	resolver.reload()


func take_damage(amount: float, _from: Node3D = null) -> void:
	if down:
		return
	health -= amount
	health_changed.emit(health, max_health)
	_play_state("hit")
	if health <= 0.0:
		health = 0.0
		down = true
		control_enabled = false
		_play_state("death")
		died.emit()


func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
	health_changed.emit(health, max_health)


## Where the player is pointing, in world space. Combat aims down this; the
## animation never decides it.
func aim_point() -> Vector3:
	var origin := global_position + Vector3(0.0, camera_height, 0.0)
	if camera == null or not is_instance_valid(camera):
		return origin + Vector3.FORWARD * 60.0
	# A `top_level` child that has been reparented or is mid-`queue_free` is still a valid
	# object while it is out of the tree, and reading its transform raises
	# "Condition !is_inside_tree() is true" - which aborts the frame the caller was running in.
	if not camera.is_inside_tree():
		return origin + Vector3.FORWARD * 60.0
	return origin + -camera.global_transform.basis.z.normalized() * 60.0


## Find the nearest free car and let `F` get into it.
##
## Polled rather than driven by an area trigger: a trigger box around a 4.5 m car has to be
## either too small to be reliable or large enough to fire through a wall, and the street is
## narrow. A distance check against a handful of cars costs nothing and cannot misfire.
func _update_vehicle_prompt() -> void:
	if vehicle != null:
		nearby_vehicle = null
		return
	var best: Node3D = null
	var best_d := 3.2 * 3.2
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Node3D
		if car == null or not is_instance_valid(car):
			continue
		if car.has_method("driven_by_nobody") and not bool(car.call("driven_by_nobody")):
			continue
		var d := global_position.distance_squared_to(car.global_position)
		if d < best_d:
			best_d = d
			best = car
	nearby_vehicle = best
	if best != null and Input.is_key_pressed(KEY_F) and not _enter_held:
		_enter_held = true
		enter_vehicle(best)
	elif not Input.is_key_pressed(KEY_F):
		_enter_held = false


## A jump requested by a button rather than a held key.
##
## `_physics_process` reads `Input.is_key_pressed(KEY_SPACE)`, which a phone cannot set. The
## request is latched for one physics step so the same code path consumes it, rather than
## duplicating the jump rule here and letting the two drift.
var _jump_requested := false


func request_jump() -> void:
	_jump_requested = true


## Get into the nearest car. Called by the interact key and by the touch prompt.
func enter_vehicle(car: Node3D) -> void:
	if car == null or vehicle != null:
		return
	vehicle = car
	# The body goes with the camera. Leaving Marcus standing on the kerb while the camera
	# drives away is the single most obvious way this feature can look broken.
	visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	set_physics_process(false)
	if camera != null:
		camera.current = false
	car.call("enter", self)


## Step out at `at`, facing `yaw`. The car calls this, so the player never has to poll it.
func leave_vehicle(at: Vector3, yaw: float) -> void:
	vehicle = null
	global_position = at
	rotation.y = yaw
	visible = true
	collision_layer = 1
	collision_mask = 1
	set_physics_process(true)
	if camera != null:
		camera.current = true


func _physics_process(dt: float) -> void:
	if not control_enabled:
		velocity = Vector3.ZERO
		return
	# Clamp the timestep. A software renderer (or a phone under load) can hand the
	# physics step an eighth of a second, and at gravity 22 that is 0.6 m of fall per
	# frame - enough to tunnel straight through a floor and come out the other side.
	# Simulation stability is not a luxury: without this the player falls through
	# the street on any machine that drops frames.
	dt = minf(dt, 1.0 / 30.0)
	_update_vehicle_prompt()

	# Look: touch adds onto the same yaw/pitch the mouse writes, so both agree.
	if touch_look.length_squared() > 0.0:
		camera_yaw -= touch_look.x * touch_look_sensitivity
		camera_pitch = clampf(camera_pitch - touch_look.y * touch_look_sensitivity,
			camera_pitch_min, camera_pitch_max)
		touch_look = Vector2.ZERO

	# Was `move_vector = touch_move`, then the keys added to it. That reads as "stick plus
	# keys", but it is the wrong way round: `touch_move` is replaced every step by the
	# controls and the keys are subtracted from it. `is_key_pressed` could not be the cause
	# though - nothing is held in a headless run - so the sum is built into a fresh vector
	# instead, which removes the possibility entirely and is clearer besides.
	var stick := touch_move
	var keys := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		keys.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		keys.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		keys.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		keys.x += 1.0
	move_vector = Vector2(stick.x + keys.x, stick.y + keys.y).limit_length(1.0)

	# Run: keyboard Shift, or - on a phone - pushing the thumbstick past 85% of its throw.
	# Shift alone was the only way to sprint, and a phone has no Shift, so the player could
	# never move faster than a walk. That is the "doesn't increase speed" fault.
	var stick_run := move_vector.length() > 0.85
	sprinting = (Input.is_key_pressed(KEY_SHIFT) or stick_run) and not crouching and move_vector.length() > 0.5
	var speed := walk_speed
	if crouching:
		speed = crouch_speed
	elif sprinting:
		speed = run_speed

	# Camera-relative: forward is where the camera looks, flattened.
	#
	# The camera sits BEHIND the pivot along +Z of its yaw (see `_update_camera`), so
	# that yaw's local -Z is "away from the camera" - which is forward. The stick
	# reports screen-up as negative Y, so forward is (x, 0, +y) in that basis, not
	# (x, 0, -y): with -y the thumb's "forward" walked Marcus straight at the lens -
	# backwards on screen - and every direction felt mirrored.
	var basis := Basis(Vector3.UP, camera_yaw)
	var wish := basis * Vector3(move_vector.x, 0.0, move_vector.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var target_h := wish * speed
	# Accelerate more slowly than Marcus stops. A single rate made the first step laggy and
	# the stop a skate; run speed also takes longer to reach than walk, which is what sells
	# the difference between the two.
	var rate := acceleration
	if wish.length() < 0.01:
		rate = acceleration * 2.4
	elif sprinting:
		rate = acceleration * 0.8
	velocity.x = move_toward(velocity.x, target_h.x, rate * dt)
	velocity.z = move_toward(velocity.z, target_h.z, rate * dt)

	if not is_on_floor():
		velocity.y -= gravity * dt
	elif (Input.is_key_pressed(KEY_SPACE) or _jump_requested) and not crouching:
		velocity.y = jump_velocity
		_jump_requested = false

	move_and_slide()

	# A safety net: anything that puts the player under the world is recoverable, and
	# a falling camera looks exactly like a renderer failure.
	if global_position.y < -6.0:
		global_position = spawn_point
		velocity = Vector3.ZERO

	# Body faces the way it is moving; when standing still it faces away from the camera.
	#
	# A Node3D's -Z is its front, so a model whose geometry faces +Z (the scanned rigs
	# do) needs yaw + PI to look along the direction of travel. Without the offset the
	# body walked its route backwards while the legs ran forwards.
	var facing := camera_yaw + PI
	if Vector2(velocity.x, velocity.z).length() > 0.35:
		facing = atan2(velocity.x, velocity.z) + PI
	rotation.y = lerp_angle(rotation.y, facing, minf(1.0, dt * 9.0))

	_animate(dt)

	# Combat: hold to fire, which covers automatic weapons without a special case.
	feel.tick(dt)
	var sim_dt := feel.consume(dt)
	if sim_dt > 0.0 and (_fire_held or Input.is_key_pressed(KEY_E)) and not down:
		var result := resolver.fire(sim_dt)
		if not result.is_empty() and not bool(result.get("dry", false)):
			var w: Dictionary = result["weapon"]
			if String(w["mode"]) == "melee":
				_play_state("punch")
				# A melee swing is a whoosh; whether it *connects* is decided later by the
				# resolver, so the impact is played there, not here.
				Sound.play_flat("knife_swing" if String(w.get("id", "")) == "knife" else "melee_swing",
					-6.0)
			else:
				_play_state("shoot")
				Sound.play_flat(String(WEAPON_SFX.get(String(w.get("id", "")), "gun_pistol")), -3.0)
		if not result.is_empty() and bool(result.get("dry", false)):
			resolver.reload()

	if Input.is_key_pressed(KEY_R) and not down:
		resolver.reload()

	_update_camera(dt)
	_footsteps(dt)


## Footsteps, driven by distance travelled rather than by time.
##
## A timer is the obvious implementation and the wrong one: it fires at the same rate whether
## the player is creeping or sprinting, so the walk and the run sound identical. This
## accumulates ground covered and takes a step every `_stride` metres, which is what a real
## gait does - and it also stops dead when the player stops, with no timer left ringing.
var _step_accum := 0.0
var _stride := 0.78

func _footsteps(dt: float) -> void:
	if down or not is_on_floor():
		return
	var planar := Vector2(velocity.x, velocity.z).length()
	if planar < 0.6:
		_step_accum = 0.0
		return
	# A sprinting stride is longer, so fewer steps per metre - the cadence rises with speed
	# but not linearly, which is what running actually sounds like.
	_stride = 1.05 if sprinting else 0.78
	_step_accum += planar * dt
	if _step_accum >= _stride:
		_step_accum = 0.0
		Sound.play("step_concrete", global_position + Vector3(0.0, 0.1, 0.0),
			-11.0 if sprinting else -15.0, 0.14)


func _animate(_dt: float) -> void:
	if down:
		return
	var planar := Vector2(velocity.x, velocity.z).length()
	# Hysteresis on every threshold. Two thresholds without a gap meant that walking right
	# at `walk_speed` flipped between two states every other frame, and because a state
	# change replays the clip from the start, the legs resynchronised constantly. That is
	# the "glitches while walking" fault: the body was fine, the state machine was
	# oscillating.
	var was_walking := _locomotion != "idle"
	if planar < (0.08 if was_walking else 0.18):
		_locomotion = "idle"
	elif crouching:
		_locomotion = "crouch_walk"
	elif sprinting:
		_locomotion = "sprint"
	elif planar > (walk_speed if _locomotion == "jog" else walk_speed + 1.1):
		_locomotion = "jog"
	else:
		_locomotion = "walk"
	if _locomotion == "idle":
		_play_state("crouch_idle" if crouching else ("pistol_idle" if resolver.aiming else "idle"))
	else:
		_play_state(_locomotion)
	# Match the clip's rate to the ground speed: the legs move at the speed Marcus does, so
	# there is no skating. The clips are authored around a reference speed, so the ratio is
	# clamped to keep a fast sprint from looking like a cartoon.
	if anim != null and _locomotion in ["walk", "jog", "sprint", "crouch_walk"]:
		var reference: float = walk_speed if _locomotion == "walk" else (run_speed if _locomotion == "sprint" else (walk_speed + run_speed) * 0.5)
		if _locomotion == "crouch_walk":
			reference = crouch_speed
		anim.speed_scale = clampf(planar / maxf(reference, 0.1), 0.75, 1.35)


## The camera orbits the player. Placed explicitly rather than by composing a
## basis, because the basis form put the camera *under the street*: `rot * (0,0,d)`
## drops by `d*sin(pitch)` for a positive pitch, so the sign that reads as "look
## down" also reads as "sink". Written out, the intent is checkable.
func _update_camera(dt: float) -> void:
	var pivot := global_position + Vector3(0.0, camera_height, 0.0)
	var cp := cos(camera_pitch)
	# Behind the player, on the camera's own yaw.
	var behind := Vector3(sin(camera_yaw), 0.0, cos(camera_yaw)) * (camera_distance * cp)
	# Looking down (a negative pitch) lifts the camera; looking up lowers it.
	var lift := Vector3.UP * (camera_distance * -sin(camera_pitch))
	var shoulder := Vector3(cos(camera_yaw), 0.0, -sin(camera_yaw)) * camera_shoulder
	var want := pivot + behind + lift + shoulder
	want += feel.offset
	# Never below the pavement: a camera under the ground sees a black street and
	# looks exactly like a renderer that has stopped working.
	want.y = maxf(want.y, 0.45)
	camera.global_position = camera.global_position.lerp(want, minf(1.0, dt * 18.0))
	# Aim AT the player rather than merely spinning on the yaw. Setting the rotation
	# from the same angles that placed the camera looks right in a vacuum and is wrong
	# the moment the camera is off the axis - with a shoulder offset it framed the
	# player against the edge of the screen and pointed past him.
	var aim := pivot + Vector3(0.0, 0.1, 0.0)
	if camera.global_position.distance_to(aim) > 0.05:
		camera.look_at(aim, Vector3.UP)
	# Screen feel (hit shake, land dip) is a roll about the view axis, applied after the
	# aim so it cannot pull the framing off.
	if absf(feel.roll) > 0.0001:
		camera.rotate_object_local(Vector3(0.0, 0.0, 1.0), feel.roll)
