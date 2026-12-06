extends RefCounted
## Street lighting, built from what the reference city actually has.
##
## The watersides have no mains electricity: light comes from household generators, halogen
## floods over shopfronts and compounds, and the headlamps of whatever is driving. That is not
## a limitation to work around, it is the look — pools of hard light with real darkness between
## them. Velvet Mile and Central are the exceptions, where the money buys continuous lighting.
##
## Budget: research/R02_ENGINE.md section 5 caps dynamic lights hard, because each one that
## touches a mesh costs another pass. So lights are cheap OmniLight3D with no shadows, placed at
## the junctions the player actually walks, and the glowing fitting itself is emissive geometry
## that costs nothing.

const CityLayout = preload("res://core/city_layout.gd")

## Maximum simultaneous dynamic lights. Beyond this the frame cost on a phone climbs faster
## than the visual gain, so the rest of the city relies on emissive material only.
const MAX_LIGHTS := 24

static var _lamp_mesh: CylinderMesh = null
static var _mat_cache: Dictionary = {}


static func lamp_mesh() -> CylinderMesh:
	if _lamp_mesh != null:
		return _lamp_mesh
	var m := CylinderMesh.new()
	m.top_radius = 0.16
	m.bottom_radius = 0.30
	m.height = 0.22
	m.radial_segments = 8
	m.rings = 1
	_lamp_mesh = m
	return m


static func emissive_material(color: Color, energy: float) -> StandardMaterial3D:
	var key := "em:%s:%.2f" % [color.to_html(false), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	# Unshaded geometry is drawn from ALBEDO and ignores EMISSION, so a fitting built from
	# emission alone renders black. The albedo carries the light instead.
	m.albedo_color = color.lerp(Color.WHITE, clampf(energy / 4.0, 0.0, 0.45))
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_receive_shadows = true
	_mat_cache[key] = m
	return m


## Place lamps along a district's streets. Returns the count actually created so the build log
## reports the real number rather than the intent.
static func build_district(parent: Node3D, district_id: String) -> Dictionary:
	var d := CityLayout.district(district_id)
	if d.is_empty() or d["density"] == "none":
		return {"district": district_id, "lamps": 0, "lights": 0}
	var segs := CityLayout.road_grid(district_id)

	var warm := Color(1.0, 0.72, 0.36)
	var sodium := Color(1.0, 0.58, 0.22)
	var neon_a := Color(0.95, 0.30, 0.55)
	var neon_b := Color(0.35, 0.75, 0.95)
	var civic := Color(0.88, 0.92, 1.0)

	var fitting_tf: Array[Transform3D] = []
	var light_specs: Array[Dictionary] = []
	var step := 46.0

	for s in segs:
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var length := a.distance_to(b)
		if length < 20.0:
			continue
		var dir := (b - a).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var t := 12.0
		var flip := 1.0
		while t < length:
			var at := a + dir * t + side * (2.4 * flip)
			at.y = CityLayout.ground_at(at.x, at.z) + 5.4
			var ft := Transform3D.IDENTITY
			ft.origin = at
			fitting_tf.append(ft)
			# Only junctions near the district centre get a real dynamic light.
			var centre := Vector3(d["x"] + d["w"] * 0.5, 0, d["z"] + d["h"] * 0.5)
			var dist := Vector2(at.x - centre.x, at.z - centre.z).length()
			if dist < 260.0 and light_specs.size() < MAX_LIGHTS:
				var col := warm
				var energy := 2.6
				var rng := 7.5
				match district_id:
					"velvet_mile":
						col = neon_a if int(t) % 2 == 0 else neon_b
						energy = 3.4
						rng = 9.0
					"central":
						col = civic
						energy = 3.0
						rng = 10.0
					"rust_harbor":
						col = sodium
						energy = 2.8
						rng = 8.5
					"foundry":
						col = Color(1.0, 0.55, 0.25)
						energy = 3.2
						rng = 9.5
					"gilded_heights":
						col = Color(1.0, 0.86, 0.62)
						energy = 2.2
						rng = 7.0
				light_specs.append({"pos": at, "color": col, "energy": energy, "range": rng})
			t += step
			flip = -flip

	var root := Node3D.new()
	root.name = "lighting_" + district_id
	parent.add_child(root)

	# The fittings: emissive, unshaded, one MultiMesh.
	var mm := MultiMeshInstance3D.new()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = lamp_mesh()
	multi.instance_count = fitting_tf.size()
	for i in fitting_tf.size():
		multi.set_instance_transform(i, fitting_tf[i])
	mm.multimesh = multi
	var lamp_col := warm
	if district_id == "velvet_mile":
		lamp_col = neon_a
	elif district_id == "central":
		lamp_col = civic
	elif district_id == "rust_harbor":
		lamp_col = sodium
	mm.material_override = emissive_material(lamp_col, 2.4)
	root.add_child(mm)

	# The dynamic lights, held under one node so a quality preset can switch them off in one
	# place when the device cannot afford them.
	var lights_root := Node3D.new()
	lights_root.name = "dynamic"
	root.add_child(lights_root)
	for spec in light_specs:
		var l := OmniLight3D.new()
		l.position = spec["pos"]
		l.light_color = spec["color"]
		l.light_energy = spec["energy"]
		l.omni_range = spec["range"]
		l.omni_attenuation = 1.4
		l.shadow_enabled = false
		lights_root.add_child(l)

	return {"district": district_id, "lamps": fitting_tf.size(), "lights": light_specs.size()}
