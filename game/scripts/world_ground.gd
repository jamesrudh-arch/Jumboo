extends StaticBody3D
## Arena fix: every scene shipped a StaticBody3D named "Ground" whose CollisionShape3D had no shape
## assigned, so the floor had no collision and the player fell through the world on spawn. The shape is
## generated here at load time so it cannot silently go missing again, and it is sized from the exported
## extents rather than hard-coded in the scene file.

@export var ground_size := Vector3(400.0, 1.0, 400.0) :
	set(value):
		ground_size = value
		_rebuild()

@onready var _shape_node: CollisionShape3D = $Shape

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	var node: CollisionShape3D = null
	if is_inside_tree() and has_node("Shape"):
		node = $Shape
	elif _shape_node != null:
		node = _shape_node
	if node == null:
		return
	var box := BoxShape3D.new()
	box.size = ground_size
	node.shape = box
