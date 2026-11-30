extends SceneTree

## Does this engine build actually run 3D physics?
##
## The street's floor would not stop the player, and the diagnostic said the static
## body was missing from the tree while its collision shape was present. Before
## redesigning the level around that, check whether the *physics server* is there at
## all: a browser build can be compiled without it, and then no amount of level
## geometry will hold anybody up.

func _initialize() -> void:
	print("PHYS server: ", ClassDB.class_exists("PhysicsServer3D"))
	print("PHYS static_body: ", ClassDB.class_exists("StaticBody3D"))
	print("PHYS world3d: ", ClassDB.class_exists("World3D"))
	var space := PhysicsServer3D.space_create()
	print("PHYS space created: ", space)
	PhysicsServer3D.space_set_active(space, true)
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_space(body, space)
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, Vector3(20, 2, 20))
	PhysicsServer3D.body_add_shape(body, shape)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM,
		Transform3D(Basis(), Vector3(0, -1, 0)))
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = BoxShape3D.new()
	(params.shape as BoxShape3D).size = Vector3(0.5, 0.5, 0.5)
	params.transform = Transform3D(Basis(), Vector3(0, 1, 0))
	params.collision_mask = 0xFFFFFFFF
	var direct := PhysicsServer3D.space_get_direct_state(space)
	print("PHYS direct_state: ", direct != null)
	if direct:
		var hits := direct.intersect_shape(params, 4)
		print("PHYS shape query hits: ", hits.size())
	quit(0)
