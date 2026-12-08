extends RefCounted
## Procedural geometry and materials.
##
## Shared caches for population-scale geometry. Population work builds bodies thousands of times,
## and allocating a fresh Mesh and StandardMaterial3D per pedestrian is what makes a crowd
## expensive. These caches return one instance per distinct request, so 250 views share six meshes
## and four materials. Additive by design: `box()`, `cylinder()`, `sphere()` and `mat()` are
## untouched, so every existing call site builds exactly what it built before.
##
## Every mesh in this build is generated here rather than downloaded, because no asset
## marketplace is reachable from this environment (docs/ENGINE_STATUS.md §4). Nothing here is
## purchased asset: these are boxes, cylinders and planes with authored proportions, which is what a
## grey-box pass is. They are honest placeholders for the modelling pass, not finished art.
##
## The rule the team agreed on holds: no primitive is ever described as a production asset.

static var _mesh_cache: Dictionary = {}
static var _material_cache: Dictionary = {}


# ---------------------------------------------------------------- materials

static func mat(color: Color, roughness := 0.85, metallic := 0.0, emission := Color(0, 0, 0),
		emission_energy := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	return m


## Named palette. Kept in one place so the whole location reads as one material set.
static func palette() -> Dictionary:
	return {
		"concrete": mat(Color(0.42, 0.42, 0.44), 0.95),
		"concrete_dark": mat(Color(0.28, 0.28, 0.30), 0.95),
		"floor": mat(Color(0.34, 0.33, 0.32), 0.9),
		"steel": mat(Color(0.55, 0.57, 0.60), 0.45, 0.75),
		"steel_dark": mat(Color(0.30, 0.31, 0.34), 0.5, 0.7),
		"rust": mat(Color(0.42, 0.24, 0.16), 0.95),
		"wood": mat(Color(0.46, 0.33, 0.22), 0.9),
		"wood_dark": mat(Color(0.30, 0.21, 0.14), 0.9),
		"fabric": mat(Color(0.22, 0.23, 0.27), 0.98),
		"fabric_red": mat(Color(0.40, 0.14, 0.14), 0.98),
		"sheet": mat(Color(0.72, 0.72, 0.70), 0.95),
		"glass": _glass(),
		"lamp": mat(Color(1.0, 0.92, 0.75), 0.3, 0.0, Color(1.0, 0.90, 0.72), 2.4),
		"lamp_cool": mat(Color(0.75, 0.86, 1.0), 0.3, 0.0, Color(0.70, 0.84, 1.0), 1.6),
		"skin": mat(Color(0.48, 0.33, 0.25), 0.75),
		"cloth_dark": mat(Color(0.16, 0.17, 0.20), 0.98),
		"rubber": mat(Color(0.10, 0.10, 0.11), 0.99),
		"tarmac": mat(Color(0.16, 0.16, 0.17), 0.98),
		"kerb": mat(Color(0.55, 0.55, 0.53), 0.95),
		"brick": mat(Color(0.38, 0.24, 0.20), 0.95),
		"sky_dusk": mat(Color(0.30, 0.34, 0.46), 1.0),
	}


static func _glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.72, 0.80, 0.25)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.08
	m.metallic = 0.4
	return m


# ---------------------------------------------------------------- primitives

static func box(size: Vector3, material: Material, name := "Box") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = material
	mi.name = name
	return mi


static func cylinder(radius: float, height: float, material: Material, sides := 12,
		name := "Cylinder") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = sides
	mi.mesh = m
	mi.material_override = material
	mi.name = name
	return mi


static func plane(size: Vector2, material: Material, name := "Plane") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := PlaneMesh.new()
	m.size = size
	mi.mesh = m
	mi.material_override = material
	mi.name = name
	return mi


static func sphere(radius: float, material: Material, name := "Sphere") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	mi.mesh = m
	mi.material_override = material
	mi.name = name
	return mi


# ---------------------------------------------------------------- compound helpers

## A wall slab with correct collision. Static bodies are built here so level code stays readable.
static func wall(size: Vector3, material: Material, name := "Wall") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = name
	var mi := box(size, material, name + "Mesh")
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	return body


## A solid floor/ground slab.
static func ground(size: Vector3, material: Material, name := "Ground") -> StaticBody3D:
	return wall(size, material, name)


## Point light with a physical bulb mesh, for rooms that need to read as lit rather than flat.
static func lamp(parent: Node3D, pos: Vector3, color := Color(1.0, 0.9, 0.75), energy := 2.0,
		range_m := 9.0, shade := true) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	# Mobile: shadow maps are expensive, so only the directional key light casts one.
	l.shadow_enabled = false
	parent.add_child(l)
	if shade:
		var bulb := sphere(0.07, mat(color, 0.2, 0.0, color, 3.0), "Bulb")
		bulb.position = pos
		parent.add_child(bulb)
	return l


# ---------------------------------------------------------------- shared geometry cache
#
# Accessors below return one shared instance per distinct request. The world already holds
# 1,342 mesh instances with 250 distinct materials; a crowd without sharing would multiply that.

static func cached_material(color: Color, roughness := 0.85, metallic := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f" % [color.to_html(), roughness, metallic]
	if _material_cache.has(key):
		return _material_cache[key]
	var m := mat(color, roughness, metallic)
	_material_cache[key] = m
	return m


static func cylinder_mesh(radius: float, height: float, sides := 10) -> Mesh:
	var key := "cyl|%.2f|%.2f|%d" % [radius, height, sides]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = sides
	_mesh_cache[key] = m
	return m


static func sphere_mesh(radius: float) -> Mesh:
	var key := "sph|%.2f" % radius
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 12
	m.rings = 6
	_mesh_cache[key] = m
	return m


static func box_mesh(size: Vector3) -> Mesh:
	var key := "box|%.2f|%.2f|%.2f" % [size.x, size.y, size.z]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := BoxMesh.new()
	m.size = size
	_mesh_cache[key] = m
	return m


## How many distinct meshes and materials the cache actually holds. Reported at boot so the sharing
## claim is a number rather than a comment.
static func cache_stats() -> Dictionary:
	return {"meshes": _mesh_cache.size(), "materials": _material_cache.size()}
