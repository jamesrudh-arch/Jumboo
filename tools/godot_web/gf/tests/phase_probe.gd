extends Node3D
## One model at four phases of Walk_Loop, side by side, seen from the front.
##
## A single frame cannot answer "is the arm permanently raised" - it cannot distinguish a broken pose
## from a body caught mid-swing. Four phases of one model in a row makes the whole cycle visible at
## once: a natural walk sweeps the arms forward and back with the hands staying LOW, while a broken
## retarget parks them high and moves them little.
const MODELS := ["readyplayer", "soldier", "michelle"]
const PHASES := [0.0, 0.25, 0.5, 0.75]
const SPACING := 1.05
var _rigs: Array = []


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32.0, 18.0, 0.0)
	sun.light_energy = 1.7
	add_child(sun)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.30, 0.33, 0.38)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.87, 0.95)
	e.ambient_light_energy = 1.5
	env.environment = e
	add_child(env)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	fl.mesh = pm
	add_child(fl)
	var cam := Camera3D.new()
	cam.fov = 26.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.0, 4.6)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	cam.current = true
	for model in MODELS:
		for sc in _rigs:
			sc.root.queue_free()
		_rigs.clear()
		for col in PHASES.size():
			var sc = load("res://sim/skinned_character.gd").load_file(
				"res://assets_skinned/%s.levmsk" % model)
			if sc == null:
				continue
			add_child(sc.root)
			sc.root.position = Vector3(float(col) * SPACING - 1.575, 0.0, 0.0)
			sc.play("Walk_Loop")
			sc.set_anim_level(0)
			sc._time = sc.rig.clips["Walk_Loop"].duration * float(PHASES[col])
			sc._has_pose = false
			sc.write_first_pose()
			_rigs.append(sc)
		await get_tree().process_frame
		print("PHASE model=%s phases=0,0.25,0.5,0.75" % model)
		print("SHOT_AT phase_%s" % model)
		for i in 6:
			await get_tree().process_frame
	print("PHASEPROBE DONE")
