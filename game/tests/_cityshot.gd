extends SceneTree
## One establishing-shot candidate per process, so the SubViewport renders a settled frame.
## CAM_POS="x,y,z" LOOK_AT="x,y,z" SHOT_OUT=path
var _vp: SubViewport
var _f := 0
func _initialize() -> void:
	_vp = SubViewport.new(); _vp.size = Vector2i(640, 360)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path("res://assets/models/ashfield_buildings.glb"), st)
	var scene := doc.generate_scene(st) as Node3D
	_vp.add_child(scene)
	var cam := Camera3D.new()
	cam.far = 5000.0
	cam.near = 0.05
	cam.fov = 55.0
	cam.position = _v(OS.get_environment("CAM_POS"))
	_vp.add_child(cam)
	cam.look_at(_v(OS.get_environment("LOOK_AT")), Vector3.UP)
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.light_energy = 2.2
	sun.rotation_degrees = Vector3(-40, -130, 0)
	_vp.add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.45, 0.50, 0.58)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.65, 0.72)
	e.ambient_light_energy = 1.0
	env.environment = e
	_vp.add_child(env)
	print("CITY cam=%s look=%s" % [cam.position, _v(OS.get_environment("LOOK_AT"))])
	# Report what is actually there: one surface's bounds per building tells us where the district is, which a
	# single mesh AABB spanning 150 m does not.
	var mi := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	for si in mi.mesh.get_surface_count():
		if si >= 12:
			break
		var arr: Array = mi.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if verts.is_empty():
			continue
		var lo := verts[0]; var hi := verts[0]
		for v in verts:
			lo = lo.min(v); hi = hi.max(v)
		print("CITY surf%d n=%d lo=(%.1f,%.1f,%.1f) hi=(%.1f,%.1f,%.1f)" % [si, verts.size(), lo.x, lo.y, lo.z, hi.x, hi.y, hi.z])
func _v(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))
func _process(_d: float) -> bool:
	_f += 1
	if _f == 5:
		_vp.get_texture().get_image().save_png(OS.get_environment("SHOT_OUT"))
		quit(); return true
	return false
