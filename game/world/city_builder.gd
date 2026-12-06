extends RefCounted
## Turns CityLayout data into geometry.
##
## Every building in a district shares one of a handful of box meshes and one material, so a
## street of 300 facades costs a handful of draw calls instead of 300. That is the difference
## between a mobile scene and a tech demo: research/R02_ENGINE.md sets the safe budget at under
## 200 draw calls, and a city where every wall is its own MeshInstance3D blows it alone.
##
## Buildings are boxes with real floors, roof slabs and facade detail baked into the material's
## shader rather than modelled as separate geometry. Window bands come from the albedo, not from
## extra triangles.

const CityLayout = preload("res://core/city_layout.gd")

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
## Every facade material ever created, so the light level of the whole city can be changed in one
## call when the time of day moves. A material that baked its lit-window ratio at build time
## stayed dark at midnight, which made every window in the city look boarded up.
static var _facade_materials: Array[ShaderMaterial] = []


static func box_mesh() -> BoxMesh:
	if _mesh_cache.has("box"):
		return _mesh_cache["box"]
	var m := BoxMesh.new()
	m.size = Vector3.ONE
	_mesh_cache["box"] = m
	return m


## Tall building silhouette: a box with a slightly inset roof cap, so rooflines read as built
## rather than as loose primitives.
static func tower_mesh() -> ArrayMesh:
	if _mesh_cache.has("tower"):
		return _mesh_cache["tower"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Body: -0.5..0.5 in x/z, 0..1 in y.
	st.set_uv(Vector2(0, 0))
	var h := 0.5
	var pts := [
		Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h),
		Vector3(-h, 1, -h), Vector3(h, 1, -h), Vector3(h, 1, h), Vector3(-h, 1, h),
	]
	# sides: (bottom-a, bottom-b, top-b, top-a) wound outward, UV v runs with height
	var faces := [
		[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7],
	]
	for f in faces:
		var a: Vector3 = pts[f[0]]
		var b: Vector3 = pts[f[1]]
		var c: Vector3 = pts[f[2]]
		var d: Vector3 = pts[f[3]]
		_quad(st, a, b, c, d, 0.0, 1.0)
	# roof
	_quad(st, pts[4], pts[5], pts[6], pts[7], 0.0, 1.0)
	# floor
	_quad(st, pts[0], pts[3], pts[2], pts[1], 0.0, 1.0)
	st.generate_normals()
	var mesh := st.commit()
	_mesh_cache["tower"] = mesh
	return mesh


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, v0: float, v1: float) -> void:
	st.set_uv(Vector2(0, v0)); st.add_vertex(a)
	st.set_uv(Vector2(1, v0)); st.add_vertex(b)
	st.set_uv(Vector2(1, v1)); st.add_vertex(c)
	st.set_uv(Vector2(0, v0)); st.add_vertex(a)
	st.set_uv(Vector2(1, v1)); st.add_vertex(c)
	st.set_uv(Vector2(0, v1)); st.add_vertex(d)


## Per-district facade material. The palette is the reference city's, not a generic palette:
## rust-orange corrugated iron and bleached concrete in Ashfall, galvanised steel and container
## paint at the harbor, soot-dark brick and iron at the foundry, imported neon on the Velvet
## Mile, pale civic stone in Central, warm render and glass on the hillside.
static func facade_material(district_id: String, variant: int) -> ShaderMaterial:
	var key := district_id + ":" + str(variant)
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = _facade_shader()
	var wall := Color(0.4, 0.3, 0.25)
	var wall_b := Color(0.3, 0.28, 0.26)
	var floors := 3.2
	var bays := 2.6
	var win_w := 0.42
	var win_h := 0.52
	var g := 0.12
	var lit := 0.0
	var wet := 0.0
	match district_id:
		"ashfall":
			# Corrugated iron and unpainted block, faded by sun and rain.
			var ash := [Color(0.46, 0.23, 0.15), Color(0.33, 0.31, 0.29), Color(0.28, 0.25, 0.23),
				Color(0.50, 0.31, 0.18), Color(0.31, 0.34, 0.29)]
			wall = ash[variant % ash.size()]
			wall_b = ash[(variant + 2) % ash.size()]
			floors = 2.9
			bays = 2.2
			win_w = 0.34
			win_h = 0.44
			g = 0.22
			wet = 0.35
			# Ashfall has power, just not mains power: every household runs a generator, so at
			# night the windows are the only light in the street.
			lit = 0.62
		"rust_harbor":
			var rust := [Color(0.22, 0.28, 0.34), Color(0.55, 0.25, 0.13), Color(0.28, 0.40, 0.42),
				Color(0.36, 0.36, 0.38), Color(0.18, 0.24, 0.28)]
			wall = rust[variant % rust.size()]
			wall_b = rust[(variant + 3) % rust.size()]
			floors = 4.0
			bays = 3.0
			g = 0.18
		"foundry":
			var found := [Color(0.20, 0.19, 0.18), Color(0.30, 0.18, 0.13), Color(0.15, 0.16, 0.17),
				Color(0.33, 0.25, 0.19)]
			wall = found[variant % found.size()]
			wall_b = found[(variant + 1) % found.size()]
			floors = 5.0
			bays = 4.2
			win_w = 0.55
			win_h = 0.30
			g = 0.20
		"velvet_mile":
			var velvet := [Color(0.22, 0.15, 0.24), Color(0.30, 0.11, 0.19), Color(0.15, 0.15, 0.21),
				Color(0.34, 0.21, 0.27)]
			wall = velvet[variant % velvet.size()]
			wall_b = velvet[(variant + 2) % velvet.size()]
			floors = 3.6
			bays = 2.8
			win_w = 0.6
			win_h = 0.62
			lit = 0.45
			wet = 0.6
		"central":
			var civic := [Color(0.56, 0.54, 0.48), Color(0.47, 0.46, 0.43), Color(0.40, 0.40, 0.39),
				Color(0.52, 0.49, 0.44)]
			wall = civic[variant % civic.size()]
			wall_b = civic[(variant + 1) % civic.size()]
			floors = 3.8
			bays = 2.4
			win_w = 0.48
			win_h = 0.58
			g = 0.08
			lit = 0.2
		"gilded_heights":
			var gilded := [Color(0.62, 0.58, 0.50), Color(0.53, 0.50, 0.46), Color(0.45, 0.43, 0.41),
				Color(0.64, 0.60, 0.53)]
			wall = gilded[variant % gilded.size()]
			wall_b = gilded[(variant + 3) % gilded.size()]
			floors = 3.4
			bays = 3.2
			win_w = 0.40
			win_h = 0.55
			g = 0.06
			lit = 0.25
		_:
			wall = Color(0.4, 0.4, 0.4)
	m.set_shader_parameter("wall_color", wall)
	m.set_shader_parameter("wall_color_b", wall_b)
	m.set_shader_parameter("floor_height", floors)
	m.set_shader_parameter("bay_width", bays)
	m.set_shader_parameter("window_w", win_w)
	m.set_shader_parameter("window_h", win_h)
	m.set_shader_parameter("grain", g)
	m.set_shader_parameter("lit_ratio", lit)
	m.set_shader_parameter("wetness", wet)
	m.set_shader_parameter("glass_color", Color(0.05, 0.07, 0.09))
	m.set_meta("lit_ratio", lit)
	_mat_cache[key] = m
	_facade_materials.append(m)
	return m


## How many windows are lit, across the whole city, right now.
static func set_window_light(ratio: float) -> void:
	for m in _facade_materials:
		if not is_instance_valid(m):
			continue
		var base: float = float(m.get_meta("lit_ratio", 0.0))
		# Daytime has no lit windows; at night the district's own share applies, so a residential
		# block and a civic block do not light up identically.
		m.set_shader_parameter("lit_ratio", base * ratio)


static func _facade_shader() -> Shader:
	if _mat_cache.has("__facade_shader"):
		return _mat_cache["__facade_shader"]
	var sh: Shader = load("res://shaders/facade.gdshader")
	_mat_cache["__facade_shader"] = sh
	return sh


static func ground_material(district_id: String) -> ShaderMaterial:
	var key := "ground:" + district_id
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = _ground_shader()
	var base := Color(0.3, 0.3, 0.3)
	var wear := Color(0.2, 0.2, 0.2)
	var puddle := 0.0
	match district_id:
		"ashfall":
			base = Color(0.32, 0.24, 0.18); wear = Color(0.19, 0.17, 0.15); puddle = 0.35
		"rust_harbor":
			base = Color(0.25, 0.26, 0.27); wear = Color(0.14, 0.15, 0.16); puddle = 0.45
		"foundry":
			base = Color(0.19, 0.18, 0.18); wear = Color(0.10, 0.10, 0.10)
		"velvet_mile":
			base = Color(0.20, 0.19, 0.22); wear = Color(0.11, 0.11, 0.13); puddle = 0.3
		"central":
			base = Color(0.35, 0.34, 0.32); wear = Color(0.24, 0.23, 0.22); puddle = 0.12
		"gilded_heights":
			base = Color(0.33, 0.32, 0.26); wear = Color(0.22, 0.24, 0.19)
		"cemetery":
			base = Color(0.20, 0.24, 0.17); wear = Color(0.13, 0.16, 0.11)
		_:
			base = Color(0.3, 0.3, 0.3)
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("wear_color", wear)
	m.set_shader_parameter("puddle", puddle)
	_mat_cache[key] = m
	return m


static func _ground_shader() -> Shader:
	if _mat_cache.has("__ground_shader"):
		return _mat_cache["__ground_shader"]
	var sh: Shader = load("res://shaders/ground.gdshader")
	_mat_cache["__ground_shader"] = sh
	return sh


## Construct one district's static geometry under `parent`. Returns a report so the build log
## says what was actually made rather than asserting success.
static func build_district(parent: Node3D, district_id: String) -> Dictionary:
	var d := CityLayout.district(district_id)
	if d.is_empty():
		return {"district": district_id, "error": "unknown"}
	var t0 := Time.get_ticks_msec()
	var root := Node3D.new()
	root.name = "district_" + district_id
	parent.add_child(root)

	# Ground slab for the district, at its own height, so the low city reads as being lower.
	var slab := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(d["w"], d["h"])
	slab.mesh = pm
	slab.position = Vector3(d["x"] + d["w"] * 0.5, d["ground"], d["z"] + d["h"] * 0.5)
	slab.material_override = ground_material(district_id)
	root.add_child(slab)

	# Roads: one merged mesh per district, not one node per segment.
	var road_mesh := _build_roads(district_id)
	if road_mesh != null:
		var ri := MeshInstance3D.new()
		ri.mesh = road_mesh
		ri.material_override = road_material()
		root.add_child(ri)

	# Buildings: instanced boxes sharing the tower mesh, grouped by material variant.
	var lots := CityLayout.lots(district_id)
	var heights := _height_profile(district_id)
	var by_variant: Dictionary = {}
	for i in lots.size():
		var lot: Dictionary = lots[i]
		var vhash := absi(int(lot["x"] * 7.0 + lot["z"] * 13.0)) % 5
		if not by_variant.has(vhash):
			by_variant[vhash] = []
		by_variant[vhash].append(lot)

	var tower := tower_mesh()
	var placed := 0
	for vhash in by_variant:
		var list: Array = by_variant[vhash]
		var mm := MultiMeshInstance3D.new()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = tower
		multi.instance_count = list.size()
		for i in list.size():
			var lot: Dictionary = list[i]
			var height: float = heights[absi(int(lot["x"] * 3.0 + lot["z"] * 5.0)) % heights.size()]
			var t := Transform3D.IDENTITY
			t = t.scaled_local(Vector3(lot["w"], height, lot["h"]))
			t.origin = Vector3(lot["x"] + lot["w"] * 0.5, lot["ground"], lot["z"] + lot["h"] * 0.5)
			multi.set_instance_transform(i, t)
			placed += 1
		mm.multimesh = multi
		mm.material_override = facade_material(district_id, int(vhash))
		root.add_child(mm)

	# Collision: one static body per district carrying box shapes, so the whole district is one
	# physics object with many children rather than hundreds of separate bodies.
	var body := StaticBody3D.new()
	var shapes := 0
	for lot in lots:
		var height: float = heights[absi(int(lot["x"] * 3.0 + lot["z"] * 5.0)) % heights.size()]
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(lot["w"], height, lot["h"])
		cs.shape = box
		cs.position = Vector3(lot["x"] + lot["w"] * 0.5, lot["ground"] + height * 0.5, lot["z"] + lot["h"] * 0.5)
		body.add_child(cs)
		shapes += 1
	var floor_cs := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(d["w"], 2.0, d["h"])
	floor_cs.shape = floor_box
	floor_cs.position = Vector3(d["x"] + d["w"] * 0.5, d["ground"] - 1.0, d["z"] + d["h"] * 0.5)
	body.add_child(floor_cs)
	root.add_child(body)

	return {
		"district": district_id, "lots": placed, "collision_shapes": shapes + 1,
		"draw_calls": by_variant.size() + 2, "build_ms": Time.get_ticks_msec() - t0,
	}


## Building height bands per district, in metres. Ashfall is low and tight; Central has the
## tall civic block; Gilded Heights is sprawling low massing on high ground, per the reference
## photographs and the canon descriptions.
static func _height_profile(district_id: String) -> Array[float]:
	match district_id:
		"ashfall": return [3.4, 4.2, 3.4, 5.0, 2.8, 4.6, 3.8, 6.2]
		"rust_harbor": return [7.0, 9.5, 6.0, 12.0, 8.0, 5.5]
		"foundry": return [11.0, 14.0, 8.0, 17.0, 9.5]
		"velvet_mile": return [9.0, 12.0, 16.0, 22.0, 10.5, 18.0]
		"central": return [14.0, 18.0, 24.0, 30.0, 54.0, 16.0]
		"gilded_heights": return [6.0, 8.0, 7.0, 9.5, 6.5]
		_: return [4.0]


static func road_material() -> ShaderMaterial:
	if _mat_cache.has("road"):
		return _mat_cache["road"]
	var m := ShaderMaterial.new()
	m.shader = _ground_shader()
	# Asphalt: darker than the pavement, oil-stained, holding water in every hollow.
	m.set_shader_parameter("base_color", Color(0.13, 0.13, 0.145))
	m.set_shader_parameter("wear_color", Color(0.07, 0.07, 0.08))
	m.set_shader_parameter("puddle", 0.55)
	_mat_cache["road"] = m
	return m


static func _build_roads(district_id: String) -> ArrayMesh:
	var segs := CityLayout.road_grid(district_id)
	if segs.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in segs:
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var w: float = s["width"] * 0.5
		var y := CityLayout.ground_at(a.x, a.z) + 0.02
		var dir := (b - a).normalized()
		var side := Vector3(-dir.z, 0, dir.x) * w
		var a1 := a - side; a1.y = y
		var a2 := a + side; a2.y = y
		var b1 := b - side; b1.y = y
		var b2 := b + side; b2.y = y
		st.set_uv(Vector2(0, 0)); st.add_vertex(a1)
		st.set_uv(Vector2(0, 1)); st.add_vertex(b1)
		st.set_uv(Vector2(1, 1)); st.add_vertex(b2)
		st.set_uv(Vector2(0, 0)); st.add_vertex(a1)
		st.set_uv(Vector2(1, 1)); st.add_vertex(b2)
		st.set_uv(Vector2(1, 0)); st.add_vertex(a2)
	st.generate_normals()
	return st.commit()
