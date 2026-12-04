extends RefCounted

## Builds the approved identity models from cooked geometry when glTF is unavailable.
##
## The engine build that ships to the browser is compiled without glTF support: on it
## `ClassDB.class_exists("GLTFDocument")` is false and a `.glb` on disk cannot be
## loaded, so the opening has no models and draws nothing but the clear colour. The
## native build has glTF and keeps loading the `.glb` directly — this is the fallback,
## and it is the same geometry, cooked from the same file by
## `tools/cook_brand_geometry.mjs`, so both builds show the same opening.
##
## The cooked form is one binary of positions, then normals, then int32 indices, with
## a JSON sidecar giving each surface's slice. Surfaces become one ArrayMesh each, as
## glTF import would produce, so callers keep addressing parts by name.

const COOKED_DIR := "res://asset_records/brand_cooked/"
# The .glb files are not preloaded: a build without glTF has no loader for the
# extension, and preloading one is a parse error before any code runs.


## True when this build can read glTF itself.
static func has_gltf() -> bool:
	return ClassDB.class_exists("GLTFDocument")


## Loads a model by its cooked name ("wordmark", "icon"), or null if not cooked.
static func load_model(cooked_name: String) -> Node3D:
	var meta_path := COOKED_DIR + cooked_name + ".json"
	var bin_path := COOKED_DIR + cooked_name + ".bin"
	if not FileAccess.file_exists(meta_path) or not FileAccess.file_exists(bin_path):
		return null
	var meta = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	if not meta is Dictionary:
		return null
	var raw := FileAccess.get_file_as_bytes(bin_path)
	var verts := int(meta.get("verts", 0))
	var indices := int(meta.get("indices", 0))
	# Layout: positions (verts*3 f32), normals (verts*2+... optional per block), indices.
	# The cook writes all positions, then all normals, then all indices, so each block
	# is located by accumulating what the surfaces declare.
	var pos_bytes := verts * 3 * 4
	var idx_bytes := indices * 4
	var normals_present := bool(meta.get("has_normals", true))
	var nor_bytes := pos_bytes if normals_present else 0
	if raw.size() < pos_bytes + nor_bytes + idx_bytes:
		push_error("Cooked %s is short: %d bytes" % [cooked_name, raw.size()])
		return null

	var root := Node3D.new()
	root.name = cooked_name.capitalize()
	var pos_off := 0
	var nor_off := pos_bytes
	var idx_off := pos_bytes + nor_bytes
	for surface in meta.get("surfaces", []):
		var count := int(surface["count"])
		var index_count := int(surface["indexCount"])
		if count <= 0 or index_count <= 0:
			continue
		var flat_pos := raw.slice(pos_off, pos_off + count * 12).to_float32_array()
		var positions := PackedVector3Array()
		positions.resize(count)
		for i in count:
			positions[i] = Vector3(flat_pos[i * 3], flat_pos[i * 3 + 1], flat_pos[i * 3 + 2])
		var normals := PackedVector3Array()
		if normals_present:
			var flat_nor := raw.slice(nor_off, nor_off + count * 12).to_float32_array()
			normals.resize(count)
			for i in count:
				normals[i] = Vector3(flat_nor[i * 3], flat_nor[i * 3 + 1], flat_nor[i * 3 + 2])
		var idx := raw.slice(idx_off + int(surface["indexOffset"]) * 4, idx_off + (int(surface["indexOffset"]) + index_count) * 4).to_int32_array()

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		if normals_present:
			arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var instance := MeshInstance3D.new()
		instance.name = str(surface["name"]).replace(" ", "_")
		instance.mesh = mesh
		var colour: Array = surface.get("color", [0.75, 0.75, 0.75])
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(float(colour[0]), float(colour[1]), float(colour[2]))
		material.metallic = float(surface.get("metallic", 0.0))
		material.roughness = float(surface.get("roughness", 0.5))
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		instance.material_override = material
		root.add_child(instance)
		pos_off += count * 12
		nor_off += count * 12
	return root


## An animated call model from its recipe, or null when it has not been cooked.
static func load_recipe(name: String) -> Node3D:
	var dir := "res://asset_records/call/"
	var recipe := dir + name + ".json"
	var bin_path := dir + name + ".bin"
	if not FileAccess.file_exists(recipe) or not FileAccess.file_exists(bin_path):
		return null
	var builder := preload("res://model_recipe.gd").new(recipe, bin_path)
	if not builder.ok():
		return null
	return builder.build()


## The model at `path`, from glTF when this build has it and from cooked geometry
## otherwise. Returns null with `error` set when neither route can supply it.
static func load_any(path: String, cooked_name: String) -> Array:
	if has_gltf():
		if ResourceLoader.exists(path, "PackedScene"):
			var scene := load(path) as PackedScene
			if scene:
				return [scene.instantiate() as Node3D, ""]
		if FileAccess.file_exists(path):
			# Instantiated through ClassDB, never named as a type: on a build without
			# glTF the bare identifier is a parse error, and a typed cast is one too.
			var document = ClassDB.instantiate("GLTFDocument")
			var state = ClassDB.instantiate("GLTFState")
			var result = document.append_from_file(path, state)
			if int(result) != OK:
				return [null, "Could not load 3D model: %s (error %d)" % [path, result]]
			var model = document.generate_scene(state) as Node3D
			if not model:
				return [null, "Could not create 3D scene: " + path]
			return [model, ""]
		return [null, "Missing 3D model: " + path]
	var cooked := load_model(cooked_name)
	if cooked:
		return [cooked, ""]
	return [null, "No glTF support in this build and no cooked geometry for " + path]
