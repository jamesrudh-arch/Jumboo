extends RefCounted
## Wavefront OBJ loader.
##
## Godot 4.7.2 here has no glTF importer (docs/evidence/probe/engine-capabilities.txt), so
## cooked models arrive as OBJ: one vertex block per material, MTL for colour and texture.
## Produces a single ArrayMesh with one surface per material so a car body and its windows
## stay separately shaded.

const MAX_CACHE := 96
static var _cache: Dictionary = {}


static func load_mesh(obj_path: String) -> ArrayMesh:
	var key := obj_path
	if _cache.has(key):
		return _cache[key]
	var text := FileAccess.get_file_as_string(obj_path)
	if text.is_empty():
		push_error("ObjMesh: cannot read " + obj_path)
		return null
	var mesh := parse(text, obj_path.get_base_dir())
	if mesh != null:
		if _cache.size() > MAX_CACHE:
			_cache.clear()
		_cache[key] = mesh
	return mesh


static func _mtl_colors(dir: String, mtl_name: String) -> Dictionary:
	var out: Dictionary = {}
	if mtl_name.is_empty():
		return out
	var text := FileAccess.get_file_as_string(dir.path_join(mtl_name))
	if text.is_empty():
		return out
	var cur := ""
	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if line.begins_with("newmtl "):
			cur = line.substr(7).strip_edges()
			out[cur] = {"color": Color(0.8, 0.8, 0.8), "map": ""}
		elif line.begins_with("Kd ") and cur != "":
			var p := line.substr(3).split(" ", false)
			if p.size() >= 3:
				out[cur]["color"] = Color(p[0].to_float(), p[1].to_float(), p[2].to_float())
		elif line.begins_with("map_Kd ") and cur != "":
			out[cur]["map"] = line.substr(7).strip_edges()
	return out


static func parse(text: String, dir: String) -> ArrayMesh:
	var v: Array[Vector3] = []
	var vt: Array[Vector2] = []
	var buckets: Dictionary = {}  # material name -> {v: PackedVector3Array, n, uv, idx}
	var order: Array[String] = []
	var cur := "default"
	var mtl_file := ""
	var pending_faces: Array[String] = []

	for raw in text.split("\n"):
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("v "):
			var p := line.substr(2).split(" ", false)
			v.append(Vector3(p[0].to_float(), p[1].to_float(), p[2].to_float()))
		elif line.begins_with("vt "):
			var p := line.substr(3).split(" ", false)
			vt.append(Vector2(p[0].to_float(), p[1].to_float()))
		elif line.begins_with("mtllib "):
			mtl_file = line.substr(7).strip_edges()
		elif line.begins_with("usemtl "):
			cur = line.substr(7).strip_edges()
		elif line.begins_with("f "):
			if not buckets.has(cur):
				buckets[cur] = {"v": PackedVector3Array(), "uv": PackedVector2Array(), "idx": PackedInt32Array()}
				order.append(cur)
			var b: Dictionary = buckets[cur]
			var parts: PackedStringArray = line.substr(2).split(" ", false)
			if parts.size() < 3:
				continue
			var local: Array[int] = []
			for part in parts:
				var bits := part.split("/")
				var vi := bits[0].to_int() - 1
				if vi < 0 or vi >= v.size():
					continue
				var uvi := -1
				if bits.size() > 1 and not bits[1].is_empty():
					uvi = bits[1].to_int() - 1
				local.append(vi)
				b["v"].append(v[vi])
				b["uv"].append(vt[uvi] if uvi >= 0 and uvi < vt.size() else Vector2.ZERO)
			for i in range(1, local.size() - 1):
				var base: int = b["v"].size() - local.size()
				b["idx"].append(base)
				b["idx"].append(base + i)
				b["idx"].append(base + i + 1)

	if buckets.is_empty():
		push_error("ObjMesh: no faces parsed")
		return null

	var mats := _mtl_colors(dir, mtl_file)
	var mesh := ArrayMesh.new()
	for name in order:
		var b: Dictionary = buckets[name]
		if b["idx"].is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b["v"]
		arr[Mesh.ARRAY_TEX_UV] = b["uv"]
		arr[Mesh.ARRAY_INDEX] = b["idx"]
		# Flat normals from the triangle winding: the kits are faceted low-poly by design, and
		# a per-face normal keeps every corner crisp instead of rounding off a corrugated roof.
		arr[Mesh.ARRAY_NORMAL] = _flat_normals(b["v"], b["idx"])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat := StandardMaterial3D.new()
		var info: Dictionary = mats.get(name, {"color": Color(0.8, 0.8, 0.8), "map": ""})
		mat.albedo_color = info["color"]
		var map: String = info["map"]
		if not map.is_empty():
			var tex_path := dir.path_join(map)
			if ResourceLoader.exists(tex_path):
				mat.albedo_texture = load(tex_path)
			elif FileAccess.file_exists(tex_path):
				var img := Image.load_from_file(tex_path)
				if img != null and not img.is_empty():
					mat.albedo_texture = ImageTexture.create_from_image(img)
		mat.roughness = 0.82
		mat.metallic = 0.0
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh


static func _flat_normals(verts: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(verts.size())
	for t in range(0, idx.size() - 2, 3):
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		var fn := (b - a).cross(c - a)
		if fn.length_squared() > 1e-12:
			fn = fn.normalized()
		for k in 3:
			n[idx[t + k]] = fn
	return n
