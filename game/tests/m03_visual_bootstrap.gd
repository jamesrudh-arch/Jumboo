extends Node3D
## Visual qualification harness only. It seeds an in-memory completed-M02 prerequisite, then instantiates
## the unmodified production M03 scene so capture is of the actual game content, not a mock-up.


func _ready() -> void:
	call_deferred("_mount_production_scene")


func _mount_production_scene() -> void:
	var packed := load("res://scenes/m03_name_in_the_wall.tscn") as PackedScene
	if not packed:
		push_error("M03 visual qualification could not load production scene")
		return
	var game := packed.instantiate() as Node3D
	var runtime: Node = game.get_node("MissionRuntime")
	runtime.completed[2] = true
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	for node in game.find_children("*","Camera3D",true,false):
		(node as Camera3D).current=false
	var cam := Camera3D.new()
	cam.name="M03QualificationCamera"
	cam.fov=64
	cam.far=250
	add_child(cam)
	cam.look_at_from_position(Vector3(5.8,14.2,8.5),Vector3(-3.1,5.0,-7.4),Vector3.UP)
	cam.current=true
	print("M03 VISUAL FIXTURE: production M03 scene active; only prerequisite M02 completion seeded in memory")
