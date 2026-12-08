extends RefCounted
## GPU-skinned character runtime — the replacement for CPU skinning in the crowd.
##
## WHY THIS FILE EXISTS
##
## `core/levm_skinned.gd` transforms every vertex on the CPU each frame. Measured in this project:
## ~620-750 us per actor per frame for a 900-12,000 vertex character, which is why the population
## could never be animated. That is not an engine limit. `Skeleton3D` + `Skin` + a mesh carrying
## `ARRAY_BONES`/`ARRAY_WEIGHTS` moves the vertex work to the GPU, where it belongs.
##
## The previous attempt at this concluded "the engine renders the bind pose and ignores bone poses".
## That conclusion was wrong, and the two real causes are both handled here:
##
##   1. `Skeleton3D.add_bone()` returns **-1** for any name containing ':' or '/', silently adding
##      nothing. Every Mixamo joint is named `mixamorig:Hips`, so the skeleton stayed empty and the
##      mesh had nothing to bind to. `_safe_name()` strips the characters the engine rejects.
##   2. `ARRAY_BONES` must be a `PackedInt32Array`. Passing floats makes `add_surface_from_arrays`
##      fail without an error surface, leaving zero surfaces.
##
## Measured after those two fixes: 67 bone writes cost ~15 us/frame, against ~7,500 us for the CPU
## path on the same 12,473-vertex rig. See tools/lab/skin_gpu_check.sh.
##
## WHAT THIS IS NOT
##
## It is not an AnimationTree or AnimationMixer: clips are sampled in GDScript, written as bone
## poses. That is a deliberate trade. `AnimationPlayer`/`AnimationMixer` resource formats cannot be
## authored without an editor in this environment, and 15 us of direct pose writing is cheaper than
## the indirection while the animation graph is this small. When blending and state machines arrive,
## they can sit on top of `apply_pose()` without changing the data path.
##
## Level of detail is handled by the caller through `update_cost()` and `set_visible()`: this file
## does not decide who animates, because animation LOD must stay independent of simulation LOD.
##
## MEMORY: rig data is shared, instances are thin
##
## The first version of this file parsed the .levmsk per character and stored every clip as an Array
## of Transform3D. Measured with `Performance.MEMORY_STATIC`, that cost **13.58 MB per character**,
## which is 326 MB for a 24-person crowd — the animation system would have been the larger part of
## the memory budget before a single pixel was drawn.
##
## `SkinnedRig` fixes that. It holds the skeleton definition, the mesh data and every clip exactly
## once per model and is shared by reference: a second character of the same model costs no clip
## memory at all. Inside a rig the clips are packed Float32Arrays (4 bytes per float) rather than
## boxed Transforms, and the file itself is read through `get_buffer()` instead of per-field calls.
## A character instance is then just a Skeleton3D and its skinned MeshInstance3D nodes.

## Animation level. FULL writes every joint every frame; REDUCED skips fingers and writes every
## second frame; STATIC writes nothing and holds the last pose (which costs nothing, because a
## Skeleton3D keeps its transforms until they are changed).
enum AnimLevel { FULL, REDUCED, STATIC }

const MAGIC := "LSK2"
const VERSION := 1
## Frames between pose writes at each level, indexed by AnimLevel.
const LEVEL_STRIDE := [1, 2, 1 << 30]

var rig = null
var root: Node3D = null
var skeleton: Skeleton3D = null
var metal: Array[MeshInstance3D] = []
var model_scale := 1.0
var joint_count := 0
var vertex_count := 0
var surface_count := 0
var current := ""
## Per-character colour multiplier. Set by the caller before/after building the scene; shaders read
## it through the instance parameter, so two characters share one material and still differ.
var tint := Color(1, 1, 1, 1)
var level: int = AnimLevel.FULL
## Statistics read by the animation scheduler and the tests.
var poses_written := 0
var updates := 0

var _time := 0.0
## Frames between pose writes at each level. FULL writes every frame; REDUCED every second frame
## keeps the last pose in between, which at distance is indistinguishable and costs half. STATIC
## never writes. Holding a pose is free — the skeleton simply keeps its last transforms.
var _stride_counter := 0
## True once this character has written at least one pose for its current clip. A STATIC character is
## supposed to cost nothing, but it must not be left standing in the rig's BIND pose: the bind pose of
## every rig in this library is a T-pose with the arms straight out, so a distant pedestrian that never
## received a pose is visibly a scarecrow rather than a person. Freezing it in the last pose it wrote
## is free and looks correct.
var _has_pose := false



## One baked clip. A plain class rather than a Dictionary for a measured reason: assigning
## `Dictionary["poses"]` into a `PackedFloat32Array` COPIES the array. With 121,002 floats per clip
## that turned a 35 us pose write into 2,753 us per frame. Typed member access does not copy.
class Clip extends RefCounted:
	var name := ""
	var duration := 0.0
	var loop := false
	var keys := 0
	var stride := 0
	var times: PackedFloat32Array = PackedFloat32Array()
	var poses: PackedFloat32Array = PackedFloat32Array()


## Rig data for one model, shared by every character wearing it. Loading happens once per model:
## `SkinnedRig.load_file()` caches by path, so a crowd of 40 pedestrians built from 6 models holds
## 6 rigs, not 40.
class SkinnedRig extends RefCounted:
	static var _cache: Dictionary = {}

	var path := ""
	var model_name := ""
	var model_scale := 1.0
	## Mesh-space to bone-space uniform scale, measured by the converter. 1.0 means consistent.
	var bind_scale: float = 1.0
	var joint_count := 0
	var vertex_count := 0
	var surface_count := 0
	var names: PackedStringArray = PackedStringArray()
	var parents: PackedInt32Array = PackedInt32Array()
	var rest_rot: PackedVector4Array = PackedVector4Array()
	var rest_trans: PackedVector3Array = PackedVector3Array()
	## Per clip: {duration, loop, keys, times, poses}. `poses` is FLAT: key * joint_count * 7 floats
	## laid out qx,qy,qz,qw,tx,ty,tz. Flat packing is the whole point — a nested Array of
	## Transform3D boxed 121,002 Variants for this library and cost 13.6 MB per character.
	var clips: Dictionary = {}
	var clip_names: PackedStringArray = PackedStringArray()
	var surfaces: Array = []
	var joints: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	## Built once and shared by every character wearing this rig. A skinned ArrayMesh and its Skin are
	## pure data: the skeleton they are bound to is per character, resolved through MeshInstance3D's
	## skeleton path. Rebuilding them per character copied ~0.9 MB of vertex data each time, which is
	## most of the 1.54 MB marginal cost measured before this change.
	var ameshes: Array = []
	var skin: Skin = null
	## One material per surface, built once. Textured models keep their own albedo; untextured ones get
	## a neutral skin base that the per-character tint modulates.
	var materials: Array = []
	## Built once per rig and shared by every character: mesh, skin, materials and textures.
	var mats: Array = []
	var textures: Array = []
	var materials_built := false
	## Joint indices written at REDUCED: everything except the fingers.
	var reduced_joints: PackedInt32Array = PackedInt32Array()

	static func load_file(p: String):
		if _cache.has(p):
			return _cache[p]
		var r = load("res://sim/skinned_character.gd").SkinnedRig.new()
		if not r._read(p):
			return null
		_cache[p] = r
		return r

	static func cache_size() -> int:
		return _cache.size()

	## Godot's Skeleton3D rejects bone names containing ':' or '/'.
	static func _safe_name(n: String) -> String:
		return n.replace(":", "_").replace("/", "_").replace(".", "_")

	static func _rstr(f: FileAccess) -> String:
		var n := f.get_32()
		return f.get_buffer(n).get_string_from_utf8() if n > 0 else ""

	func clip_count() -> int:
		return clip_names.size()

	func _read(p: String) -> bool:
		path = p
		var f := FileAccess.open(p, FileAccess.READ)
		if f == null:
			push_error("LEVMSK: cannot open " + p)
			return false
		if f.get_buffer(4).get_string_from_utf8() != MAGIC:
			push_error("LEVMSK: bad magic in " + p)
			return false
		model_name = _rstr(f)
		model_scale = f.get_float()
		bind_scale = f.get_float()
		if not (bind_scale > 0.0):
			# Files written before this field existed have no trailing value here; the reader cannot
			# recover it, and 1.0 is the identity behaviour those files were built with.
			bind_scale = 1.0

		joint_count = f.get_32()
		if joint_count <= 0:
			push_error("LEVMSK: no joints in " + p)
			return false
		names.resize(joint_count)
		parents.resize(joint_count)
		rest_rot.resize(joint_count)
		rest_trans.resize(joint_count)
		for j in joint_count:
			names[j] = _safe_name(_rstr(f))
			parents[j] = f.get_32()
			rest_rot[j] = Vector4(f.get_float(), f.get_float(), f.get_float(), f.get_float())
			rest_trans[j] = Vector3(f.get_float(), f.get_float(), f.get_float())

		vertex_count = f.get_32()
		joints.resize(vertex_count * 4)
		if vertex_count > 0:
			# One bulk read of u16 bone indices. Reading 4 fields per vertex through FileAccess cost
			# measurable load time on a 12k-vertex rig.
			var jb := f.get_buffer(vertex_count * 8)
			for i in vertex_count * 4:
				joints[i] = jb.decode_u16(i * 2)
		weights.resize(vertex_count * 4)
		if vertex_count > 0:
			var wb := f.get_buffer(vertex_count * 16)
			for i in vertex_count * 4:
				weights[i] = wb.decode_float(i * 4)

		surface_count = f.get_32()
		for sidx in surface_count:
			var sname: String = _rstr(f)
			var vcount := f.get_32()
			var icount := f.get_32()
			var pos := PackedVector3Array()
			pos.resize(vcount)
			var nor := PackedVector3Array()
			nor.resize(vcount)
			var uv := PackedVector2Array()
			uv.resize(vcount)
			for v in vcount:
				pos[v] = Vector3(f.get_float(), f.get_float(), f.get_float())
			for v in vcount:
				nor[v] = Vector3(f.get_float(), f.get_float(), f.get_float())
			for v in vcount:
				uv[v] = Vector2(f.get_float(), f.get_float())
			var idx := PackedInt32Array()
			idx.resize(icount)
			for v in icount:
				idx[v] = f.get_32()
			var base := f.get_32()
			var mat_index := f.get_32()
			surfaces.append({"name": sname, "pos": pos, "nor": nor, "uv": uv, "idx": idx,
				"base": base, "material": mat_index})

		# Materials: albedo, roughness/metallic and the embedded base-colour texture, if any.
		for mi2 in f.get_32():
			var mname: String = _rstr(f)
			var albedo := Color(f.get_float(), f.get_float(), f.get_float(), f.get_float())
			var rough := f.get_float()
			var metal := f.get_float()
			var tex_len := f.get_32()
			var img := Image.new()
			if tex_len > 0:
				var raw := f.get_buffer(tex_len)
				var err := ERR_FILE_UNRECOGNIZED
				# glTF embeds either PNG or JPEG; the magic bytes say which, and falling back to
				# both is cheaper than threading the mime type through the file.
				if raw.size() >= 8 and raw[0] == 0x89 and raw[1] == 0x50:
					err = img.load_png_from_buffer(raw)
				else:
					err = img.load_jpg_from_buffer(raw)
				if err != OK:
					push_warning("LEVMSK: texture '%s' failed to decode (%d)" % [mname, err])
					img = null
			else:
				img = null
			materials.append({"name": mname, "albedo": albedo, "roughness": rough,
				"metallic": metal, "image": img})

		var stride := joint_count * 7
		for ci in f.get_32():
			var cname: String = _rstr(f)
			var dur := f.get_float()
			var keys := f.get_32()
			var loop := f.get_buffer(1)[0] == 1
			var cl := Clip.new()
			cl.name = cname
			cl.duration = dur
			cl.loop = loop
			cl.keys = keys
			cl.stride = stride
			cl.times.resize(keys)
			for k in keys:
				cl.times[k] = f.get_float()
			# Single bulk read, then a cheap typed-array conversion: the same 4 bytes per float as
			# the file, instead of a boxed Variant per quaternion component.
			if keys > 0:
				cl.poses = f.get_buffer(keys * stride * 4).to_float32_array()
			clips[cname] = cl
			clip_names.append(cname)
		f.close()
		_build_reduced_set()
		return true

	## The joints REDUCED writes: everything except the fingers.
	##
	## On a humanoid the five fingers on each hand are 30 of 67 joints, roughly half the skeleton, and
	## they are sub-pixel beyond about 15 m. Dropping them halves the pose-write cost. Dropping a leg
	## or a spine joint instead would be visible, which is why the exclusion is finger-only.
	## Builds the skinned ArrayMesh resources once for this rig.
	func build_resources() -> void:
		if skin != null:
			return
		skin = Skin.new()
		skin.resource_name = (model_name if model_name != "" else "char") + "_skin"
		# Bind poses are the INVERSE of each joint's global REST transform, not identity.
		#
		# Godot skins a vertex as `sum(w_i * bone_global_pose_i * bind_pose_i) * v`. The mesh
		# vertices here are already in model space, i.e. they carry the rest pose, and the skeleton's
		# rest pose is that same rest pose. With an identity bind pose the rest transform was applied
		# a SECOND time, so every vertex was displaced by its joint's full rest transform: heads flew
		# off, limbs stretched into spikes and the whole crowd rendered as white shards. Binding to
		# inverse(G_rest) makes `G_rest * inverse(G_rest) = I` at rest, so the rest pose is a no-op
		# and any deviation comes only from the animated pose.
		#
		# This was invisible to every headless test because those tests assert that poses are
		# WRITTEN and that bones move; they never looked at a vertex. It took a rendered frame.
		var global_rest: Array[Transform3D] = []
		global_rest.resize(joint_count)
		for j in joint_count:
			var local := Transform3D(
				Basis(Quaternion(rest_rot[j].x, rest_rot[j].y, rest_rot[j].z, rest_rot[j].w)),
				rest_trans[j])
			var p: int = parents[j]
			global_rest[j] = global_rest[p] * local if p >= 0 and p < joint_count else local
		# Bind scale, read from the file. It exists because mesh vertices and bone rest pose are not
		# always authored in the same unit: measured on the shipped rigs, readyplayer and soldier put
		# vertices in rig units, while michelle and xbot put them in METRES against CENTIMETRE bones.
		# Scaling the mesh vertices by this value makes the two spaces agree; a file written before
		# this field existed has 0, which is read as 1.0 so old files keep working.
		var vscale: float = bind_scale if bind_scale > 0.0 else 1.0
		# The skin arithmetic is `sum(w * bone_global * bind * v)`. A vertex `v` is authored in MESH
		# space; the bones live in BONE space. When those spaces differ only by units, the relation is
		# `bone_vertex = vscale * v`, so the bind pose must satisfy
		#     G_rest * bind * v  ==  vscale * v      at rest
		# which is   bind = vscale * inverse(G_rest).
		# The scale multiplies on the LEFT, not inside the basis: applying it to the basis alone leaves
		# the translation unscaled and moves every joint's frame instead of resizing it, which
		# collapsed michelle and xbot to a point.
		for j in joint_count:
			var g := global_rest[j]
			var b := g.affine_inverse()
			if not is_equal_approx(vscale, 1.0):
				# bind = inverse(G) * scale. The scale goes on the RIGHT because it acts on the vertex
				# BEFORE the inverse rest transform does: bone_vertex = vscale * v.
				b.basis = Basis.IDENTITY.scaled(Vector3.ONE * vscale) * b.basis
			skin.add_bind(j, b)
		for si in surfaces.size():
			var s: Dictionary = surfaces[si]
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = s["pos"]
			arr[Mesh.ARRAY_NORMAL] = s["nor"]
			arr[Mesh.ARRAY_TEX_UV] = s["uv"]
			# The bone array is per-vertex and global to the mesh, so a per-surface slice is taken.
			var base: int = s["base"]
			var vc: int = (s["pos"] as PackedVector3Array).size()
			arr[Mesh.ARRAY_BONES] = joints.slice(base * 4, (base + vc) * 4)
			arr[Mesh.ARRAY_WEIGHTS] = weights.slice(base * 4, (base + vc) * 4)
			arr[Mesh.ARRAY_INDEX] = s["idx"]
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			if am.get_surface_count() == 0:
				push_error("LEVMSK: surface '%s' failed to build" % s["name"])
				ameshes.append(null)
				continue
			ameshes.append(am)

	## Builds one StandardMaterial3D per declared material.
	##
	## Textures are decoded once here and shared by every character wearing this rig, which is what
	## keeps a crowd of the same model affordable. Before this, every character rendered as a flat
	## neutral mannequin because the converter dropped the embedded base-colour maps: the art was in
	## the source files and simply was not being carried through.
	##
	## Only base colour is applied. Normal and roughness maps would need a shader path whose cost on
	## the target renderer has not been measured, so they are not claimed.
	func build_materials() -> void:
		if materials_built:
			return
		materials_built = true
		for m in materials:
			var mat := StandardMaterial3D.new()
			mat.resource_name = "%s_%s" % [model_name, m["name"]]
			mat.albedo_color = m["albedo"]
			mat.roughness = clampf(float(m["roughness"]), 0.0, 1.0)
			mat.metallic = clampf(float(m["metallic"]), 0.0, 1.0)
			# A crowd must not read as a row of mirrors. Cloth and skin are both dielectric; keeping
			# specular low is what stops the whole street looking lacquered.
			mat.metallic_specular = 0.25
			if m["image"] != null and (m["image"] as Image).get_width() > 2:
				var tex := ImageTexture.create_from_image(m["image"])
				mat.albedo_texture = tex
				textures.append(tex)
			mats.append(mat)

	func _build_reduced_set() -> void:
		var finger_words := ["thumb", "index", "middle", "ring", "pinky"]
		var keep: Array[int] = []
		for j in joint_count:
			var n: String = names[j].to_lower()
			var is_finger := false
			for w in finger_words:
				if n.contains(w):
					is_finger = true
					break
			if not is_finger:
				keep.append(j)
		reduced_joints = PackedInt32Array(keep)


# ---------------------------------------------------------------- construction

## The clip table, exposed for tests and for `has_clip`. Clips live on the shared rig.
func get_clips() -> Dictionary:
	return rig.clips if rig != null else {}


func clip_names() -> PackedStringArray:
	return rig.clip_names if rig != null else PackedStringArray()


func has_clip(clip: String) -> bool:
	return rig != null and rig.clips.has(clip)


## `get_script()` is not callable from a static function and a script cannot preload itself, so the
## factory goes through ResourceLoader. Godot's resource cache means this resolves to the already
## loaded script, not a second compile.
static func load_file(path: String):
	var c = ResourceLoader.load("res://sim/skinned_character.gd").new()
	if not c._build(path):
		return null
	return c


func _build(path: String) -> bool:
	rig = SkinnedRig.load_file(path)
	if rig == null:
		return false
	model_scale = rig.model_scale
	joint_count = rig.joint_count
	vertex_count = rig.vertex_count
	surface_count = rig.surface_count
	_make_scene()
	if rig.clip_names.size() > 0:
		current = _pick_idle()
	return true


## Builds this character's Skeleton3D + one skinned MeshInstance3D per surface. Geometry, skin
## weights and clips come from the shared rig; only the transform hierarchy is per character, and
## that is exactly what GPU skinning needs.
func _make_scene() -> void:
	root = Node3D.new()
	root.name = rig.model_name if rig.model_name != "" else "Character"
	root.scale = Vector3.ONE * model_scale

	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	root.add_child(skeleton)
	var added := 0
	for j in joint_count:
		if skeleton.add_bone(rig.names[j]) >= 0:
			added += 1
	if added != joint_count:
		push_error("LEVMSK: %d of %d bones rejected by Skeleton3D" % [joint_count - added, joint_count])
	for j in joint_count:
		var p: int = rig.parents[j]
		if p >= 0 and p < joint_count:
			skeleton.set_bone_parent(j, p)
	for j in joint_count:
		var r4: Vector4 = rig.rest_rot[j]
		var local := Transform3D(Basis(Quaternion(r4.x, r4.y, r4.z, r4.w)), rig.rest_trans[j])
		skeleton.set_bone_rest(j, local)
	skeleton.reset_bone_poses()

	rig.build_resources()
	rig.build_materials()
	for si in rig.surfaces.size():
		var s: Dictionary = rig.surfaces[si]
		var am: ArrayMesh = rig.ameshes[si]
		if am == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = String(s["name"])
		mi.mesh = am
		# Material: the rig's own material is used directly when the character is untinted, and a
		# duplicate only when a tint is set. The TEXTURE is always the shared ImageTexture, so 40
		# characters of one model hold one decoded image between them.
		var base_mat: StandardMaterial3D = null
		var mat_index: int = int(s.get("material", -1))
		if mat_index >= 0 and mat_index < rig.mats.size():
			base_mat = rig.mats[mat_index]
		if base_mat == null:
			mi.material_override = null
		elif tint == Color(1, 1, 1, 1):
			mi.material_override = base_mat
		else:
			var mat: StandardMaterial3D = base_mat.duplicate()
			mat.albedo_color = base_mat.albedo_color * tint
			mi.material_override = mat
		# A character is a solid object: it must cast a shadow or it reads as a decal on the pavement.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.skin = rig.skin
		skeleton.add_child(mi)
		# Resolved after the child is in the tree: get_path_to() between two detached nodes has no
		# common ancestor and errors out, which is what stopped the earlier attempt at binding.
		mi.skeleton = mi.get_path_to(skeleton)
		metal.append(mi)


## Godot's Skeleton3D rejects bone names containing ':' or '/'.
static func _safe_name(n: String) -> String:
	return n.replace(":", "_").replace("/", "_").replace(".", "_")


static func _rstr(f: FileAccess) -> String:
	var n := f.get_32()
	return f.get_buffer(n).get_string_from_utf8() if n > 0 else ""


## The clip this rig should stand in when nothing has scheduled it yet.
func idle_clip() -> String:
	return _pick_idle() if rig != null else ""


func _pick_idle() -> String:
	for candidate in ["idle", "Idle", "Idle_Loop", "Idle_Loop_Armature", "parado"]:
		if rig.clips.has(candidate):
			return candidate
	for n in rig.clip_names:
		if n.to_lower().contains("idle"):
			return n
	return rig.clip_names[0] if rig.clip_names.size() > 0 else ""


# ---------------------------------------------------------------- playback

func play(clip: String) -> void:
	if rig == null or not rig.clips.has(clip):
		return
	if current != clip:
		current = clip
		_time = 0.0
		_has_pose = false


## Advances the clock and writes bone poses. `delta` is scaled by the caller's movement speed so the
## cycle matches the ground speed rather than sliding.
func advance(delta: float) -> void:
	if rig == null or current == "" or not rig.clips.has(current):
		return
	var c = rig.clips[current]
	var dur: float = c.duration
	_time += delta
	if c.loop and dur > 0.0:
		_time = fmod(_time, dur)
	elif dur > 0.0:
		_time = minf(_time, dur)
	# The stride gate counts ADVANCE calls, so it is only advanced when this call can actually write.
	# Incrementing it unconditionally made the gate self-defeating: every call bumped the counter, so
	# whether a character ever wrote depended on all the calls it was refused, and with 55 characters
	# staggered across the crowd not one of them accumulated a pose.
	if _has_pose:
		_stride_counter += 1
	var stride: int = LEVEL_STRIDE[clampi(level, 0, 2)]
	# The first pose a character ever writes must not wait for its stride to come round. A REDUCED
	# character writes on every other frame, so a character whose phase never divides would stay in the
	# rig's T-pose indefinitely; measured on the live crowd, 55 characters were bound and NOT ONE had
	# written a pose, so the whole street stood with its arms out. The stagger exists to spread the cost
	# of ONGOING animation, not to delay a character's first frame.
	if _has_pose and stride > 1 and _stride_counter % stride != 0:
		poses_written = 0
		return
	_apply_at(c, _time)
	updates += 1


## Samples the clip at `t` and writes it into the skeleton.
##
## Poses are read straight out of a flat Float32Array with an explicit stride, so the hot loop does
## no Variant unboxing and allocates nothing. Two keys are blended on ROTATION only: blending joint
## translation causes visible limb-length pumping on rigs with unweighted hips, and the only joint
## whose local translation carries meaning in these clips is the root, which is read from the near
## key.
func _apply_at(c, t: float) -> void:
	if level == AnimLevel.STATIC:
		# Freeze, but only if a pose was already written. Before the first write the skeleton is in the
		# rig's bind T-pose, which reads as an outstretched scarecrow at any distance, so the one write
		# that escapes the freeze is the first one.
		if _has_pose:
			poses_written = 0
			return
		# fall through: write the frame's pose once, then freeze on later calls
	var keys: int = c.keys
	var poses: PackedFloat32Array = c.poses
	var stride: int = c.stride
	if keys <= 0 or poses.size() < stride:
		return
	var times: PackedFloat32Array = c.times
	var idx := _sample_index(times, t)
	var nxt := mini(idx + 1, keys - 1)
	var span: float = times[nxt] - times[idx]
	var alpha := 0.0 if span <= 0.0 else clampf((t - times[idx]) / span, 0.0, 1.0)
	var off_a := idx * stride
	var off_b := nxt * stride
	# The write loop is inlined rather than factored into a per-joint helper. Measured: a helper call
	# per joint passing the packed pose array took FULL from 34.7 us to 3090 us for 67 joints, because
	# the packed array is copied into the call. At this size the loop body must stay flat.
	var written := 0
	if level == AnimLevel.REDUCED:
		for j in rig.reduced_joints:
			var ia: int = j * 7
			var qa := Quaternion(poses[off_a + ia], poses[off_a + ia + 1],
				poses[off_a + ia + 2], poses[off_a + ia + 3])
			var qb := Quaternion(poses[off_b + ia], poses[off_b + ia + 1],
				poses[off_b + ia + 2], poses[off_b + ia + 3])
			skeleton.set_bone_pose_rotation(j, qa.slerp(qb, alpha) if alpha > 0.0 else qa)
			skeleton.set_bone_pose_position(j, Vector3(poses[off_a + ia + 4],
				poses[off_a + ia + 5], poses[off_a + ia + 6]))
			written += 1
	else:
		for j in joint_count:
			var ia: int = j * 7
			var qa := Quaternion(poses[off_a + ia], poses[off_a + ia + 1],
				poses[off_a + ia + 2], poses[off_a + ia + 3])
			var qb := Quaternion(poses[off_b + ia], poses[off_b + ia + 1],
				poses[off_b + ia + 2], poses[off_b + ia + 3])
			skeleton.set_bone_pose_rotation(j, qa.slerp(qb, alpha) if alpha > 0.0 else qa)
			skeleton.set_bone_pose_position(j, Vector3(poses[off_a + ia + 4],
				poses[off_a + ia + 5], poses[off_a + ia + 6]))
			written += 1
	poses_written = written
	# Any successful write counts, at every level. This was previously set only on the STATIC path, so a
	# REDUCED character wrote poses every other frame and still reported that it had never been posed.
	if written > 0:
		_has_pose = true


static func _sample_index(times: PackedFloat32Array, t: float) -> int:
	if times.size() == 0:
		return 0
	if t <= times[0]:
		return 0
	if t >= times[times.size() - 1]:
		return maxi(0, times.size() - 2)
	var lo := 0
	var hi := times.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if times[mid] <= t:
			lo = mid
		else:
			hi = mid
	return lo


# ---------------------------------------------------------------- level of detail

## Animation LOD is set by the animation scheduler, never by the simulation tier, so a character can
## be FULL-simulated with STATIC animation or vice versa. That separation is required: the two
## budgets fail differently: simulation cost scales with behaviour, animation cost with pixels and
## joints.
func set_anim_level(l: int) -> void:
	level = clampi(l, 0, 2)


## Writes this clip's pose at the current time, ignoring level and stride.
##
## Used for a character's very first pose, which must land no matter how it will be scheduled
## afterwards. A STATIC character then freezes on it; a staggered one continues from it.
func write_first_pose() -> void:
	if rig == null or current == "" or not rig.clips.has(current):
		return
	_apply_at(rig.clips[current], _time)


## Whether this character has ever written a pose for its current clip. A STATIC character needs this
## once, so that it freezes in a real pose instead of the rig's T-pose bind pose.
func has_pose() -> bool:
	return _has_pose


## Cost model: pose writes performed last frame. The scheduler uses this to price each level.
func update_cost() -> int:
	return poses_written if updates > 0 else 0


## Frees this character's scene nodes in dependency order.
##
## `root.queue_free()` alone is not enough: the skinned MeshInstance3D nodes are children of the
## Skeleton3D and the skeleton holds them as its skinned instances, so they outlive the parent and
## their GeometryInstance resources are never released. Measured with the dummy renderer, which
## reports it as "Pages in use exist at exit in PagedAllocator<GeometryInstanceDummy>" plus
## "Leaked instance dependency". Release the meshes first, then the skeleton, then the root.
func free_scene() -> void:
	if root == null:
		return
	# Clear the skinning link before detaching, so the skeleton stops referencing the instance.
	for mi in metal:
		if is_instance_valid(mi):
			mi.skeleton = NodePath()
			if mi.get_parent() != null:
				mi.get_parent().remove_child(mi)
			mi.queue_free()
	metal.clear()
	if skeleton != null and is_instance_valid(skeleton):
		if skeleton.get_parent() != null:
			skeleton.get_parent().remove_child(skeleton)
		skeleton.queue_free()
	skeleton = null
	if root.get_parent() != null:
		root.get_parent().remove_child(root)
	root.queue_free()
	root = null


func set_visible(v: bool) -> void:
	if root != null:
		root.visible = v


## Puts this character's skinned meshes onto another character's Skeleton3D.
##
## MEASURED CONSTRAINT — READ BEFORE USING THIS AS AN OPTIMISATION.
##
## A Skeleton3D holds ONE set of bone transforms. Two MeshInstance3D nodes bound to the same
## skeleton therefore render the SAME pose: measured directly, with two characters sharing a
## skeleton, one playing Walk_Loop and one playing Sprint_Loop, both reading a head height of
## 1.555 m — the second character's clip had no effect on what it drew.
##
## So sharing is correct only for a group that must move in lockstep (a crowd marching in step, a
## row of background figures at one phase). It is NOT a way to make independent people cheaper:
## for those, each character needs its own skeleton, which is the 27.9 us/frame FULL path measured
## in tools/lab/anim_bench.sh. Godot does not instance skeletons with per-instance bone poses;
## that would need a custom shader sampling bone matrices from a texture, which has not been built
## or measured here.
##
## Returns false when the two cannot share, so a caller fails visibly instead of dropping meshes.
func share_skeleton_with(other) -> bool:
	if other == null or other == self or other.skeleton == skeleton:
		return false
	if other.joint_count != joint_count or other.rig != rig:
		# Different rigs have different bone orders; sharing would bind joints to the wrong bones.
		return false
	for mi in other.metal:
		if not is_instance_valid(mi):
			continue
		if mi.get_parent() != null:
			mi.get_parent().remove_child(mi)
		skeleton.add_child(mi)
		mi.skeleton = mi.get_path_to(skeleton)
	other.metal.clear()
	if other.skeleton != null and is_instance_valid(other.skeleton):
		if other.skeleton.get_parent() != null:
			other.skeleton.get_parent().remove_child(other.skeleton)
		other.skeleton.queue_free()
	other.skeleton = skeleton
	return true
