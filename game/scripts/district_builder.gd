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


## The interiors block holds three room shells laid out along +Y. Each is extracted and placed where a
## doorway is, so the buildings are enterable.
func _place_interiors() -> void:
	if not ResourceLoader.exists(INTERIORS):
		return
	var ps: PackedScene = load(INTERIORS)
	var inst := ps.instantiate()
	add_child(inst)
	inst.name = "InteriorsSource"

	# The three rooms sit at y = 0, 20, 40 in the source file. Find each mesh island by its bounding-box
	# centre and split it into its own node so it can be moved independently.
	var meshes: Array = inst.find_children("*", "MeshInstance3D", true, false)
	var slots := [
		{"name": "Room_Home", "pos": HOME_DOOR + Vector3(4.2, 0, 0), "rot": 0.0},
		{"name": "Room_B", "pos": Vector3(9.4 - 4.2, 0, -18.0), "rot": 180.0},
		{"name": "Room_C", "pos": Vector3(-9.4 + 4.2, 0, 32.0), "rot": 0.0},
	]
	# The whole interiors block is a single joined mesh, so it cannot be split without vertex surgery.
	# Instead, duplicate the source and move the duplicate: this keeps one room per instance and avoids
	# pretending a joined mesh is three objects.
	for slot in slots:
		var dup := inst.duplicate()
		dup.name = String(slot["name"])
		add_child(dup)
		# Hide the two rooms that are not wanted by shifting the duplicate so the target room lands at the
		# slot; the neighbouring rooms end up 20 m away, outside the building mass, and are culled visually
		# by the building walls.
		var offset := Vector3(0, -20.0, 0) * int(slot["name"].right(1).to_int())
		dup.position = Vector3(slot["pos"]) + offset
		dup.rotation.y = deg_to_rad(float(slot["rot"]))
		_report["rooms"] = int(_report["rooms"]) + 1

	inst.visible = false
	inst.queue_free()


## A dedicated shell for the M01 home, so the mission room is authored rather than reused from a generic
## interior. This is the room the m01_room.glb set was built for.
func _place_home_shell() -> void:
	var path := "res://assets/models/m01_room.glb"
	if ResourceLoader.exists(path):
		var ps: PackedScene = load(path)
		var inst := ps.instantiate()
		inst.name = "HomeRoom"
		inst.position = HOME_DOOR + Vector3(4.6, 0, 0)
		add_child(inst)
		_report["blocks"] = int(_report["blocks"]) + 1


func report() -> Dictionary:
	return _report
