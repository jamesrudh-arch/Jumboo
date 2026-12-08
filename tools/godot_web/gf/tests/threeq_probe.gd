extends Node3D
## Close-up of the shoulder/upper-arm region across four phases, for BOTH soldier and readyplayer.
## The acceptance criterion "no distorted shoulders / no unexpected deformation" can only be judged
## from a frame where the shoulders fill enough pixels to see them.
const MODELS := ["readyplayer", "soldier", "michelle"]
const PHASES := [0.0, 0.25, 0.5, 0.75]
const SPACING := 1.05
var _rigs: Array = []


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30.0, 22.0, 0.0)
	sun.light_energy = 1.8
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10.0, -140.0, 0.0)
	fill.light_energy = 0.7
	add_child(fill)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.30, 0.33, 0.38)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.87, 0.95)
	e.ambient_light_energy = 1.6
	env.environment = e
	add_child(env)
	var cam := Camera3D.new()
	cam.fov = 30.0
	add_child(cam)
	# Frame the shoulders: aim at roughly chest height, close in.
	# Side-on view. A fore-aft arm swing is invisible from directly in front: the hands travel toward
	# and away from the camera. Only a side view shows the arm actually moving through the cycle.
	# Three-quarter view: a fore-aft arm swing is invisible from directly in front (the hands travel
	# toward and away from the camera), and a pure side view hides the left/right symmetry. A 3/4
	# angle shows both at once.
	cam.position = Vector3(1.85, 1.30, 3.95)
	cam.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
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
			sc.root.position = Vector3(float(col) * SPACING - 1.17, 0.0, 0.0)
			sc.play("Walk_Loop")
			sc.set_anim_level(0)
			sc._time = sc.rig.clips["Walk_Loop"].duration * float(PHASES[col])
			sc._has_pose = false
			sc.write_first_pose()
			_rigs.append(sc)
		await get_tree().process_frame
		print("THREEQ model=%s" % model)
		print("SHOT_AT threeq_%s" % model)
		for i in 6:
			await get_tree().process_frame
	print("SHOULDERPROBE DONE")
