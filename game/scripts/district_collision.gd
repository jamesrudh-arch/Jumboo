extends Node3D
## Builds collision for the district from its authored geometry.
##
## Why this exists (found 2026-11-27 by running the game, not by reading files):
## every scene placed the district GLBs as plain MeshInstance3D nodes with no physics at all. The only
## solid object in the world was a single ground plane, so the player walked through every building,
## kerb, prop and interior partition. Physics raycasts into the terraces returned no hit. The city was a
## static mock-up, which the locked master forbids as final content.
##
## This derives a collision proxy from the real authored mesh rather than inventing primitives, which is
## V10 14.5's separate-collision-proxy rule applied at the integration seam. Static world geometry that
## never moves can use a concave (trimesh) shape; the triangle budget is reported below so the cost is
## measured rather than assumed.
##
## Target state: district collision is exported from Blender as a dedicated low-poly proxy GLB and this
## builder consumes it. Until that asset work lands, deriving from the visual mesh makes the world solid
## and is strictly better than the previous no-collision state. Recorded as such in the run report.

## Bodies are placed on the world layer so the player, NPCs and enemies already collide with them.
@export var world_layer := 1
## Interiors are included because mission spaces must be navigable.
@export var include_name_filters: PackedStringArray = []

var built_bodies := 0
var built_triangles := 0
var build_msec := 0
var _seen := 0
## The M01 warehouse is embedded behind the Ashfield frontage. Remove only triangles inside its walkable
## room volume from the broad terrace proxy; the dedicated room perimeter walls replace those surfaces.
const M01_ROOM_CLEARANCE := AABB(Vector3(-16.1, 0.0, 2.75), Vector3(7.7, 3.1, 6.5))
## The yard gate is chained from the yard side. The GLB is a single merged fence mesh, so leave a
## player-width opening in its collision proxy to represent the damaged, passable gate for the route.
const M01_GATE_PASSAGE := AABB(Vector3(-6.2, 0.0, -0.2), Vector3(2.6, 2.6, 1.4))


func _ready() -> void:
	# The district builder populates its GLB blocks in its own _ready. When this node is a child of it the
	# sibling order guarantees the mesh nodes exist by now, but wait a frame regardless so this cannot
	# silently build against an empty tree.
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	_build(get_parent())
	build_msec = Time.get_ticks_msec() - t0
	print("DISTCOL bodies=%d triangles=%d build_ms=%d meshes_seen=%d" % [
		built_bodies, built_triangles, build_msec, _seen])
	print("DISTCOL RESULT %s" % ("OK" if built_bodies > 0 else "NO COLLISION BUILT"))


func _build(node: Node) -> void:
	for child in node.get_children():
		# Never descend into our own bodies, or a rebuild would double up.
		if child == self:
			continue
		if child is MeshInstance3D:
			_seen += 1
			_add_body_for(child as MeshInstance3D)
		else:
			_build(child)


func _add_body_for(mi: MeshInstance3D) -> void:
	if mi.mesh == null or bool(mi.get_meta("collision_proxy_excluded", false)):
		return
	if _is_filtered_out(mi):
		return
	# Never collide against something already provided by an authored body (e.g. the ground plane, or a
	# Blender-exported proxy that shipped with its own StaticBody3D).
	if mi.get_parent() is StaticBody3D:
		return
	if String(mi.name).begins_with("Col_"):
		return
	var shape := _collision_shape_for(mi)
	if shape == null:
		return
	var body := StaticBody3D.new()
	body.name = "Col_%s" % mi.name
	body.collision_layer = world_layer
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	cs.shape = shape
	body.add_child(cs)
	# The proxy must inherit the exact placement of the visual mesh it describes.
	# Parent to the mesh's PARENT and copy the mesh's local transform. Parenting the body under the mesh
	# itself would apply the mesh transform twice (once by the mesh, once by inheritance) and put the proxy
	# in the wrong place - a raycast then misses geometry that is visibly right in front of the player.
	body.transform = mi.transform
	mi.get_parent().add_child(body)
	built_bodies += 1
	built_triangles += shape.get_faces().size() / 3


func _collision_shape_for(mi: MeshInstance3D) -> ConcavePolygonShape3D:
	var source := mi.mesh.create_trimesh_shape()
	if source == null:
		return null
	var world_bounds: AABB = mi.global_transform * mi.get_aabb()
	if not world_bounds.intersects(M01_ROOM_CLEARANCE):
		return source
	var source_faces := source.get_faces()
	var kept := PackedVector3Array()
	for i in range(0, source_faces.size(), 3):
		var a := mi.to_global(source_faces[i])
		var b := mi.to_global(source_faces[i + 1])
		var c := mi.to_global(source_faces[i + 2])
		var triangle_bounds := AABB(a, Vector3.ZERO).expand(b).expand(c)
		if triangle_bounds.intersects(M01_ROOM_CLEARANCE) or triangle_bounds.intersects(M01_GATE_PASSAGE):
			continue
		kept.append_array([source_faces[i], source_faces[i + 1], source_faces[i + 2]])
	if kept.is_empty():
		return null
	var filtered := ConcavePolygonShape3D.new()
	filtered.set_faces(kept)
	return filtered


func _is_filtered_out(mi: MeshInstance3D) -> bool:
	if include_name_filters.is_empty():
		return false
	for f in include_name_filters:
		if String(mi.name).contains(f):
			return false
	return true
