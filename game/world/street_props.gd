extends RefCounted
## Street-level infrastructure: the layer that makes a street read as inhabited.
##
## The reference city is defined by what it does NOT have — no mains electricity in the
## watersides, no running water, service roads under the right-of-way with no drainage — so the
## poles, the cable tangles, the overhead tanks, the kerbside drains and the hand-painted
## signage are the identity, not decoration. All of it shares a few meshes and is drawn with
## MultiMeshInstance3D so a whole district of poles stays inside a handful of draw calls.

const CityLayout = preload("res://core/city_layout.gd")

static var _cache: Dictionary = {}


static func pole_mesh() -> CylinderMesh:
	if _cache.has("pole"):
		return _cache["pole"]
	var m := CylinderMesh.new()
	m.top_radius = 0.09
	m.bottom_radius = 0.13
	m.height = 8.4
	m.radial_segments = 6
	m.rings = 1
	_cache["pole"] = m
	return m


static func tank_mesh() -> CylinderMesh:
	if _cache.has("tank"):
		return _cache["tank"]
	var m := CylinderMesh.new()
	m.top_radius = 0.62
	m.bottom_radius = 0.62
	m.height = 1.25
	m.radial_segments = 10
	m.rings = 1
	_cache["tank"] = m
	return m


static func drum_mesh() -> CylinderMesh:
	if _cache.has("drum"):
		return _cache["drum"]
	var m := CylinderMesh.new()
	m.top_radius = 0.29
	m.bottom_radius = 0.29
	m.height = 0.88
	m.radial_segments = 8
	m.rings = 1
	_cache["drum"] = m
	return m


static func crate_mesh() -> BoxMesh:
	if _cache.has("crate"):
		return _cache["crate"]
	var m := BoxMesh.new()
	m.size = Vector3(0.6, 0.6, 0.6)
	_cache["crate"] = m
	return m


static func _mat(key: String, color: Color, rough: float, metal: float) -> StandardMaterial3D:
	if _cache.has("mat:" + key):
		return _cache["mat:" + key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_cache["mat:" + key] = m
	return m


## Simple deterministic hash so a district's props are placed identically on every load.
static func _rnd(seed_in: int) -> float:
	var x := (seed_in * 1103515245 + 12345) & 0x7fffffff
	return float(x % 10000) / 10000.0


static func build_district(parent: Node3D, district_id: String) -> Dictionary:
	var d := CityLayout.district(district_id)
	if d.is_empty() or d["density"] == "none":
		return {"district": district_id, "poles": 0, "props": 0}
	var root := Node3D.new()
	root.name = "props_" + district_id
	parent.add_child(root)

	var x0: float = d["x"]
	var z0: float = d["z"]
	var w: float = d["w"]
	var h: float = d["h"]
	var density: String = d["density"]

	# Utility poles run the service roads, spaced 34 m, on both sides. This is the single most
	# recognisable silhouette in the reference city: cables overhead, no buried services.
	var pole_transforms: Array[Transform3D] = []
	var spacing := 34.0
	var x := x0 + CityLayout.STREET_COLLECTOR
	while x < x0 + w:
		var z := z0 + CityLayout.STREET_COLLECTOR
		while z < z0 + h:
			var jitter := (_rnd(int(x * 3.0 + z * 7.0)) - 0.5) * 3.0
			var g := CityLayout.ground_at(x, z)
			var t := Transform3D.IDENTITY
			t.origin = Vector3(x + 5.5, g + 4.2, z + jitter)
			pole_transforms.append(t)
			z += spacing * 1.7
		x += spacing * 1.6

	var pole_mi := MultiMeshInstance3D.new()
	var pm := MultiMesh.new()
	pm.transform_format = MultiMesh.TRANSFORM_3D
	pm.mesh = pole_mesh()
	pm.instance_count = pole_transforms.size()
	for i in pole_transforms.size():
		pm.set_instance_transform(i, pole_transforms[i])
	pole_mi.multimesh = pm
	pole_mi.material_override = _mat("pole", Color(0.16, 0.15, 0.14), 0.95, 0.0)
	root.add_child(pole_mi)

	# Cables between consecutive poles: thin world-space quads, collapsed into one surface.
	var cable_mesh := _cable_mesh(pole_transforms)
	if cable_mesh != null:
		var ci := MeshInstance3D.new()
		ci.mesh = cable_mesh
		ci.material_override = _mat("cable", Color(0.07, 0.06, 0.06), 0.9, 0.1)
		root.add_child(ci)

	# Water tanks on stands: households provide their own water from boreholes, so every block
	# of flats carries its tank. Also the best vertical silhouette a low-rise district has.
	var tank_tf: Array[Transform3D] = []
	var drum_tf: Array[Transform3D] = []
	var crate_tf: Array[Transform3D] = []
	var lots := CityLayout.lots(district_id)
	for i in lots.size():
		var lot: Dictionary = lots[i]
		var r := _rnd(int(lot["x"] * 11.0 + lot["z"] * 17.0) + i)
		var lx: float = lot["x"] + lot["w"] * 0.5
		var lz: float = lot["z"] + lot["h"] * 0.5
		var lg: float = lot["ground"]
		if r > 0.62:
			var tt := Transform3D.IDENTITY
			tt.origin = Vector3(lx + (r - 0.7) * 8.0, lg + 5.6 + r * 2.0, lz + (r - 0.4) * 5.0)
			tt = tt.scaled_local(Vector3.ONE * (0.8 + r * 0.5))
			tank_tf.append(tt)
		if r < 0.30:
			var dt := Transform3D.IDENTITY
			dt.origin = Vector3(lot["x"] + 1.2, lg + 0.44, lot["z"] + 1.0)
			drum_tf.append(dt)
		if r > 0.80:
			var ct := Transform3D.IDENTITY
			ct.origin = Vector3(lot["x"] + lot["w"] - 1.4, lg + 0.3, lot["z"] + lot["h"] - 1.2)
			ct = ct.scaled_local(Vector3(1.0 + r * 0.6, 1.0 + r * 0.4, 1.0 + r * 0.3))
			crate_tf.append(ct)

	var tanks := _multi(tank_mesh(), tank_tf, _mat("tank", Color(0.10, 0.11, 0.12), 0.7, 0.1))
	root.add_child(tanks)
	var drums := _multi(drum_mesh(), drum_tf, _mat("drum", Color(0.24, 0.22, 0.19), 0.85, 0.3))
	root.add_child(drums)
	var crates := _multi(crate_mesh(), crate_tf, _mat("crate", Color(0.36, 0.26, 0.16), 0.92, 0.0))
	root.add_child(crates)

	return {
		"district": district_id, "poles": pole_transforms.size(),
		"tanks": tank_tf.size(), "props": drum_tf.size() + crate_tf.size(),
	}


static func _multi(mesh: Mesh, tf: Array[Transform3D], mat: Material) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = mesh
	m.instance_count = tf.size()
	for i in tf.size():
		m.set_instance_transform(i, tf[i])
	mi.multimesh = m
	mi.material_override = mat
	return mi


## Cables strung between poles: a catenary approximated by three segments, as flat ribbons
## facing up. A sphere or a cylinder per span would cost 20x the triangles for a line that is
## two pixels wide at street distance.
static func _cable_mesh(poles: Array[Transform3D]) -> ArrayMesh:
	if poles.size() < 2:
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heights := [7.9, 7.5, 7.1]
	for i in range(poles.size() - 1):
		var a := poles[i].origin
		var b := poles[i + 1].origin
		if a.distance_to(b) > 70.0:
			continue
		for h_off in heights:
			var p0 := a + Vector3(0, h_off - 4.2, 0)
			var p1 := b + Vector3(0, h_off - 4.2, 0)
			var sag := 0.55
			var prev := p0
			for k in range(1, 4):
				var t := float(k) / 3.0
				var mid := p0.lerp(p1, t) - Vector3(0, sin(t * PI) * sag, 0)
				_ribbon(st, prev, mid, 0.045)
				prev = mid
	return st.commit()


static func _ribbon(st: SurfaceTool, a: Vector3, b: Vector3, width: float) -> void:
	var dir := (b - a)
	var side := dir.cross(Vector3.UP).normalized() * width
	st.set_normal(Vector3.UP)
	st.add_vertex(a - side)
	st.add_vertex(b - side)
	st.add_vertex(b + side)
	st.set_normal(Vector3.UP)
	st.add_vertex(a - side)
	st.add_vertex(b + side)
	st.add_vertex(a + side)
