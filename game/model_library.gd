extends RefCounted

## Loads a cooked model record and builds it as a Node3D.
##
## The engine build that ships to the browser is compiled without glTF, so every model that
## is authored in Blender is cooked to this record by `tools/cook_models.mjs` and assembled
## here. That keeps one source of truth for geometry: the model is modelled once, properly,
## in Blender, and the game shows exactly that mesh - not a GDScript approximation of it
## living beside it, which is how the city's cars and animals drifted away from their art.
##
## Record format, matching `brand_geometry.gd`: one `.bin` holding all positions, then all
## normals, then all int32 indices; one `.json` giving the vertex and index slice of each
## surface plus its colour and PBR factors.

const DIR := "res://asset_records/models/"


## True when `name` was cooked.
static func exists(name: String) -> bool:
	return FileAccess.file_exists(DIR + name + ".json") and FileAccess.file_exists(DIR + name + ".bin")


## Every cooked model name on disk.
static func names() -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(DIR)
	if dir == null:
		return out
	for file in dir.get_files():
		if file.ends_with(".json"):
			out.append(file.get_basename())
	return out


## Builds the model. Returns null if the record is missing or short.
##
## `material_override`, when given, is applied to every surface - useful for a flock of
## birds that should share one material instead of one per instance.
static func build(name: String, material_override: Material = null) -> Node3D:
	var meta_path := DIR + name + ".json"
	var bin_path := DIR + name + ".bin"
	if not FileAccess.file_exists(meta_path) or not FileAccess.file_exists(bin_path):
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not parsed is Dictionary:
		return null
	var meta: Dictionary = parsed
	var raw := FileAccess.get_file_as_bytes(bin_path)
	var verts := int(meta.get("verts", 0))
	var indices := int(meta.get("indices", 0))
	var pos_bytes := verts * 3 * 4
	var idx_bytes := indices * 4
	var nor_bytes := pos_bytes if bool(meta.get("has_normals", true)) else 0
	if raw.size() < pos_bytes + nor_bytes + idx_bytes:
		push_error("Cooked model %s is short: %d bytes" % [name, raw.size()])
		return null

	var root := Node3D.new()
	root.name = name.capitalize()
	var idx_off := pos_bytes + nor_bytes
	for surface in meta.get("surfaces", []):
		var count := int(surface.get("count", 0))
		var index_count := int(surface.get("indexCount", 0))
		if count <= 0 or index_count <= 0:
			continue
		var vert_offset := int(surface.get("vertOffset", 0))
		var pos_start := vert_offset * 12
		var positions := raw.slice(pos_start, pos_start + count * 12).to_float32_array()
		if positions.size() != count * 3:
			push_error("Cooked model %s surface %s has a bad position block" % [name, surface.get("name", "?")])
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _to_vectors(positions, count)
		if bool(surface.get("hasNormals", false)):
			var nor_start := pos_bytes + vert_offset * 12
			var normals := raw.slice(nor_start, nor_start + count * 12).to_float32_array()
			if normals.size() == count * 3:
				arrays[Mesh.ARRAY_NORMAL] = _to_vectors(normals, count)
		var ind_start := idx_off + int(surface.get("indexOffset", 0)) * 4
		var flats := raw.slice(ind_start, ind_start + index_count * 4).to_int32_array()
		if flats.size() != index_count:
			push_error("Cooked model %s surface %s has a bad index block" % [name, surface.get("name", "?")])
			continue
		arrays[Mesh.ARRAY_INDEX] = flats
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(0, String(surface.get("name", "surface")))
		var node := MeshInstance3D.new()
		node.name = String(surface.get("name", "Surface"))
		node.mesh = mesh
		node.material_override = material_override if material_override != null else _material(surface)
		root.add_child(node)
	return root


## The same model as a single `ArrayMesh`, one surface per cooked surface, with each
## surface's material set on the mesh itself.
##
## `build()` returns a node per surface, which is right for something that needs named parts
## (the call scene finds "phone grip control" by name). For a prop dropped into a city, a
## single mesh is what is wanted: it is one draw call per material and it can be instanced.
static func build_mesh(name: String) -> ArrayMesh:
	var meta_path := DIR + name + ".json"
	var bin_path := DIR + name + ".bin"
	if not FileAccess.file_exists(meta_path) or not FileAccess.file_exists(bin_path):
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not parsed is Dictionary:
		return null
	var meta: Dictionary = parsed
	var raw := FileAccess.get_file_as_bytes(bin_path)
	var verts := int(meta.get("verts", 0))
	var indices := int(meta.get("indices", 0))
	var pos_bytes := verts * 3 * 4
	var idx_bytes := indices * 4
	var nor_bytes := pos_bytes if bool(meta.get("has_normals", true)) else 0
	if raw.size() < pos_bytes + nor_bytes + idx_bytes:
		push_error("Cooked model %s is short: %d bytes" % [name, raw.size()])
		return null
	var mesh := ArrayMesh.new()
	var idx_off := pos_bytes + nor_bytes
	var surface_index := 0
	for surface in meta.get("surfaces", []):
		var count := int(surface.get("count", 0))
		var index_count := int(surface.get("indexCount", 0))
		if count <= 0 or index_count <= 0:
			continue
		var vert_offset := int(surface.get("vertOffset", 0))
		var pos_start := vert_offset * 12
		var positions := raw.slice(pos_start, pos_start + count * 12).to_float32_array()
		if positions.size() != count * 3:
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _to_vectors(positions, count)
		if bool(surface.get("hasNormals", false)):
			var nor_start := pos_bytes + vert_offset * 12
			var normals := raw.slice(nor_start, nor_start + count * 12).to_float32_array()
			if normals.size() == count * 3:
				arrays[Mesh.ARRAY_NORMAL] = _to_vectors(normals, count)
		var ind_start := idx_off + int(surface.get("indexOffset", 0)) * 4
		var flats := raw.slice(ind_start, ind_start + index_count * 4).to_int32_array()
		if flats.size() != index_count:
			continue
		arrays[Mesh.ARRAY_INDEX] = flats
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface_index, _material(surface))
		mesh.surface_set_name(surface_index, String(surface.get("name", "surface")))
		surface_index += 1
	if surface_index == 0:
		return null
	return mesh


static func _to_vectors(flats: PackedFloat32Array, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(count)
	for i in count:
		out[i] = Vector3(flats[i * 3], flats[i * 3 + 1], flats[i * 3 + 2])
	return out


static func _material(surface: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var c: Array = surface.get("color", [0.75, 0.75, 0.75])
	mat.albedo_color = Color(float(c[0]), float(c[1]), float(c[2]))
	mat.metallic = float(surface.get("metallic", 0.0))
	mat.roughness = float(surface.get("roughness", 0.6))
	# Blender puts feathers, fur and cloth on the rough end and metal on the smooth end, and
	# the difference is most of what makes a surface read as a real material.
	mat.roughness = clampf(mat.roughness, 0.06, 1.0)
	return mat
