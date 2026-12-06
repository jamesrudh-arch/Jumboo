extends Node3D
## Scale verification. Places a cooked vehicle beside a 1.72 m reference cylinder and a 2.2 m
## door, and photographs them together, because "the car looks right" is a claim and this is
## the measurement. Real sedan: 4.60 x 1.80 x 1.45 m. The Kenney kit is stylised, so the
## question is not whether it is exact but what factor puts it in believable proportion.

const ObjMesh = preload("res://core/obj_mesh.gd")
const Atmosphere = preload("res://world/atmosphere.gd")

var _cam: Camera3D
var _f := 0

func _ready() -> void:
	Atmosphere.build(self, "day")
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	ground.mesh = pm
	add_child(ground)

	# Reference: a 1.72 m human-height cylinder, 2.2 m door, 1 m cube.
	var ref_mesh := CylinderMesh.new()
	ref_mesh.top_radius = 0.22
	ref_mesh.bottom_radius = 0.26
	ref_mesh.height = 1.72
	var ref := MeshInstance3D.new()
	ref.mesh = ref_mesh
	ref.position = Vector3(-2.2, 0.86, 0)
	add_child(ref)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.9, 0.2, 0.2)
	ref.material_override = rm

	var door := MeshInstance3D.new()
	var db := BoxMesh.new()
	db.size = Vector3(1.05, 2.2, 0.14)
	door.mesh = db
	door.position = Vector3(-4.6, 1.1, 0)
	add_child(door)

	var cube := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3.ONE
	cube.mesh = cb
	cube.position = Vector3(-6.6, 0.5, 0)
	add_child(cube)

	# The same vehicle at three scales, so the choice is made by looking, not by arithmetic.
	var scales := [1.0, 1.35, 1.8]
	for i in scales.size():
		var m := ObjMesh.load_mesh("res://art/cooked/parked/sedan.obj")
		if m == null:
			print("SCALE-TEST load failed")
			return
		var inst := MeshInstance3D.new()
		inst.mesh = m
		inst.position = Vector3(float(i) * 3.6, 0, 3.5)
		inst.scale = Vector3.ONE * scales[i]
		inst.rotation.y = deg_to_rad(90)
		add_child(inst)
		print("SCALE-TEST variant scale=%.2f length=%.2f width=%.2f height=%.2f" % [
			scales[i], 2.55 * scales[i], 1.5 * scales[i], 1.3 * scales[i]])

	_cam = Camera3D.new()
	add_child(_cam)
	_cam.fov = 55.0
	_cam.look_at_from_position(Vector3(0.5, 2.4, 10.5), Vector3(-1.4, 1.0, 1.5), Vector3.UP)

func _process(_d: float) -> void:
	_f += 1
	if _f == 8:
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			print("SCALE-TEST shot %dx%d" % [img.get_width(), img.get_height()])
			print("SHOT_B64 " + Marshalls.raw_to_base64(img.save_png_to_buffer()))
	if _f == 10:
		get_tree().quit()
