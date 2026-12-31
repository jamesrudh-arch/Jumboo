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
	_place_m01_flat_evidence()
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
		_add_m01_room_practical()
		_report["blocks"] = int(_report["blocks"]) + 1


## The phone is still on charge, so the room has mains power. A real warm ceiling practical lights the
## room geometry and the physical clues; this is local scene lighting, not a post-process exposure lift.
func _add_m01_room_practical() -> void:
	var fixture := Node3D.new()
	fixture.name = "M01RoomPractical"
	fixture.position = Vector3(-12.9, 2.78, 6.0)
	add_child(fixture)

	var light := OmniLight3D.new()
	light.name = "WarmRoomLight"
	light.light_color = Color(1.0, 0.78, 0.56)
	light.light_energy = 2.0
	light.omni_range = 7.2
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	fixture.add_child(light)

	var housing := MeshInstance3D.new()
	housing.name = "PracticalHousing"
	var housing_mesh := BoxMesh.new()
	housing_mesh.size = Vector3(0.78, 0.09, 0.18)
	housing.mesh = housing_mesh
	var housing_material := StandardMaterial3D.new()
	housing_material.albedo_color = Color(0.19, 0.18, 0.16)
	housing_material.roughness = 0.78
	housing.material_override = housing_material
	fixture.add_child(housing)

	var diffuser := MeshInstance3D.new()
	diffuser.name = "WarmDiffuser"
	diffuser.position.y = -0.055
	var diffuser_mesh := BoxMesh.new()
	diffuser_mesh.size = Vector3(0.62, 0.025, 0.10)
	diffuser.mesh = diffuser_mesh
	var diffuser_material := StandardMaterial3D.new()
	diffuser_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	diffuser_material.albedo_color = Color(1.0, 0.76, 0.48)
	diffuser_material.emission_enabled = true
	diffuser_material.emission = Color(1.0, 0.55, 0.22)
	diffuser_material.emission_energy_multiplier = 1.0
	diffuser.material_override = diffuser_material
	fixture.add_child(diffuser)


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


## The final address is a small field-investigation site rather than a single invisible trigger. Each clue
## occupies a distinct place around the service entrance and is needed before Marcus can make the entry
## deduction; the carbon slip appears as a physical evidence point only after that deduction.
func _place_m01_flat_evidence() -> void:
	_add_flat_evidence("FlatNotice", "inspect_flat_notice", "Read the building notice and delivery times", Vector3(-10.0, 0.0, -27.2), "BUILDING NOTICE", "12 KESLER ROW  ·  REAR STAIR")
	_add_flat_evidence("FlatLetterbox", "inspect_flat_letterbox", "Compare the 3B letterbox with the receipt", Vector3(-7.0, 0.0, -27.0), "UNIT 3B", "DELIVERY SLOT  ·  CARBON EDGE")
	_add_flat_evidence("FlatServiceMarks", "inspect_flat_service_marks", "Inspect the service-side jamb and scrape", Vector3(-7.0, 0.0, -24.0), "SERVICE ENTRY", "FRESH JAMB SCRAPE")
	_add_flat_evidence("FlatEntryDeduction", "deduce_flat_entry", "Reconstruct the collector's entry route", Vector3(-10.0, 0.0, -24.0), "ENTRY NOTES", "NOTICE  +  SLOT  +  JAMB")
	_add_flat_evidence("FlatCarbonSlip", "recover_flat_carbon_slip", "Recover the carbon copy from the service slot", Vector3(-11.0, 0.0, -24.0), "CARBON COPY", "ACCOUNT OPEN  ·  3B")


func _add_flat_evidence(node_name: String, event: String, prompt: String, at: Vector3, title: String, detail: String) -> void:
	var evidence := Node3D.new()
	evidence.name = node_name
	evidence.position = at
	evidence.set_script(load("res://scripts/interactable.gd"))
	evidence.set("prompt_text", prompt)
	evidence.set("mission_number", 1)
	evidence.set("objective_index", 3)
	evidence.set("evidence_id", "m01_" + event)
	evidence.set("world_event", event)
	add_child(evidence)

	var frame := MeshInstance3D.new()
	frame.name = "FieldObject"
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(0.72, 0.78, 0.10)
	frame.mesh = frame_mesh
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.20, 0.17, 0.13) if title != "UNIT 3B" else Color(0.22, 0.25, 0.28)
	frame_mat.roughness = 0.86
	frame.material_override = frame_mat
	frame.position.y = 0.42
	evidence.add_child(frame)

	var face := MeshInstance3D.new()
	face.name = "EvidenceFace"
	var face_mesh := BoxMesh.new()
	face_mesh.size = Vector3(0.62, 0.60, 0.025)
	face.mesh = face_mesh
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.73, 0.66, 0.52) if event != "inspect_flat_letterbox" else Color(0.48, 0.55, 0.59)
	face_mat.roughness = 0.92
	face.material_override = face_mat
	face.position = Vector3(0.0, 0.42, 0.063)
	evidence.add_child(face)

	var label := Label3D.new()
	label.name = "EvidenceTitle"
	label.text = title
	label.font_size = 28
	label.outline_size = 5
	label.modulate = Color(0.12, 0.10, 0.08)
	label.position = Vector3(0.0, 0.52, 0.081)
	label.pixel_size = 0.004
	label.no_depth_test = false
	evidence.add_child(label)

	var sublabel := Label3D.new()
	sublabel.name = "EvidenceDetail"
	sublabel.text = detail
	sublabel.font_size = 18
	sublabel.outline_size = 4
	sublabel.modulate = Color(0.20, 0.16, 0.11)
	sublabel.position = Vector3(0.0, 0.25, 0.082)
	sublabel.pixel_size = 0.003
	evidence.add_child(sublabel)


func report() -> Dictionary:
	return _report
