extends Node3D
## Three rigs walking, seen from the front. Used to decide, from a frame rather than a number, whether
## a rig's arms read as a walk. The question this answers is exactly the one the crowd acceptance
## requirement asks, and it is kept because a 67-degree elevation figure means nothing to a reviewer.
const MODELS := ["readyplayer", "soldier", "michelle"]
var _rigs: Array = []

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 25.0, 0.0)
	sun.light_energy = 1.6
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.25, 0.28, 0.33)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.82, 0.9)
	e.ambient_light_energy = 1.4
	env.environment = e
	add_child(env)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	fl.mesh = pm
	add_child(fl)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.05, 6.2)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	cam.current = true
	for i in MODELS.size():
		var sc = load("res://sim/skinned_character.gd").load_file(
			"res://assets_skinned/%s.levmsk" % MODELS[i])
		if sc == null:
			continue
		add_child(sc.root)
		sc.root.position = Vector3(float(i) * 1.5 - 1.5, 0.0, 0.0)
		sc.play("Walk_Loop")
		sc.set_anim_level(0)
		_rigs.append(sc)
	for f in 90:
		await get_tree().process_frame
		for sc in _rigs:
			sc.advance(1.0 / 60.0)
	print("ARMPROBE left=readyplayer middle=soldier right=michelle")
	print("SHOT_AT arm_posture")
	for i in 8:
		await get_tree().process_frame
	print("ARMPROBE DONE")
