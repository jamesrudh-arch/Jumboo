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
