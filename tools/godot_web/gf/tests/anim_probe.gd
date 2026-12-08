extends Node3D
## Renders each rig playing the clip the crowd actually uses. A rig can look right at bind pose and be
## torn apart by an animation; this is the frame that decides it.
const MODELS := ["readyplayer", "michelle", "xbot", "soldier"]
var _rigs: Array = []

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	sun.light_energy = 1.5
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.22, 0.25, 0.30)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.72, 0.8)
	e.ambient_light_energy = 1.2
	env.environment = e
	add_child(env)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24, 24)
	fl.mesh = pm
	add_child(fl)
	var cam := Camera3D.new()
	cam.fov = 42.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.1, 5.6)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	cam.current = true
	for i in MODELS.size():
		var sc = load("res://sim/skinned_character.gd").load_file(
			"res://assets_skinned/%s.levmsk" % MODELS[i])
		if sc == null:
			continue
		add_child(sc.root)
		sc.root.position = Vector3(float(i) * 1.45 - 2.2, 0.0, 0.0)
		sc.root.rotation_degrees = Vector3(0, 180, 0)
		if sc.has_clip("Walk_Loop"):
			sc.play("Walk_Loop")
		_rigs.append(sc)
	print("ANIM models=%s" % str(MODELS))
	for i in 70:
		await get_tree().process_frame
	print("ANIM SHOT")
	for i in 10:
		await get_tree().process_frame
	print("ANIM DONE")


func _process(delta: float) -> void:
	for sc in _rigs:
		sc.advance(delta)
