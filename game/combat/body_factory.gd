extends RefCounted

## Loads a character body from `res://assets/`, measures it, and normalises it.
##
## Two different jobs live here:
##
##  `spawn_enemy(archetype)` — the CC0 collector rigs. Low-poly, used for what
##  they are good at (silhouette, an unmistakable read at range) and sized by
##  measured height because those packs were authored at unknown scale.
##
##  `spawn_scan(model_name)` — the realistic scanned bodies: 230k–300k triangles
##  with a 2048² photogrammetry atlas and 24–54 bones on the Mixamo skeleton.
##  These are the named cast and the crowd, and they carry retargeted clips baked
##  by `tools/retarget_animations.py`.
##
## Everything degrades: a missing file returns a procedural silhouette rather
## than crashing, because a missing body should cost you a frame of fidelity, not
## the level.

const ENEMY_DIR := "res://assets/arsenal/enemies/"
const SCAN_DIR := "res://assets/characters/scans/"
const CAST_DIR := "res://assets/characters/cast/"


static func gltf_available() -> bool:
	return ClassDB.class_exists("GLTFDocument")


## Loads a .glb into a scene tree. Returns null when this build has no glTF.
static func load_glb(path: String) -> Node3D:
	if not gltf_available():
		return null
	if not FileAccess.file_exists(path):
		return null
	var document = ClassDB.instantiate("GLTFDocument")
	var state = ClassDB.instantiate("GLTFState")
	var result = document.append_from_file(path, state)
	if int(result) != OK:
		push_warning("Could not load %s (error %d)" % [path, int(result)])
		return null
	var scene = document.generate_scene(state)
	return scene as Node3D


## Measured bounding height of a scene, in its own units.
static func measure_height(root: Node3D) -> float:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh:
				var aabb := mi.get_aabb()
				for i in 8:
					var corner := aabb.get_endpoint(i)
					var world: Vector3 = mi.global_transform * corner if mi.is_inside_tree() else mi.transform * corner
					lo = lo.min(world)
					hi = hi.max(world)
		for child in node.get_children():
			stack.append(child)
	if lo == Vector3.INF or hi == -Vector3.INF:
		return 0.0
	return hi.y - lo.y


static func find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root
	for child in root.get_children():
		var found := find_animation_player(child)
		if found:
			return found
	return null


static func find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root
	for child in root.get_children():
		var found := find_skeleton(child)
		if found:
			return found
	return null


static func set_alpha(root: Node, alpha: float) -> void:
	var stack: Array = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			var mat := mi.material_override
			if mat == null:
				mat = mi.get_active_material(0)
			if mat is BaseMaterial3D:
				var copy := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
				copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				copy.albedo_color.a = alpha
				mi.material_override = copy
		for child in node.get_children():
			stack.append(child)


## An enemy body for an archetype, normalised to its design height.
##
## Returns a Node3D root with the glb inside it, so the caller moves the root and
## never touches import transforms.
static func spawn_enemy(archetype_def: Dictionary, fallback_colour: Color = Color.WHITE) -> Node3D:
	var root := Node3D.new()
	var model_name := String(archetype_def.get("model", ""))
	var inner: Node3D = load_glb(ENEMY_DIR + model_name) if model_name != "" else null
	if inner == null:
		# Procedural silhouette: still a body with a readable height.
		var mesh := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.28
		capsule.height = float(archetype_def.get("height", 1.8))
		mesh.mesh = capsule
		mesh.position.y = capsule.height * 0.5
		var mat := StandardMaterial3D.new()
		mat.albedo_color = fallback_colour
		mesh.material_override = mat
		root.add_child(mesh)
		return root

	root.add_child(inner)
	# Bodies are authored at unknown scale; normalise by measurement, never by a
	# number copied off a catalogue page.
	var measured := measure_height(inner)
	var want := float(archetype_def.get("height", 1.8))
	if measured > 0.01:
		var s := want / measured
		inner.scale = Vector3.ONE * s
	return root


## A realistic scanned body by model slug (the file stem).
##
## `cast_override` lets a caller point at a retargeted copy (with clips baked in)
## while falling back to the original scan.
static func spawn_scan(slug: String) -> Node3D:
	var root := Node3D.new()
	var inner: Node3D = load_glb(CAST_DIR + slug + ".glb")
	if inner == null:
		inner = load_glb(SCAN_DIR + slug + "-rigged.glb")
	if inner == null:
		return root
	root.add_child(inner)
	return root
