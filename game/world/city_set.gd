extends RefCounted
## The set: the pieces that make a street feel occupied rather than built.
##
## A canyon of two long walls is technically a city and reads as a test level. What is missing in
## a bare blockout is everything at eye level and everything with a silhouette: ground-floor
## openings, awnings, kerbs, parked vehicles, roadside stalls, and the clutter that a place where
## the informal economy is most of the economy actually produces.

const CityLayout = preload("res://core/city_layout.gd")
const ObjMesh = preload("res://core/obj_mesh.gd")

static var _cache: Dictionary = {}


static func _mesh_of(key: String, make: Callable) -> Mesh:
	if _cache.has("m:" + key):
		return _cache["m:" + key]
	var m: Mesh = make.call()
	_cache["m:" + key] = m
	return m


static func _mat(key: String, col: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	if _cache.has("mat:" + key):
		return _cache["mat:" + key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	_cache["mat:" + key] = m
	return m


static func awning_mesh() -> Mesh:
	return _mesh_of("awning", func() -> Mesh:
		var m := BoxMesh.new()
		m.size = Vector3(3.4, 0.12, 1.7)
		return m)


static func kerb_mesh() -> Mesh:
	return _mesh_of("kerb", func() -> Mesh:
		var m := BoxMesh.new()
		m.size = Vector3(1.0, 0.16, 1.0)
		return m)


static func stall_mesh() -> Mesh:
	return _mesh_of("stall", func() -> Mesh:
		var m := BoxMesh.new()
		m.size = Vector3(2.2, 0.95, 1.1)
		return m)


static func door_mesh() -> Mesh:
	return _mesh_of("door", func() -> Mesh:
		var m := BoxMesh.new()
		m.size = Vector3(1.05, 2.2, 0.14)
		return m)


static func shutter_mesh() -> Mesh:
	return _mesh_of("shutter", func() -> Mesh:
		var m := BoxMesh.new()
		m.size = Vector3(2.6, 1.05, 0.10)
		return m)


static func _rnd(seed_in: int) -> float:
	var x := (seed_in * 1103515245 + 12345) & 0x7fffffff
	return float(x % 10000) / 10000.0


## Ground-floor set dressing along every facing wall: doors, roller shutters, awnings, stoops.
static func build_facades(parent: Node3D, district_id: String) -> Dictionary:
	var d := CityLayout.district(district_id)
	if d.is_empty() or d["density"] == "none":
		return {"district": district_id, "doors": 0, "awnings": 0}
	var lots := CityLayout.lots(district_id)
	var door_tf: Array[Transform3D] = []
	var shut_tf: Array[Transform3D] = []
	var awn_tf: Array[Transform3D] = []
	var kerb_tf: Array[Transform3D] = []
	var stall_tf: Array[Transform3D] = []

	for i in lots.size():
		var lot: Dictionary = lots[i]
		var r := _rnd(int(lot["x"] * 5.0 + lot["z"] * 23.0) + 7)
		var g: float = lot["ground"]
		var lx: float = lot["x"]
		var lz: float = lot["z"]
		var lw: float = lot["w"]
		var lh: float = lot["h"]

		# Door on the street-facing side (the -z face), one per 9 m of frontage.
		var n_doors := maxi(1, int(lw / 9.0))
		for k in n_doors:
			var dx := lx + (float(k) + 0.5) * (lw / float(n_doors))
			var t := Transform3D.IDENTITY
			t.origin = Vector3(dx, g + 1.1, lz - 0.07)
			door_tf.append(t)
			# Some units are commercial: a roller shutter above the door instead of a window.
			if r > 0.55:
				var st := Transform3D.IDENTITY
				st.origin = Vector3(dx, g + 2.5, lz - 0.06)
				shut_tf.append(st)
			# Awning over a shopfront, sloping out over the pavement.
			if r > 0.42:
				var at := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-13.0)), Vector3(dx, g + 3.15, lz - 0.95))
				awn_tf.append(at)

		# Kerb along the frontage, so the road has an edge instead of blending into the ground.
		var x := lx
		while x < lx + lw:
			var kt := Transform3D.IDENTITY
			kt.origin = Vector3(x + 0.5, g + 0.08, lz - 1.2)
			kerb_tf.append(kt)
			x += 1.0

		# Roadside stalls: the informal economy, on the pavement, in the open.
		if r < 0.22 and lw > 4.0:
			var st2 := Transform3D(Basis(Vector3.UP, r * TAU), Vector3(lx + lw * 0.5, g + 0.48, lz - 2.0))
			stall_tf.append(st2)

	var root := Node3D.new()
	root.name = "set_" + district_id
	parent.add_child(root)

	root.add_child(_multi("doors", door_mesh(), door_tf, _mat("door", Color(0.17, 0.13, 0.10), 0.82)))
	root.add_child(_multi("shutters", shutter_mesh(), shut_tf, _mat("shut", Color(0.28, 0.26, 0.24), 0.65, 0.35)))
	var awn_cols := [Color(0.42, 0.16, 0.13), Color(0.18, 0.30, 0.26), Color(0.38, 0.30, 0.14)]
	var idx := absi(int(d["x"] + d["z"])) % awn_cols.size()
	root.add_child(_multi("awnings", awning_mesh(), awn_tf, _mat("awn", awn_cols[idx], 0.9)))
	root.add_child(_multi("kerbs", kerb_mesh(), kerb_tf, _mat("kerb", Color(0.34, 0.33, 0.30), 0.94)))
	root.add_child(_multi("stalls", stall_mesh(), stall_tf, _mat("stall", Color(0.30, 0.22, 0.14), 0.9, 0.2)))

	return {"district": district_id, "doors": door_tf.size(), "awnings": awn_tf.size(),
		"kerbs": kerb_tf.size(), "stalls": stall_tf.size()}


static func _multi(key: String, mesh: Mesh, tf: Array[Transform3D], mat: Material) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.name = key
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.mesh = mesh
	m.instance_count = tf.size()
	for i in tf.size():
		m.set_instance_transform(i, tf[i])
	mi.multimesh = m
	mi.material_override = mat
	return mi


## Parked vehicles, using the real cooked models rather than boxes, so a street has cars that
## match the ones the player will later drive.
static func build_parked(parent: Node3D, district_id: String, models: Array, per_district: int = 26) -> Dictionary:
	var d := CityLayout.district(district_id)
	if d.is_empty() or d["density"] == "none" or models.is_empty():
		return {"district": district_id, "vehicles": 0}
	var segs := CityLayout.road_grid(district_id)
	var root := Node3D.new()
	root.name = "parked_" + district_id
	parent.add_child(root)
	var placed := 0
	var meshes: Array = []
	for mp in models:
		var m := ObjMesh.load_mesh(mp)
		if m != null:
			meshes.append(m)
	if meshes.is_empty():
		return {"district": district_id, "vehicles": 0}

	var i := 0
	while placed < per_district and i < segs.size() * 6:
		var s: Dictionary = segs[i % segs.size()]
		i += 1
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var length := a.distance_to(b)
		if length < 30.0:
			continue
		var dir := (b - a).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var r := _rnd(int(a.x * 7.0 + a.z * 11.0) + placed)
		var t := 14.0 + r * (length - 28.0)
		var at := a + dir * t + side * (float(s["width"]) * 0.5 - 1.6)
		at.y = CityLayout.ground_at(at.x, at.z)
		var inst := MeshInstance3D.new()
		inst.mesh = meshes[placed % meshes.size()]
		inst.position = at
		# Parked parallel to the kerb, facing either way, as real parking is.
		var heading := atan2(dir.x, dir.z) + (PI if r > 0.5 else 0.0)
		inst.rotation.y = heading
		root.add_child(inst)
		placed += 1
	return {"district": district_id, "vehicles": placed}
