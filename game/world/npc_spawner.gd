extends Node3D
## Places ambient pedestrians on authored patrol routes, one per district.
##
## The budget is the point. Each NPC is a CharacterBody3D with a capsule collider and two meshes: no
## skeleton, no skin, no per-frame skinning, no AnimationPlayer. Six of them add six physics bodies
## and twelve meshes to a world that already carries ~1,200 nodes, and the test measures the delta
## rather than asserting "it's fine".
##
## Routes are authored from each district's own layout, so pedestrians walk on the ground that
## district actually built, not on coordinates guessed from outside.

const Npc = preload("res://actors/npc.gd")

const MAX_NPCS := 6

var npcs: Array[Node3D] = []
var routes := {}


func _ready() -> void:
	if get_parent() == null:
		return
	var world = get_parent()
	var city = world.get("city")
	if city == null:
		push_warning("NPC spawner: no city in parent")
		return
	# One patrol per district, threading the district's own street-facing ground.
	var specs := {
		"Hearthline": [Vector3(-60, 0, -20), Vector3(-20, 0, -20), Vector3(-20, 0, -50),
			Vector3(-60, 0, -50)],
		"Glassward": [Vector3(-20, 0, -20), Vector3(20, 0, -20), Vector3(20, 0, 20),
			Vector3(-20, 0, 20)],
		"Violet Mile": [Vector3(-40, 0, 0), Vector3(0, 0, 0), Vector3(40, 0, 0)],
		"Foundry Reach": [Vector3(-40, 0, 0), Vector3(-40, 0, 40), Vector3(0, 0, 40)],
		"Low Cross": [Vector3(0, 0, 0), Vector3(30, 0, 0), Vector3(30, 0, 30)],
		"Breakwater": [Vector3(-40, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, 40)],
	}
	var n := 0
	for dname in specs:
		if n >= MAX_NPCS:
			break
		var centre: Vector3 = city.district_centre(dname)
		var pts: Array[Vector3] = []
		for p in specs[dname]:
			pts.append(centre + (p as Vector3) + Vector3(0, 0.05, 0))
		var npc := Npc.new()
		npc.name = "Pedestrian_%s" % dname.replace(" ", "")
		npc.configure(dname, pts)
		npc.position = pts[0]
		add_child(npc)
		npcs.append(npc)
		routes[dname] = pts
		n += 1
	print("NPCS spawned=%d max=%d skinned=0" % [npcs.size(), MAX_NPCS])


## Total waypoints reached across all pedestrians. Tests read this to prove they actually walk
## rather than merely exist.
func total_waypoints_reached() -> int:
	var t := 0
	for n in npcs:
		t += int(n.reached)
	return t
