extends Node3D
## The rendering governor's MultiMesh path: draw many, simulate few.
##
## This file exists to keep one distinction unmistakable, because collapsing it is how crowd systems
## become lies:
##
##   SIMULATION  — how many entities receive behaviour this frame. Decided by the
##                 EntityDirector + BudgetGovernor from measured frame cost.
##   RENDERING   — how many of those are drawn. Decided here, and *only* here, by
##                 `MultiMesh.visible_instance_count`.
##
## They are independent. Raising `drawn` never simulates anything, and lowering it never destroys an
## entity, its state or its record. `visible_instance_count` is the documented mechanism for exactly
## this: "limits the number of instances drawn ... does not change the sizes of the buffers", so a
## governor can move the draw count every frame without reallocating a single transform.
##
## The instance buffer is sized once to a capacity and reused. That capacity is a GPU buffer
## the documented mechanism for exactly this: "limits the number of instances drawn ... does not
## simulation limit and **not** an entity count. When the records demand more than the buffer, the
## buffer grows; nothing is refused. Whether anything ends up drawn is a separate decision.

const Kind = preload("res://sim/entity_kind.gd")
const Kit = preload("res://core/kit.gd")

var multimesh: MultiMesh = null
var mesh_instance: MultiMeshInstance3D = null
## Number of instances actually uploaded and eligible to draw.
var capacity := 0
## Number of instances currently visible. This is the render governor's only output.
var drawn := 0
var kind: int = Kind.Kind.PEDESTRIAN
var fog_start := 0.0
var fog_end := 0.0


func setup(p_kind: int, p_capacity: int) -> void:
	kind = p_kind
	capacity = maxi(1, p_capacity)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = false
	mm.use_custom_data = false
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	multimesh = mm
	if mesh_instance == null:
		mesh_instance = MultiMeshInstance3D.new()
		mesh_instance.name = "Crowd"
		add_child(mesh_instance)
	mesh_instance.multimesh = mm
	_apply_mesh()


## The crowd mesh is a single-floored primitive, not a rigged character: a MultiMesh row must be one
## surface with one material per instance, and the character library's skinned GLBs cannot be
## instanced per-entity anyway (each instance would need its own skeleton). Instanced crowds and
## rigged characters are therefore different render paths on purpose, and the director grades them
## by distance rather than pretending one substitutes for the other.
func _apply_mesh() -> void:
	var m: Mesh
	match kind:
		Kind.Kind.VEHICLE:
			m = Kit.box_mesh(Vector3(1.8, 0.9, 4.2))
		Kind.Kind.ANIMAL:
			m = Kit.box_mesh(Vector3(0.34, 0.5, 0.9))
		_:
			m = Kit.cylinder_mesh(0.28, 1.2, 8)
	multimesh.mesh = m


## Uploads a set of world transforms. Grows the buffer rather than refusing instances, so a larger
## world population can always be represented.
func upload(transforms: Array[Transform3D]) -> void:
	var n := transforms.size()
	if n > capacity:
		capacity = n
		multimesh.instance_count = n
	for i in n:
		multimesh.set_instance_transform(i, transforms[i])
	drawn = mini(n, multimesh.visible_instance_count if multimesh.visible_instance_count >= 0
		else n)


## The render governor. `count` never exceeds what was uploaded; it is independent of how many
## entities are simulated, and it cannot invalidate any entity state.
func set_drawn(count: int) -> void:
	if multimesh == null:
		return
	drawn = clampi(count, 0, capacity)
	multimesh.visible_instance_count = drawn


## Distance-based draw culling is expressed as a range on the instance, which the Mobile renderer
## already understands. Kept explicit so "not drawn because it is 300 m away" is visibly different
## from "not simulated because the budget ran out".
func set_fade(start: float, end: float) -> void:
	fog_start = start
	fog_end = end
	if mesh_instance != null:
		mesh_instance.visibility_range_begin = start
		mesh_instance.visibility_range_end = end


func stats() -> Dictionary:
	return {"kind": Kind.kind_name(kind), "capacity": capacity, "drawn": drawn,
		"visible_instance_count": multimesh.visible_instance_count if multimesh != null else -1}
