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
const WEAPON_DIR := "res://assets/arsenal/weapons/"
# Two locations for the same three scans. `cast/` is what the downloadable project ships
# for a stock editor (real .glb, importable); `cast_glb_only/` keeps them out of the
# browser harness pack, which has a staging ceiling and no glTF importer anyway. Either
# path is tried, and the cooked recipe is the final fallback.
const CAST_DIR := "res://assets/characters/cast/"
const CAST_GLB_DIR := "res://assets/characters/cast_glb_only/"
const COOKED_CAST := "res://asset_records/cast/"
const COOKED_ENEMIES := "res://asset_records/enemies/"
const Recipe = preload("res://model_recipe.gd")


static func gltf_available() -> bool:
	return ClassDB.class_exists("GLTFDocument")


## Loads a .glb into a scene tree. Returns null when this build has no glTF; the
## caller then uses the cooked recipe, which is the same geometry in a form the
## browser build can read.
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


## Measured bounding height of a scene, in `root`-local units.
##
## Every ancestor transform between the mesh and `root` is accumulated by hand. Using
## `MeshInstance3D.get_aabb()` alone measures a mesh's *local* box, and several of
## these packs put a 100x scale on an intermediate node - so a 0.5 m spider measured
## as 0.005 m and was then multiplied up to 50 m tall. The node can legitimately be
## outside the tree when this is called, which is why it cannot use `global_transform`.
static func measure_height(root: Node3D) -> float:
	var lo := Vector3.INF
	var hi := -Vector3.INF
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var xf: Transform3D = entry[1]
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh:
				var aabb := mi.get_aabb()
				for i in 8:
					var corner := xf * aabb.get_endpoint(i)
					lo = lo.min(corner)
					hi = hi.max(corner)
		var child_xf := xf
		if node is Node3D and node != root:
			child_xf = xf * (node as Node3D).transform
		var child_xf_use := child_xf if node != root else xf
		for child in node.get_children():
			# The mesh's own transform is part of its placement; for a skinned mesh it
			# is not, but measuring includes it, which errs towards a larger box.
			var next := child_xf_use
			if child is Node3D:
				next = child_xf_use * (child as Node3D).transform
			stack.append([child, next])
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
	if inner == null and model_name != "":
		# Same reason as the cast: the browser build has no glTF reader, so the
		# enemy rigs are read from their cooked recipe.
		inner = load_cooked(model_name.get_basename(), COOKED_ENEMIES)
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

	# Godot refuses to add a child whose name collides with its new parent, and the
	# imported rig is literally named after the character. Renaming here is what
	# stops "Can't add child 'Marcus' to 'Marcus'".
	inner.name = "Body"
	# Detach first: this model was built parentless, but any model that arrived via a
	# holder is still owned by it, and adding a node that already has a parent fails
	# with "already has a parent" - after which the body silently does not exist. This
	# is what made the player an invisible capsule for a whole debugging round.
	if inner.get_parent():
		inner.get_parent().remove_child(inner)
	root.add_child(inner)
	# Bodies are authored at unknown scale; normalise by measurement, never by a
	# number copied off a catalogue page.
	var measured := measure_height(inner)
	var want := float(archetype_def.get("height", 1.8))
	if measured > 0.01:
		var s := want / measured
		# Scale the ROOT, not the loaded model: an enemy's root sits at ground level
		# and the mesh is a child, so scaling the model scales it around its own
		# origin - which lifts a body off the street or buries it. This also stops the
		# Skeleton3D from fighting the node scale.
		root.scale = Vector3.ONE * s
	return root


## A realistic scanned body by model slug (the file stem).
##
## `cast_override` lets a caller point at a retargeted copy (with clips baked in)
## while falling back to the original scan.
static func spawn_scan(slug: String) -> Node3D:
	var root := Node3D.new()
	var inner: Node3D = load_glb(CAST_GLB_DIR + slug + ".glb")
	if inner == null:
		inner = load_glb(CAST_DIR + slug + ".glb")
	if inner == null:
		inner = load_glb(SCAN_DIR + slug + "-rigged.glb")
	if inner == null:
		# No glTF in this build (the browser one): read the cooked recipe, which
		# carries the same mesh, skeleton, skin weights, clips and all three maps.
				inner = load_cooked(slug)
	if inner == null:
		return root
	inner.name = "Body"
	# Detach first: this model was built parentless, but any model that arrived via a
	# holder is still owned by it, and adding a node that already has a parent fails
	# with "already has a parent" - after which the body silently does not exist. This
	# is what made the player an invisible capsule for a whole debugging round.
	if inner.get_parent():
		inner.get_parent().remove_child(inner)
	root.add_child(inner)
	# Normalise by measurement, exactly as the enemy bodies are. The scanned rigs are
	# authored in centimetres under an Armature node that carries 0.01; whether that
	# survives a given load path is not something to assume, and a 180 m man is not a
	# subtle failure. Measuring makes the answer independent of the unit chain.
	var measured := measure_height(inner)
	if measured > 0.01:
		var target := 1.8
		if slug.begins_with("crowd_child"):
			target = 1.1
		elif slug.begins_with("crowd_baby"):
			target = 0.8
		inner.scale = Vector3.ONE * (target / measured)
	return root


## Builds a model from its cooked recipe, when one exists.
static func load_cooked(name: String, dir: String = COOKED_CAST) -> Node3D:
	var recipe_path := dir + name + ".json"
	var bin_path := dir + name + ".bin"
	if not FileAccess.file_exists(recipe_path) or not FileAccess.file_exists(bin_path):
		return null
	var builder := Recipe.new(recipe_path, bin_path)
	if not builder.ok():
		return null
	return builder.build()
