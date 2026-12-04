extends Node3D

## Renders one object type on its own, for looking at it.
##
## The city is far too heavy to iterate on visually: under the software rasteriser it
## produces about one frame a minute, which is useless for judging whether a car reads as a
## car. This scene puts a handful of objects in a studio and turns a camera on them, so a
## change can be seen in seconds instead of inferred from geometry code.
##
## `--showcase=<kind>` selects what to build; `--capture-viewport` streams the frames out
## the same way the street does.

const ModelLibrary := preload("res://model_library.gd")

var kinds := ["saloon", "hatch", "van"]
var spin := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_args()
	for i in args.size():
		if args[i].begins_with("--showcase="):
			kinds = args[i].substr(11).split(",")

	var env := WorldEnvironment.new()
	var environment := Environment.new()
	# A neutral studio grey, not the game's Ink: judging a black car against a black
	# backdrop is how "it reads as a box" and "it is invisible" get confused.
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("6b7378")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("c9d2d8")
	environment.ambient_light_energy = 0.9
	env.environment = environment
	add_child(env)

	# Studio floor, so the cars sit on something and cast a contact shadow.
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("8d9497")
	floor_mat.roughness = 0.9
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 42, 0)
	key.light_energy = 1.5
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18, -130, 0)
	fill.light_energy = 0.6
	add_child(fill)

	if kinds[0] == "furniture":
		_show_furniture()
		_finish_camera(Vector3(0.0, 2.2, 7.4), Vector3(0.0, 0.9, 0.0))
		return
	if kinds[0] == "wildlife":
		_show_wildlife()
		_finish_camera(Vector3(0.10, 0.75, 2.35), Vector3(0.10, 0.18, 0.0))
		return
	if kinds[0] == "houses" or kinds[0] == "blocks":
		_show_buildings()
		_finish_camera(Vector3(0.0, 9.0, 30.0), Vector3(-6.0, 0.0, 0.0))
		return

	var vehicle := preload("res://city/vehicle.gd")
	# One kind, four yaws: a single image then shows the side, the front, the other side and
	# the rear of the same car, which is how the silhouette actually has to be judged.
	var paints := [Color("1d2a33"), Color("8c1f28"), Color("d8d2c4"), Color("4a5560")]
	var kind: String = String(kinds[0])
	for i in 4:
		var at := Vector3((float(i) - 1.5) * 5.4, 0.0, 0.0)
		vehicle.build(self, at, PI * 0.5 * float(i), paints[i % paints.size()], kind, null, true)

	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 3.4, 13.0)
	cam.rotation_degrees = Vector3(-7, 0, 0)
	cam.fov = 46.0
	add_child(cam)
	cam.make_current()

	var ticker := Node.new()
	ticker.name = "ShowcaseCapture"
	ticker.set_script(load("res://viewport_capture.gd"))
	ticker.set("owner_main", self)
	add_child(ticker)


func _capture_frame() -> void:
	var png := get_viewport().get_texture().get_image().save_png_to_buffer()
	print("SHOWCASE bytes=%d b64=%s" % [png.size(), Marshalls.raw_to_base64(png)])


# ---------------------------------------------------------------- buildings

## Three housing types side by side, which is the whole point: a bungalow, a two-storey
## detached house and a duplex have to be distinguishable at a glance from the street.
func _show_buildings() -> void:
	var facade = preload("res://city/facade.gd").new(4407)
	var mats := _building_materials()
	var kinds := [0, 1, 2]
	for i in kinds.size():
		var at := Vector3((float(i) - 1.0) * 15.5, 0.0, 0.0)
		# Facing +Z (toward the camera). The facade builds backwards from the frontage
		# line, so the front of each house sits on z = 0.
		facade.build_house(self, at, 0.0, 12.0, 10.0, mats, kinds[i], false)


func _building_materials() -> Dictionary:
	var brick := StandardMaterial3D.new()
	brick.albedo_color = Color("9a6b52")
	brick.roughness = 0.94
	var render := StandardMaterial3D.new()
	render.albedo_color = Color("d8d3c8")
	render.roughness = 0.88
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("b3aea3")
	stone.roughness = 0.9
	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color("4a4a4e")
	roof.roughness = 0.8
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("1b1e22")
	dark.roughness = 0.8
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("25313a")
	glass.metallic = 0.5
	glass.roughness = 0.08
	var lit := StandardMaterial3D.new()
	lit.albedo_color = Color("f3d9a8")
	lit.emission_enabled = true
	lit.emission = Color("f3d9a8")
	lit.emission_energy_multiplier = 0.7
	var door := StandardMaterial3D.new()
	door.albedo_color = Color("2f4a66")
	door.roughness = 0.5
	return {
		"wall": brick, "accent": render, "glass": glass, "glass_lit": lit,
		"glass_cool": glass, "reveal": dark, "plinth": stone, "roof": roof,
		"door": door, "black": dark, "sign": stone,
	}


func _finish_camera(pos: Vector3, look: Vector3) -> void:
	var cam := Camera3D.new()
	cam.position = pos
	add_child(cam)
	cam.look_at_from_position(pos, look, Vector3.UP)
	cam.fov = 45.0
	cam.make_current()
	var ticker := Node.new()
	ticker.name = "ShowcaseCapture"
	ticker.set_script(load("res://viewport_capture.gd"))
	ticker.set("owner_main", self)
	add_child(ticker)


# ---------------------------------------------------------------- animals

## The animals, enlarged and on the ground where they can be judged. They are normally 35 cm
## and 20 cm objects seen at a distance, which is exactly why they have to be right: the eye
## only ever gets the silhouette, and a silhouette is all a wrong model has.
func _show_wildlife() -> void:
	# Instantiated but NOT added to the tree: `wildlife.gd` spawns its whole population in
	# `_ready`, so adding it here filled the studio with birds, bats and moving traffic.
	var wildlife = preload("res://city/wildlife.gd").new()
	var specs := [
		["_bird_mesh", Vector3(-0.62, 0.20, 0.0), 3.4],
		["_bat_mesh", Vector3(-0.06, 0.24, 0.0), 2.6],
		["_moth_mesh", Vector3(0.40, 0.12, 0.0), 11.0],
		["_rat_mesh", Vector3(0.92, 0.09, 0.0), 3.4],
	]
	var mats := [Color("8d939a"), Color("241f22"), Color("c8b189"), Color("6b6259")]
	for i in specs.size():
		var node := MeshInstance3D.new()
		node.mesh = wildlife.call(String(specs[i][0]))
		node.position = specs[i][1]
		node.scale = Vector3.ONE * float(specs[i][2])
		var m := StandardMaterial3D.new()
		m.albedo_color = mats[i]
		m.roughness = 0.82
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		node.material_override = m
		add_child(node)
	# A faint ground plane, so the ratios read.
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4, 2)
	ground.mesh = plane
	ground.position = Vector3(0.0, -0.01, 0.0)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("9aa1a6")
	ground.material_override = gm
	add_child(ground)


## The street furniture, at the size it is actually seen. Every one of these used to be a
## `BoxMesh`; this is the check that they are now the modelled objects.
func _show_furniture() -> void:
	var pieces := [
		["bollard", Vector3(-3.2, 0.0, 0.0), 0.0],
		["bin", Vector3(-2.2, 0.0, 0.0), 0.4],
		["hydrant", Vector3(-1.35, 0.0, 0.0), -0.3],
		["planter", Vector3(-0.35, 0.0, 0.0), 0.2],
		["bench", Vector3(1.35, 0.0, 0.0), 1.4],
		["sign", Vector3(2.9, 0.0, 0.0), 0.0],
	]
	for entry in pieces:
		var name := String(entry[0])
		var at: Vector3 = entry[1]
		var yaw: float = float(entry[2])
		var mesh := ModelLibrary.build_mesh(name)
		if mesh == null:
			continue
		var node := MeshInstance3D.new()
		node.name = name.capitalize()
		node.mesh = mesh
		node.position = at
		node.rotation.y = yaw
		add_child(node)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(26, 14)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("4a4f52")
	gm.roughness = 0.9
	ground.material_override = gm
	add_child(ground)
