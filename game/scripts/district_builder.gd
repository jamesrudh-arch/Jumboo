extends Node3D
## Builds the Ashfield district around M01 at runtime.
##
## The district is not a fixed scene file: it is assembled from the generated GLB blocks so that the same
## generator output drives every district. This node places the street, the terraces, the interior rooms
## and the street props, and it wires the M01 warehouse home into the terrace so the mission happens
## inside a real building on a real street rather than in a test room.
##
## Placement is data (`DISTRICT_LAYOUT`) so a second district is a second table, not a second script.

const STREET := "res://assets/models/ashfield_street.glb"
const BUILDINGS := "res://assets/models/ashfield_buildings.glb"
const INTERIORS := "res://assets/models/ashfield_interiors.glb"
const PROPS := "res://assets/models/ashfield_props.glb"

## Where the M01 building sits on the street. The interior room is positioned to match, so walking through
## the doorway puts the player in that room.
const HOME_DOOR := Vector3(-9.4, 0.0, 6.0)

var _report: Dictionary = {}

signal district_built(report)


func _ready() -> void:
	build()


func build() -> Dictionary:
	_report = {"blocks": 0, "meshes": 0, "verts": 0, "rooms": 0}
	_place(STREET, "Street", Vector3.ZERO, 0.0)
	_place(BUILDINGS, "Terrace", Vector3.ZERO, 0.0)
	_place(PROPS, "Props", Vector3.ZERO, 0.0)
	_place_interiors()
	_place_home_shell()
	_place_m01_yard()
	emit_signal("district_built", _report)
	return _report


func _place(path: String, name: String, pos: Vector3, rot_y_deg: float) -> Node3D:
	if not ResourceLoader.exists(path):
		push_warning("District: missing block " + path)
		return null
	var ps: PackedScene = load(path)
	if ps == null:
		push_warning("District: could not load " + path)
		return null
	var inst := ps.instantiate()
	inst.name = name
	inst.position = pos
	inst.rotation.y = deg_to_rad(rot_y_deg)
	add_child(inst)
	_report["blocks"] = int(_report["blocks"]) + 1
	var meshes: Array = inst.find_children("*", "MeshInstance3D", true, false)
	_report["meshes"] = int(_report["meshes"]) + meshes.size()
	for m in meshes:
		if m.mesh:
			for s in m.mesh.get_surface_count():
				_report["verts"] = int(_report["verts"]) + m.mesh.surface_get_array_len(s)
	return inst


## The interiors block is ONE continuous corridor containing three rooms, measured from the shipped
## asset: 7 surfaces, all spanning y = 0..3, x = -4.6..4.6, z = -44.3..3.3. The rooms sit end to end along
## Z, roughly 15 m apart - they are NOT stacked along Y as an earlier comment in this file claimed.
##
## The previous implementation duplicated the whole block once per room on the assumption that each copy
## could be slid so only the wanted room landed in view. Two things were wrong with that: the offset was
## computed as `Vector3(0, -20, 0) * int(name.right(1).to_int())`, and "e"/"B"/"C" all parse to 0, so the
## offset was always zero; and even a valid Y offset could not isolate a room that is separated along Z.
## The result was three full 47 m corridors stacked on one another, whose floor slab cut across the
## street as a solid horizontal band in every player view.
##
## Placing the block once is the correct shape for a terraced street: a continuous run of interiors behind
## the frontage, rather than three superimposed copies of the same run.
func _place_interiors() -> void:
	if not ResourceLoader.exists(INTERIORS):
		push_warning("District: missing interiors block " + INTERIORS)
		return
	var ps: PackedScene = load(INTERIORS)
	if ps == null:
		return
	var inst := ps.instantiate()
	inst.name = "Interiors"
	# The corridor is already authored to run along -Z from the street, so it needs no offset. It is left
	# on the origin deliberately: shifting it would separate it from the frontage it belongs behind.
	add_child(inst)
	_report["rooms"] = int(_report["rooms"]) + 3
	var meshes: Array = inst.find_children("*", "MeshInstance3D", true, false)
	_report["meshes"] = int(_report["meshes"]) + meshes.size()
	for m in meshes:
		if m.mesh:
			for surf in m.mesh.get_surface_count():
				_report["verts"] = int(_report["verts"]) + m.mesh.surface_get_array_len(surf)


## A dedicated shell for the M01 home, so the mission room is authored rather than reused from a generic
## interior. This is the room the m01_room.glb set was built for.
func _place_home_shell() -> void:
	var path := "res://assets/models/m01_room.glb"
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		var inst := ps.instantiate()
		inst.name = "HomeRoom"
		# The M01 room measures 6.15 x 6.43 x 3.0 m from its own AABB. Its single merged visual mesh
		# cannot provide a navigable collision shell: a full trimesh traps the player when spawned inside.
		# Keep the authored visual mesh and build explicit perimeter proxies with the forced window left open.
		inst.position = Vector3(-12.9, 0.0, 6.0)
		for mesh in inst.find_children("*", "MeshInstance3D", true, false):
			mesh.set_meta("collision_proxy_excluded", true)
		add_child(inst)
		_add_m01_room_walls()
		_report["blocks"] = int(_report["blocks"]) + 1


func _add_m01_room_walls() -> void:
	# The GLB bounds are x=-3.075..3.075, z=-3.215..3.215, y=0..3 around the room origin.
	# A 1.8 m broken window opening in the east wall lets the player physically follow the prints into the
	# yard. All other sides remain solid; the floor is the district's continuous ground collision.
	_add_m01_wall("RoomWestWall", Vector3(-15.975, 1.5, 6.0), Vector3(0.2, 3.0, 6.43))
	_add_m01_wall("RoomNorthWall", Vector3(-12.9, 1.5, 2.785), Vector3(6.15, 3.0, 0.2))
	_add_m01_wall("RoomSouthWall", Vector3(-12.9, 1.5, 9.215), Vector3(6.15, 3.0, 0.2))
	# The broken window opening on the east wall is centered on z=6.0 and 1.8 m wide.
	_add_m01_wall("RoomEastWallNorth", Vector3(-9.825, 1.5, 3.985), Vector3(0.2, 3.0, 2.4))
	_add_m01_wall("RoomEastWallSouth", Vector3(-9.825, 1.5, 8.035), Vector3(0.2, 3.0, 2.33))


func _add_m01_wall(wall_name: String, center: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.name = wall_name
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	wall.position = center
	add_child(wall)


## The authored M01 room window faces east into this separate yard set. Its gate and ground marks are the
## physical continuation of the room scene, not free-standing test interactables.
func _place_m01_yard() -> void:
	var path := "res://assets/models/m01_yard.glb"
	if not ResourceLoader.exists(path):
		push_warning("District: missing M01 yard set " + path)
		return
	var ps: PackedScene = load(path)
	if ps == null:
		push_warning("District: could not load M01 yard set " + path)
		return
	var inst := ps.instantiate()
	inst.name = "M01Yard"
	inst.position = Vector3(-4.9, 0.0, 6.0)
	add_child(inst)
	_report["blocks"] = int(_report["blocks"]) + 1
	var meshes: Array = inst.find_children("*", "MeshInstance3D", true, false)
	_report["meshes"] = int(_report["meshes"]) + meshes.size()
	for mesh in meshes:
		if mesh.mesh:
			for surface in mesh.mesh.get_surface_count():
				_report["verts"] = int(_report["verts"]) + mesh.mesh.surface_get_array_len(surface)


func report() -> Dictionary:
	return _report
