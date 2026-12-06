extends CharacterBody3D
## Marcus: the player character controller.
##
## Movement is the first thing the canon demands — L01 teaches walking, camera and the jab before
## anything else — so it is built to be felt rather than merely to function. What separates a
## controller that feels good from one that merely moves:
##
##  - acceleration and deceleration are separate, and turning has its own rate
##  - walk, jog and sprint have distinct speeds and the transition is smooth
##  - gravity is high and jump height is levelled, because a floaty jump reads as cheap
##  - the body leans into turns and rises with stride, which is what sells weight without
##    skeletal animation
##  - input is sampled once per physics tick from a single action map shared by touch and gamepad
##
## The controller never reads touch or gamepad directly. It reads an input vector, so a script, a
## virtual stick and a physical pad all drive the same code path.

const CityLayout = preload("res://core/city_layout.gd")

@export var walk_speed := 2.0
@export var jog_speed := 4.3
@export var sprint_speed := 6.6
@export var crouch_speed := 1.3
@export var accel := 14.0
@export var decel := 18.0
@export var air_control := 0.28
@export var turn_rate := 12.0
@export var jump_velocity := 5.2
@export var gravity := 19.6

var input_dir: Vector2 = Vector2.ZERO
var wants_sprint := false
var wants_crouch := false
var wants_jump := false

var speed: float = 0.0
var stamina: float = 1.0
var state: String = "idle"

var _crouched := false
var _stride := 0.0
var _lean := 0.0
var _facing := 0.0
var _jump_buffer := 0.0
var _coyote := 0.0
var _cam_yaw := 0.0

var _mesh_root: Node3D


func _ready() -> void:
	_build_body()
	_facing = rotation.y


## A readable, correctly-proportioned stand-in figure built from primitives, at true human
## scale: 1.78 m tall. When the Blender-authored Marcus arrives with a skeleton this node is
## replaced by it and the controller above is unchanged, because the controller owns motion and
## the visual owns appearance.
func _build_body() -> void:
	_mesh_root = Node3D.new()
	_mesh_root.name = "Visual"
	add_child(_mesh_root)

	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.36, 0.24, 0.17)
	skin.roughness = 0.75
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.16, 0.18, 0.21)
	cloth.roughness = 0.88
	var denim := StandardMaterial3D.new()
	denim.albedo_color = Color(0.19, 0.22, 0.27)
	denim.roughness = 0.9
	var boot := StandardMaterial3D.new()
	boot.albedo_color = Color(0.09, 0.08, 0.08)
	boot.roughness = 0.7

	# Torso: 0.46 wide, 0.62 tall, centred at 1.24
	var torso := _box(Vector3(0.46, 0.62, 0.26), Vector3(0, 1.24, 0), cloth)
	_mesh_root.add_child(torso)
	# Hips
	_mesh_root.add_child(_box(Vector3(0.40, 0.22, 0.24), Vector3(0, 0.88, 0), denim))
	# Head
	var head := _capsule(0.115, 0.24, Vector3(0, 1.70, 0), skin)
	_mesh_root.add_child(head)
	# Neck
	_mesh_root.add_child(_capsule(0.055, 0.08, Vector3(0, 1.575, 0), skin))
	# Arms: shoulder at 1.47, length 0.62
	for s in [-1.0, 1.0]:
		var upper := _capsule(0.075, 0.30, Vector3(0.28 * s, 1.32, 0), cloth)
		_mesh_root.add_child(upper)
		var fore := _capsule(0.065, 0.28, Vector3(0.30 * s, 1.02, 0.02), skin)
		_mesh_root.add_child(fore)
	# Legs
	for s in [-1.0, 1.0]:
		var thigh := _capsule(0.095, 0.36, Vector3(0.11 * s, 0.62, 0), denim)
		_mesh_root.add_child(thigh)
		var shin := _capsule(0.08, 0.34, Vector3(0.11 * s, 0.28, 0.01), denim)
		_mesh_root.add_child(shin)
		_mesh_root.add_child(_box(Vector3(0.13, 0.11, 0.27), Vector3(0.11 * s, 0.055, 0.03), boot))


func _box(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.material_override = mat
	return mi


func _capsule(radius: float, height: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = radius
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 3
	mi.mesh = cm
	mi.position = at
	mi.material_override = mat
	return mi


## Set by whoever owns input this frame — the touch layer, a gamepad, or a scripted tour.
func set_input(dir: Vector2, sprint: bool, crouch: bool, jump_pressed: bool) -> void:
	input_dir = dir.limit_length(1.0)
	wants_sprint = sprint
	wants_crouch = crouch
	if jump_pressed:
		_jump_buffer = 0.14


func camera_yaw(yaw: float) -> void:
	_cam_yaw = yaw


func _physics_process(delta: float) -> void:
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if is_on_floor():
		_coyote = 0.12
	else:
		_coyote = maxf(0.0, _coyote - delta)

	_crouched = wants_crouch and is_on_floor()

	# Movement direction is camera-relative, which is what makes third-person movement feel
	# right: pushing forward walks away from the camera, not along world north.
	var wish := Vector3(input_dir.x, 0.0, input_dir.y)
	if wish.length_squared() > 0.001 and absf(_cam_yaw) > 0.0001:
		wish = wish.rotated(Vector3.UP, _cam_yaw)
	var has_input := wish.length() > 0.08

	# Sprint drains stamina and refuses at empty, so sprinting is a decision with a cost.
	var want_sprint := wants_sprint and has_input and not _crouched and stamina > 0.02
	if want_sprint:
		stamina = maxf(0.0, stamina - delta * 0.30)
	else:
		stamina = minf(1.0, stamina + delta * 0.26)

	var target := 0.0
	if has_input:
		if _crouched:
			target = crouch_speed
		elif want_sprint:
			target = sprint_speed
		elif input_dir.length() > 0.72:
			target = jog_speed
		else:
			target = walk_speed
	var rate := accel if target > speed else decel
	if not is_on_floor():
		rate *= air_control
	speed = move_toward(speed, target, rate * delta)

	if has_input:
		var face_target := atan2(wish.x, wish.z)
		_facing = _angle_lerp(_facing, face_target, clampf(turn_rate * delta * 0.55, 0.0, 1.0))
		rotation.y = _facing
		# Lean into the turn, proportional to speed.
		var turn_delta := wrapf(face_target - _facing, -PI, PI)
		_lean = lerpf(_lean, clampf(-turn_delta * 2.2, -0.16, 0.16), delta * 6.0)

	if has_input:
		var dir := Vector3(sin(_facing), 0.0, cos(_facing))
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0.0, decel * delta)
		velocity.z = move_toward(velocity.z, 0.0, decel * delta)

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0

	move_and_slide()

	# Keep the controller glued to the city's ground height so district height changes and the
	# hillside read as terrain rather than as a hole the player falls through.
	var g := CityLayout.ground_at(global_position.x, global_position.z)
	if global_position.y < g - 0.5:
		global_position.y = g + 0.1
		velocity.y = 0.0

	_update_visual(delta)
	_update_state()


func _update_visual(delta: float) -> void:
	if _mesh_root == null:
		return
	# Stride: the vertical bob and a counter-rotation of the torso. Cheap, and it is what makes
	# a primitive figure read as walking instead of sliding.
	if speed > 0.2 and is_on_floor():
		_stride += delta * (2.6 + speed * 1.5)
	else:
		_stride = lerpf(_stride, round(_stride / PI) * PI, delta * 4.0)
	var bob := sin(_stride * 2.0) * clampf(speed / sprint_speed, 0.0, 1.0) * 0.045
	_mesh_root.position.y = bob + (0.32 if _crouched else 0.0)
	var tilt := sin(_stride) * clampf(speed / sprint_speed, 0.0, 1.0) * 0.035
	_mesh_root.rotation.z = lerpf(_mesh_root.rotation.z, tilt + _lean, delta * 8.0)
	if _crouched:
		_mesh_root.scale = _mesh_root.scale.lerp(Vector3(1.0, 0.82, 1.0), delta * 8.0)
	else:
		_mesh_root.scale = _mesh_root.scale.lerp(Vector3.ONE, delta * 8.0)


func _update_state() -> void:
	if not is_on_floor():
		state = "air"
	elif speed < 0.15:
		state = "idle"
	elif _crouched:
		state = "crouch"
	elif speed > jog_speed + 0.4:
		state = "sprint"
	elif speed > walk_speed + 0.3:
		state = "jog"
	else:
		state = "walk"


func _angle_lerp(from: float, to: float, t: float) -> float:
	return from + wrapf(to - from, -PI, PI) * t


## Collision shape, added here so the controller is self-contained and cannot be created
## without one.
func _enter_tree() -> void:
	if get_node_or_null("Body") == null:
		var shape := CollisionShape3D.new()
		shape.name = "Body"
		var cap := CapsuleShape3D.new()
		cap.radius = 0.32
		cap.height = 1.78
		shape.shape = cap
		shape.position = Vector3(0, 0.89, 0)
		add_child(shape)
