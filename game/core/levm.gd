extends RefCounted
## LEVM loader — builds real Godot meshes at runtime from converted asset data.
##
## The export template has the glTF modules compiled out (proved two ways: the script class is
## absent, and `ClassDB.class_exists("GLTFDocument")` is false). Godot therefore cannot import a
## .glb at runtime. But ArrayMesh, Image, ImageTexture and StandardMaterial3D are core engine
## classes and are present, so geometry, textures and materials can be rebuilt by hand.
##
## `tools/pipeline/convert_mesh.py` writes the LEVM format offline. This reads it back into an
## ordinary Node3D with real MeshInstance3D children, real materials and real textures — usable by
## the renderer, lighting and physics like any imported scene.
##
## Section order is header, textures, materials, surfaces, so this reads in one forward pass.

const MAGIC := "LEVM"
## Version 2 added the optional SKIN section. The static geometry layout is unchanged, so this
## loader accepts both: it reads the material block and surfaces exactly as before, and simply
## ignores anything after them. Skinned characters use core/levm_skinned.gd.
const VERSION_MIN := 1
const VERSION_MAX := 2

## Counts textures that failed to decode across every load. The export template has no JPEG
## loader, so a JPEG texture renders the surface flat white; the pipeline converts to PNG offline
## and this counter is what proves it stayed that way. The test suite asserts it is zero.
static var decode_failures := 0


## Returns a Node3D, or null with an error pushed. Never returns a half-built tree silently.
static func load_file(path: String) -> Node3D:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("LEVM: cannot open %s (%d)" % [path, FileAccess.get_open_error()])
		return null

	if f.get_buffer(4).get_string_from_utf8() != MAGIC:
		push_error("LEVM: bad magic in " + path)
		return null
	var version := f.get_32()
	if version < VERSION_MIN or version > VERSION_MAX:
		push_error("LEVM: unsupported version %d in %s" % [version, path])
		return null

	var root := Node3D.new()
	root.name = _str(f)

	# ---- textures ----
	var textures: Array[ImageTexture] = []
	var tex_count := f.get_32()
	for i in tex_count:
		var tex_name := _str(f)  # recorded by the writer, not needed at runtime
		var tex_mime := _str(f)  # ditto
		var size := f.get_32()
		var bytes := f.get_buffer(size)
		var img := Image.new()
		var err := OK
		if bytes.size() > 8 and bytes[0] == 0x89 and bytes[1] == 0x50:
			err = img.load_png_from_buffer(bytes)
		elif bytes.size() > 2 and bytes[0] == 0xFF and bytes[1] == 0xD8:
			err = img.load_jpg_from_buffer(bytes)
		else:
			err = ERR_FILE_UNRECOGNIZED
		if err != OK:
			decode_failures += 1
			push_warning("LEVM: texture %d failed to decode in %s" % [i, path])
			textures.append(null)
		else:
			textures.append(ImageTexture.create_from_image(img))

	# ---- materials ----
	var materials: Array[StandardMaterial3D] = []
	var mat_count := f.get_32()
	for i in mat_count:
		var mname := _str(f)
		var albedo := Color(f.get_float(), f.get_float(), f.get_float(), f.get_float())
		var metallic := f.get_float()
		var roughness := f.get_float()
		var tex_index := f.get_32()
		var er := f.get_float()
		var eg := f.get_float()
		var eb := f.get_float()
		var energy := f.get_float()

		var m := StandardMaterial3D.new()
		m.resource_name = mname
		m.albedo_color = albedo
		m.metallic = clampf(metallic, 0.0, 1.0)
		m.roughness = clampf(roughness, 0.0, 1.0)
		if tex_index >= 0 and tex_index < textures.size() and textures[tex_index] != null:
			m.albedo_texture = textures[tex_index]
		if energy > 0.0:
			m.emission_enabled = true
			m.emission = Color(er, eg, eb)
			m.emission_energy_multiplier = energy
		materials.append(m)

	# ---- surfaces ----
	var surface_count := f.get_32()
	for i in surface_count:
		var sname := _str(f)
		var vcount := f.get_32()
		var icount := f.get_32()

		var positions := PackedVector3Array()
		positions.resize(vcount)
		for v in vcount:
			positions[v] = Vector3(f.get_float(), f.get_float(), f.get_float())

		var normals := PackedVector3Array()
		normals.resize(vcount)
		for v in vcount:
			normals[v] = Vector3(f.get_float(), f.get_float(), f.get_float())

		var uvs := PackedVector2Array()
		uvs.resize(vcount)
		for v in vcount:
			uvs[v] = Vector2(f.get_float(), f.get_float())

		var indices := PackedInt32Array()
		indices.resize(icount)
		for v in icount:
			indices[v] = f.get_32()

		var mat_index := f.get_32()

		# Optional vertex colours. Several acquired kits get their whole look from COLOR_0 with a
		# plain white texture; without this they render as blank white solids.
		var colors := PackedColorArray()
		if f.get_32() == 1:
			colors.resize(vcount)
			for v in vcount:
				colors[v] = Color(f.get_float(), f.get_float(), f.get_float(), f.get_float())

		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = positions
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = indices
		if colors.size() == vcount:
			arrays[Mesh.ARRAY_COLOR] = colors

		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

		var mi := MeshInstance3D.new()
		mi.name = sname if sname != "" else "Surface%d" % i
		mi.mesh = mesh
		if mat_index >= 0 and mat_index < materials.size():
			mi.material_override = materials[mat_index]
		# Vertex colours need the material to ask for them.
		if colors.size() == vcount and mi.material_override is StandardMaterial3D:
			var vm := mi.material_override as StandardMaterial3D
			vm.vertex_color_use_as_albedo = true
		root.add_child(mi)

	root.set_meta("levm_triangles", _count_triangles(root))
	return root


static func _count_triangles(root: Node) -> int:
	var total := 0
	for child in root.get_children():
		if child is MeshInstance3D and child.mesh != null:
			for si in child.mesh.get_surface_count():
				var arr: Array = child.mesh.surface_get_arrays(si)
				var idx = arr[Mesh.ARRAY_INDEX]
				if idx != null:
					total += idx.size() / 3
	return total


static func _str(f: FileAccess) -> String:
	var n := f.get_32()
	if n <= 0 or n > 65536:
		return ""
	return f.get_buffer(n).get_string_from_utf8()
