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
const SKELETON_NAME := "Skeleton3D"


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
		# A fixed name, because animation tracks must name this node in their path and
		# engine-generated names ("@Skeleton3D@2") cannot be predicted. `_skinned_parent`
		# is the only place skeletons are attached, so this name is unique.
		skeleton.name = SKELETON_NAME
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
		# Centimetres to metres. The scanned rigs are authored at ~180 units tall and
		# the bind matrices are in those units, so scaling a node instead of the
		# skeleton left the bones 100x apart from the mesh they drive - which draws a
		# giant collided silhouette rather than a man. Godot has a first-class way to
		# say "this rig is in centimetres", and it is this.
		skeleton.motion_scale = _unit_scale(node_defs, mesh_defs, sk_i)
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
			# A skinned mesh is placed by its skin, so any transform here multiplies
			# into a body that is already positioned by the bind matrices. In the
			# enemy packs the skeleton lives on a different branch from the mesh's
			# node, and inheriting that branch's transform put a 45 m body on a 0.5 m
			# creature. Identity is the correct, and now explicit, answer.
			mesh_instance.transform = Transform3D.IDENTITY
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
	# The cooked cast stores its clips under `animations`, the call models under `animation`.
	# Warning about the former was noise on every crowd member - the clips were there all
	# along and were being built a few lines below.
	if not meta.has("animation") and not meta.has("animations"):
		push_warning("recipe has no animation: " + String(meta.get("name", "?")))
	# The call models carry one animation; the cooked cast carries one per clip
	# (idle, walk, shoot, death...). Both shapes are read here, so one player handles
	# either file.
	var built: Array = _build_animations(node_defs, node_objs, _bone_map(skeletons, node_defs))
	if not built.is_empty():
		var player := AnimationPlayer.new()
		player.name = "AnimationPlayer"
		# An AnimationMixer cannot hold an animation directly: animations live in an
		# AnimationLibrary, which is then added to the player under a name.
		var library := AnimationLibrary.new()
		for entry in built:
			library.add_animation(String(entry["name"]), entry["animation"] as Animation)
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


## The scale factor between this rig's units and metres.
##
## Read off the topmost ancestor of the skeleton's host node: every scan in
## `assets/characters` sits under an `Armature` node carrying 0.01, which is how the
## exporter says "the vertices are in centimetres".
func _unit_scale(node_defs: Array, mesh_defs: Array, skin_i: int) -> float:
	for m in mesh_defs:
		if int(m.get("skin", -1)) != skin_i:
			continue
		var at := int(node_defs[int(m["node"])].get("parent", -1))
		var guard := 0
		var top := at
		while at >= 0 and guard < 64:
			top = at
			at = int(node_defs[at].get("parent", -1))
			guard += 1
		if top >= 0:
			var s: Array = node_defs[top].get("s", [1, 1, 1])
			return float(s[0])
	return 1.0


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
		var path := _texture_path(String(texture_file))
		# An image only becomes a Texture2D after Godot imports it, and there is no
		# editor in the browser build to write the .import record — so fall back to
		# decoding the file directly, the same way the opening loads its audio.
		var texture: Texture2D = null
		if ResourceLoader.exists(path):
			texture = load(path) as Texture2D
		if texture == null and FileAccess.file_exists(path):
			var image := Image.load_from_file(path)
			if image and not image.is_empty():
				# These atlases are 2048 square. Four characters at that size is 64 MB of
				# VRAM before a single frame is drawn, and the browser build has a hard
				# ceiling it hits while the first street is still being built - which shows
				# up as everything failing to load after a certain point, not as a texture
				# problem. Bodies are seen from a few metres at most on a phone, so 1024 is
				# indistinguishable and a quarter of the memory.
				if image.get_width() > 512 or image.get_height() > 512:
					image.resize(mini(image.get_width(), 512), mini(image.get_height(), 512),
						Image.INTERPOLATE_LANCZOS)
				texture = ImageTexture.create_from_image(image)
		if texture:
			material.albedo_texture = texture
		else:
			push_warning("TEX could not load: " + path)
	# A scanned face is a photogrammetry normal map; without it the skin reads as
	# painted plastic at two metres. The ORM map does the same for fabric.
	var normal_file = surface.get("normalFile", null)
	if normal_file != null and String(normal_file) != "":
		var normal_tex := _load_texture(_texture_path(String(normal_file)))
		if normal_tex:
			material.normal_enabled = true
			material.normal_texture = normal_tex
			material.normal_scale = 1.0
	var orm_file = surface.get("ormFile", null)
	if orm_file != null and String(orm_file) != "":
		var orm_tex := _load_texture(_texture_path(String(orm_file)))
		if orm_tex:
			material.orm_texture = orm_tex
	return material


func _texture_path(file: String) -> String:
	# The recipe's own directory first: the cast cook writes its textures beside its
	# .bin, so guessing a fixed folder is what made every scanned body fall back to
	# flat colour with a "TEX could not load" warning.
	var own := String(meta.get("textureDir", ""))
	if own != "" and FileAccess.file_exists(own + file):
		return own + file
	for dir in ["res://asset_records/cast/", "res://asset_records/call/", "res://asset_records/enemies/"]:
		if FileAccess.file_exists(dir + file):
			return dir + file
	return "res://asset_records/cast/" + file


## An image only becomes a Texture2D after Godot imports it, and there is no editor
## in the browser build to write the .import record - so fall back to decoding the
## file directly, the same way the opening loads its audio.
func _load_texture(path: String) -> Texture2D:
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		texture = load(path) as Texture2D
	if texture == null and FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image and not image.is_empty():
			texture = ImageTexture.create_from_image(image)
	return texture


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


## Every animation in the recipe, as `[{name, animation}]`.
##
## The `animations` array is the cast cook's shape; the single `animation` key is the
## call models' shape. A recipe with neither returns an empty list and the caller
## simply builds no player.
## Node index -> the name of the bone it drives, for every node a skeleton owns.
##
## glTF animates nodes; Godot animates bones through their `Skeleton3D`. The node
## transform of a joint *is* its bone pose, so a track aimed at the joint node does
## nothing except fight the skeleton - the body stays in its bind pose forever. This
## map is what lets a track be retargeted to `Skeleton3D:bone_name` instead.
## Maps a glTF *node* index to the skeleton bone name that node drives.
##
## `joints` and `bones` are two parallel arrays in two different orderings, and conflating
## them is silent: `joints[slot]` is the node index for bone *slot*, while `bones[slot]` is
## the name for that same slot. Indexing the names by the node index assigns a real bone
## name to nearly every node - so every track path resolves and validates - while each
## channel drives the wrong bone. The visible result was a character frozen in its bind
## pose with all 23 clips "playing", which read as broken skinning for hours.
##
## `joints` is in skin-slot order and is not sorted, so the slot must come from enumerating
## it, never from the node index itself.
func _bone_map(skeletons: Array, node_defs: Array) -> Dictionary:
	var out := {}
	for sk in skeletons:
		var names: Array = sk.get("bones", [])
		var joints: Array = sk.get("joints", [])
		for slot in mini(names.size(), joints.size()):
			var node_i := int(joints[slot])
			if node_i >= 0 and node_i < node_defs.size():
				out[node_i] = String((names[slot] as Dictionary).get("name", ""))
	return out


func _build_animations(node_defs: Array, node_objs: Array[Node3D], bone_of: Dictionary = {}) -> Array:
	var out := []
	var many: Array = meta.get("animations", [])
	if not many.is_empty():
		for spec in many:
			var anim := _animation_from(spec, node_defs, node_objs, bone_of)
			if anim:
				out.append({"name": String((spec as Dictionary).get("name", "clip")), "animation": anim})
		return out
	if meta.has("animation") and meta["animation"] != null:
		var anim := _animation_from(meta["animation"], node_defs, node_objs, bone_of)
		if anim:
			out.append({"name": String((meta["animation"] as Dictionary).get("name", "Scene")), "animation": anim})
	return out


func _animation_from(spec: Dictionary, node_defs: Array, node_objs: Array[Node3D], bone_of: Dictionary = {}) -> Animation:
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
		# A joint's channels belong to the skeleton, not to the node: "rotation" on a
		# bone is a bone pose, and the track path has to say so or it does nothing.
		var bone_name := String(bone_of.get(node_i, ""))
		if bone_name != "":
			animation.track_set_path(track_index, NodePath("%s:bone_pose/%s" % [
				_skeleton_path(node_defs, bone_of, node_i), bone_name]))
		else:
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


## The path from the model root to the skeleton that owns this bone.
##
## The skeleton is attached to the skinned mesh's parent node (see `_skinned_parent`),
## so the path is that node's path plus the skeleton's fixed name.
func _skeleton_path(node_defs: Array, bone_of: Dictionary, node_i: int) -> String:
	for m in meta.get("meshes", []):
		if int(m.get("skin", -1)) < 0:
			continue
		var mesh_node := int(m["node"])
		var host := int(node_defs[mesh_node].get("parent", -1))
		if host >= 0 and (_is_ancestor(node_defs, host, node_i) or host == node_i):
			return "%s/%s" % [_node_path(node_defs, host), SKELETON_NAME]
		if _is_ancestor(node_defs, mesh_node, node_i):
			return "%s/%s" % [_node_path(node_defs, mesh_node), SKELETON_NAME]
	return SKELETON_NAME


## True when `anc` is `node` or one of its ancestors.
func _is_ancestor(node_defs: Array, anc: int, node: int) -> bool:
	var at := node
	var guard := 0
	while at >= 0 and guard < 128:
		if at == anc:
			return true
		at = int(node_defs[at].get("parent", -1))
		guard += 1
	return false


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
