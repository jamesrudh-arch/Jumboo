extends RefCounted

## Builds an animated model from a cooked glTF recipe, for engine builds without glTF.
##
## The recipes under `asset_records/` are written by `tools/cook_brand_geometry.mjs`
## (identity marks) and `tools/cook_call_models.mjs` (the call scene). They carry what
## the .glb carried: the node tree with authored names, skeletons, skin weights, the
## animation's keys, and per-surface material colours and textures.
##
## Nothing here re-implements glTF; it reads the recipe's flat arrays and assembles
## Godot resources. The alternative — shipping only vertex positions — loses the
## animation, and the call scene is animated: the phone lifts, the caller answers, and
## `animation_finished` is what moves the opening to its next phase.
##
## Node names matter. `provisional_call.gd` looks up "phone grip control", the named
## display parts and "table" by name, and reparents the table onto the stage.

var meta: Dictionary = {}
var _bin := PackedByteArray()


func _init(recipe_json: String, bin_path: String) -> void:
	var text := FileAccess.get_file_as_string(recipe_json)
	var parsed = JSON.parse_string(text)
	meta = parsed if parsed is Dictionary else {}
	_bin = FileAccess.get_file_as_bytes(bin_path)


func ok() -> bool:
	return not meta.is_empty() and _bin.size() > 0


# ---- binary access ---------------------------------------------------------------

func _floats(block: Dictionary) -> PackedFloat32Array:
	var offset := int(block["offset"])
	var count := int(block["count"])
	return _bin.slice(offset, offset + count * 4).to_float32_array()


func _uint32s(block: Dictionary) -> PackedInt32Array:
	# The recipe stores unsigned 32-bit indices; Godot takes them as int32.
	var offset := int(block["offset"])
	var count := int(block["count"])
	return _bin.slice(offset, offset + count * 4).to_int32_array()


func _uint16s(block: Dictionary) -> PackedInt32Array:
	# JOINTS_0 is 4 unsigned shorts per vertex; ARRAY_BONES must be a PackedInt32Array
	# of bone indices (the engine rejects floats here by name).
	var offset := int(block["offset"])
	var count := int(block["count"])
	var out := PackedInt32Array()
	out.resize(count)
	for i in count:
		var at := offset + i * 2
		out[i] = _bin[at] | (_bin[at + 1] << 8)
	return out


func _vec3_array(block: Dictionary) -> PackedVector3Array:
	var flat := _floats(block)
	var out := PackedVector3Array()
	out.resize(flat.size() / 3)
	for i in out.size():
		out[i] = Vector3(flat[i * 3], flat[i * 3 + 1], flat[i * 3 + 2])
	return out


func _vec2_array(block: Dictionary) -> PackedVector2Array:
	var flat := _floats(block)
	var out := PackedVector2Array()
	out.resize(flat.size() / 2)
	for i in out.size():
		out[i] = Vector2(flat[i * 2], flat[i * 2 + 1])
	return out


# ---- the model -------------------------------------------------------------------

## Returns the assembled scene root. Node names come from the recipe unchanged,
## except that characters are made unique the way Godot's glTF import does (so two
## "Hips" cannot collide).
func build() -> Node3D:
	if not ok():
		return null
	var root := Node3D.new()
	root.name = String(meta.get("name", "model")).capitalize()

	var node_defs: Array = meta.get("nodes", [])
	var node_objs: Array[Node3D] = []

	# Skeletons first: a skinned mesh needs its Skeleton3D to add itself to.
	var skeletons: Array = meta.get("skeletons", [])
	var skeleton_nodes: Array[Skeleton3D] = []
	for sk in skeletons:
		var skeleton := Skeleton3D.new()
		skeleton.name = String(sk.get("name", "Skeleton3D"))
		skeleton_nodes.append(skeleton)

	for sk in skeletons:
		var skeleton: Skeleton3D = skeleton_nodes[skeletons.find(sk)]
		var bones: Array = sk.get("bones", [])
		var seen := {}
		for i in bones.size():
			var bone: Dictionary = bones[i]
			var bone_name := _unique(String(bone.get("name", "bone%d" % i)), seen)
			# 4.7 takes the name and returns the index; bones are appended in order.
			skeleton.add_bone(bone_name)
			var b_parent := int(bone.get("parent", -1))
			if b_parent >= 0:
				skeleton.set_bone_parent(i, b_parent)
			var rest := Transform3D(Basis(Quaternion(
				float(bone["r"][0]), float(bone["r"][1]), float(bone["r"][2]), float(bone["r"][3])
			).normalized()), Vector3(
				float(bone["t"][0]), float(bone["t"][1]), float(bone["t"][2])
			))
			var b_scale: Array = bone.get("s", [1, 1, 1])
			rest.basis = rest.basis.scaled(Vector3(float(b_scale[0]), float(b_scale[1]), float(b_scale[2])))
			skeleton.set_bone_rest(i, rest)
			skeleton.set_bone_pose_position(i, rest.origin)
			skeleton.set_bone_pose_rotation(i, rest.basis.get_rotation_quaternion())
			skeleton.set_bone_pose_scale(i, rest.basis.get_scale())

	# Every node becomes a Node3D, parented by the recipe's tree, with its authored
	# transform. Names are kept exact because the call script searches for them.
	var used_names := {}
	for i in node_defs.size():
		var def: Dictionary = node_defs[i]
		var node := Node3D.new()
		node.name = _unique(String(def.get("name", "node%d" % i)), used_names)
		var t: Array = def.get("t", [0, 0, 0])
		var r: Array = def.get("r", [0, 0, 0, 1])
		var s: Array = def.get("s", [1, 1, 1])
		node.transform = Transform3D(
			Basis(Quaternion(float(r[0]), float(r[1]), float(r[2]), float(r[3])).normalized()).scaled(
				Vector3(float(s[0]), float(s[1]), float(s[2]))
			),
			Vector3(float(t[0]), float(t[1]), float(t[2]))
		)
		node_objs.append(node)

	for i in node_defs.size():
		var p := int(node_defs[i].get("parent", -1))
		if p >= 0:
			node_objs[p].add_child(node_objs[i])
	for i in node_defs.size():
		if int(node_defs[i].get("parent", -1)) < 0:
			root.add_child(node_objs[i])

	# Skeletons hang off the same node they did in the file: the skinned node's parent.
	var mesh_defs: Array = meta.get("meshes", [])
	var mesh_by_node := {}
	for m in mesh_defs:
		mesh_by_node[int(m["node"])] = m
	for sk_i in skeletons.size():
		var skeleton: Skeleton3D = skeleton_nodes[sk_i]
		var host := _skinned_parent(node_defs, mesh_defs, sk_i, root)
		host.add_child(skeleton)

	# Meshes.
	for m in mesh_defs:
		var node_i := int(m["node"])
		var host_node: Node3D = node_objs[node_i]
		var skin_i := int(m.get("skin", -1))
		var surfaces: Array = m.get("surfaces", [])
		if skin_i >= 0:
			var mesh_instance := MeshInstance3D.new()
			mesh_instance.name = String(m.get("name", "MeshInstance3D"))
			mesh_instance.mesh = _build_mesh(surfaces, true)
			mesh_instance.skin = _build_skin()
			host_node.add_child(mesh_instance)
		else:
			# Unskinned meshes stay separate instances so their names and materials
			# survive: the phone's screen, buttons and captions are separate meshes.
			for si in surfaces.size():
				var surface: Dictionary = surfaces[si]
				var instance := MeshInstance3D.new()
				instance.name = _unique(String(m.get("name", "Mesh")), used_names)
				instance.mesh = _build_mesh([surface], false)
				host_node.add_child(instance)

	# Animation.
	if not meta.has("animation"):
		push_warning("recipe has no animation: " + String(meta.get("name", "?")))
	var animation := _build_animation(node_defs, node_objs)
	if animation:
		var player := AnimationPlayer.new()
		player.name = "AnimationPlayer"
		# An AnimationMixer cannot hold an animation directly: animations live in an
		# AnimationLibrary, which is then added to the player under a name.
		var library := AnimationLibrary.new()
		library.add_animation(String(meta["animation"].get("name", "Scene")), animation)
		# The mixer resolves its track cache when a library is added, so the player must
		# already be in the tree with its root set — otherwise every track fails to
		# resolve and the animation plays nothing.
		root.add_child(player)
		player.root_node = player.get_path_to(root)
		player.add_animation_library(&"", library)

	# The skeleton must be in the tree before its pose settles; binding is then done
	# against real rest transforms rather than an empty skeleton.
	for skeleton in skeleton_nodes:
		skeleton.reset_bone_poses()
		skeleton.force_update_all_bone_transforms()
		for m in mesh_defs:
			if int(m.get("skin", -1)) < 0:
				continue
			for child in node_objs[int(m["node"])].get_children():
				if child is MeshInstance3D and (child as MeshInstance3D).skin != null:
					var skinned := child as MeshInstance3D
					skinned.skeleton = skinned.get_path_to(skeleton)
					skeleton.register_skin(skinned.skin)

	return root


## The skinned mesh's own node is the host; the skeleton sits beside it, as in the
## original file (`Armature/char1` with the skeleton on `Armature`).
func _skinned_parent(node_defs: Array, mesh_defs: Array, skin_i: int, root: Node3D) -> Node3D:
	for m in mesh_defs:
		if int(m.get("skin", -1)) == skin_i:
			var p := int(node_defs[int(m["node"])].get("parent", -1))
			if p >= 0:
				return root.find_child(String(node_defs[p]["name"]), true, false) as Node3D
			return root.find_child(String(node_defs[int(m["node"])]["name"]), true, false) as Node3D
	return root


func _build_mesh(surfaces: Array, skinned: bool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for surface in surfaces:
		var blocks: Dictionary = surface["blocks"]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _vec3_array(blocks["position"])
		if blocks.get("normal") != null:
			arrays[Mesh.ARRAY_NORMAL] = _vec3_array(blocks["normal"])
		if blocks.get("uv") != null:
			arrays[Mesh.ARRAY_TEX_UV] = _vec2_array(blocks["uv"])
		if skinned and blocks.get("joints") != null and blocks.get("weights") != null:
			# Godot takes four bone indices per vertex as floats-punned ints; the
			# array is declared as floats and interpreted as bones in 4.3+.
			arrays[Mesh.ARRAY_BONES] = _uint16s(blocks["joints"])
			arrays[Mesh.ARRAY_WEIGHTS] = _floats(blocks["weights"])
		arrays[Mesh.ARRAY_INDEX] = _uint32s(blocks["index"])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# A surface that failed to build is already reported by the engine; do not add
		# a material to a surface that is not there.
		if mesh.get_surface_count() > 0:
			mesh.surface_set_material(mesh.get_surface_count() - 1, _build_material(surface))
	return mesh


func _build_material(surface: Dictionary) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	# The cook merges every surface of an object into one mesh named after the object, so
	# without this the per-surface names are lost and nothing can identify "the icon's
	# housing" or "the V" afterwards. The name rides on the material.
	material.resource_name = String(surface.get("name", ""))
	var colour: Array = surface.get("color", [0.8, 0.8, 0.8])
	material.albedo_color = Color(float(colour[0]), float(colour[1]), float(colour[2]))
	material.metallic = float(surface.get("metallic", 0.0))
	material.roughness = float(surface.get("roughness", 0.6))
	if bool(surface.get("doubleSided", false)):
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The cook writes camelCase keys (textureFile, doubleSided); GDScript dictionaries
	# are exact, so reading snake_case here silently found nothing and every surface
	# stayed flat-coloured.
	var texture_file = surface.get("textureFile", null)
	if texture_file != null and String(texture_file) != "":
		var path := "res://asset_records/call/" + String(texture_file)
		# An image only becomes a Texture2D after Godot imports it, and there is no
		# editor in the browser build to write the .import record — so fall back to
		# decoding the file directly, the same way the opening loads its audio.
		var texture: Texture2D = null
		if ResourceLoader.exists(path):
			texture = load(path) as Texture2D
		if texture == null and FileAccess.file_exists(path):
			var image := Image.load_from_file(path)
			if image and not image.is_empty():
				texture = ImageTexture.create_from_image(image)
		if texture:
			material.albedo_texture = texture
		else:
			push_warning("TEX could not load: " + path)
	return material


## Bind poses are the bones' rest transforms, which is what the recipe recorded: the
## glTF import computes the same thing, and the mesh vertices are already authored in
## the space those rests describe.
func _build_skin() -> Skin:
	var skin := Skin.new()
	var skeleton_meta: Dictionary = meta.get("skeletons", [{}])[0]
	var bones: Array = skeleton_meta.get("bones", [])
	var ibm_block = skeleton_meta.get("ibm", null)
	if ibm_block != null:
		# The file's own inverse bind matrices, in bone order, 16 floats each and
		# column-major like glTF. These are what keep the mesh assembled.
		var flat := _floats(ibm_block)
		for i in bones.size():
			var base := i * 16
			if base + 16 > flat.size():
				break
			var basis := Basis(
				Vector3(flat[base + 0], flat[base + 1], flat[base + 2]),
				Vector3(flat[base + 4], flat[base + 5], flat[base + 6]),
				Vector3(flat[base + 8], flat[base + 9], flat[base + 10])
			)
			var origin := Vector3(flat[base + 12], flat[base + 13], flat[base + 14])
			skin.add_bind(i, Transform3D(basis, origin))
		return skin
	for i in bones.size():
		var bone: Dictionary = bones[i]
		var r: Array = bone.get("r", [0, 0, 0, 1])
		var t: Array = bone.get("t", [0, 0, 0])
		var s: Array = bone.get("s", [1, 1, 1])
		var basis := Basis(Quaternion(float(r[0]), float(r[1]), float(r[2]), float(r[3])).normalized()).scaled(
			Vector3(float(s[0]), float(s[1]), float(s[2]))
		)
		skin.add_bind(i, Transform3D(basis, Vector3(float(t[0]), float(t[1]), float(t[2]))))
	return skin


func _build_animation(node_defs: Array, node_objs: Array[Node3D]) -> Animation:
	if not meta.has("animation") or meta["animation"] == null:
		return null
	var spec: Dictionary = meta["animation"]
	var animation := Animation.new()
	animation.length = float(spec.get("duration", 0.0))
	for track in spec.get("tracks", []):
		var node_i := int(track["node"])
		if node_i < 0 or node_i >= node_objs.size():
			continue
		var path := ""
		match String(track["path"]):
			"translation": path = "position"
			"rotation": path = "rotation_quaternion"
			"scale": path = "scale"
			_: continue
		var track_index := animation.add_track(Animation.TYPE_VALUE)
		# glTF targets a node by name; a Godot track needs the path from the mixer's
		# root, so the parent chain has to be walked. A bare name resolves only when
		# the node happens to be a direct child of the root (Armature/Hips is not).
		animation.track_set_path(track_index, NodePath("%s:%s" % [_node_path(node_defs, node_i), path]))
		animation.value_track_set_update_mode(track_index, Animation.UPDATE_CONTINUOUS)
		var times := _floats(track["times"])
		var values := _floats(track["values"])
		var key_count := times.size()
		if key_count == 0:
			continue
		animation.track_set_interpolation_type(
			track_index,
			Animation.INTERPOLATION_LINEAR if String(track["interpolation"]) == "LINEAR" else Animation.INTERPOLATION_NEAREST
		)
		for k in key_count:
			var time := times[k]
			if path == "rotation_quaternion":
				animation.track_insert_key(track_index, time, Quaternion(
					values[k * 4], values[k * 4 + 1], values[k * 4 + 2], values[k * 4 + 3]
				).normalized())
			elif path == "position":
				animation.track_insert_key(track_index, time, Vector3(
					values[k * 3], values[k * 3 + 1], values[k * 3 + 2]
				))
			else:
				animation.track_insert_key(track_index, time, Vector3(
					values[k * 3], values[k * 3 + 1], values[k * 3 + 2]
				))
	return animation


## The path from the model root to `index`, as animation tracks want it.
func _node_path(node_defs: Array, index: int) -> String:
	var parts: Array[String] = []
	var at := index
	var guard := 0
	while at >= 0 and guard < 512:
		var def: Dictionary = node_defs[at]
		parts.push_front(String(def.get("name", "node")))
		at = int(def.get("parent", -1))
		guard += 1
	return "/".join(parts)


func _unique(wanted: String, seen: Dictionary) -> String:
	var base := wanted.replace(" ", "_").replace(".", "_") if false else wanted
	var name := base
	var n := 1
	while seen.has(name):
		name = "%s%d" % [base, n]
		n += 1
	seen[name] = true
	return name
