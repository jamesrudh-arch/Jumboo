extends CharacterBody3D
## Pedestrian / ambient NPC.
##
## There was no NPC system in this project at all before this file: requirement row C-02 and
## world row W-12 ("population density") were spec-only. This is a deliberately small first unit,
## because a crowd system is a performance decision, not just a spawning decision, and the Mobile
## budget on an iPhone 13 mini does not allow dozens of independently skinned characters.
##
## What it is:
##   - a capsule-bodied pedestrian with real collision, gravity and ground snapping
##   - a deterministic patrol between waypoints, so behaviour is testable rather than random
##   - no skeleton and no skinning by default. One skinned actor (Marcus) already costs
##     ~750 us/frame of CPU skinning here; ambient NPCs use capsule geometry until a
##     procedural budget exists.
##   - at most MAX_NPCS alive, enforced by the spawner in npc_spawner.gd
##
## What it is not: a combat participant, a pathfinding agent, or a crowd. There is no NavMesh in
## this project and this file does not pretend to navigate one. Patrols are straight-line legs
## between authored points, and the test asserts an NPC actually reaches its waypoints.

const Kit = preload("res://core/kit.gd")

var waypoints: Array[Vector3] = []
var speed := 1.4
var index := 0
var reached := 0
var route_name := ""

var _gravity := 22.0
var _body: MeshInstance3D


func _ready() -> void:
	if waypoints.is_empty():
		waypoints.append(global_position)
	_build_body()
	_build_collider()


## A capsule plus a head. Two meshes, ~9 m of authored height budget, no skinning.
func _build_body() -> void:
	var coat := Kit.mat(Color(0.30, 0.32, 0.38), 0.9)
	_body = Kit.cylinder(0.28, 1.2, coat, 10, "Torso")
	_body.position = Vector3(0, 0.95, 0)
	add_child(_body)
	var head := Kit.sphere(0.16, Kit.mat(Color(0.62, 0.52, 0.44), 0.85), "Head")
	head.position = Vector3(0, 1.68, 0)
	add_child(head)


func _build_collider() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0, 0.875, 0)
	add_child(col)


func _physics_process(delta: float) -> void:
	if waypoints.size() < 2:
		return
	var target := waypoints[index]
	var to := target - global_position
	to.y = 0.0
	if to.length() < 1.0:
		index = (index + 1) % waypoints.size()
		reached += 1
		return
	var dir := to.normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	# face travel direction
	rotation.y = atan2(-dir.x, -dir.z)
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


## Set up a patrol. Called by the spawner before the node enters the tree where possible.
func configure(route: String, points: Array[Vector3], walk_speed := 1.4) -> void:
	route_name = route
	waypoints = points
	speed = walk_speed
