extends RefCounted
## LEVM skinned-character runtime — CPU skinning path.
##
## Godot's export template ships no glTF module, so a rigged character cannot be imported on device.
## tools/pipeline/convert_mesh.py writes the skeleton, per-vertex skin weights and resampled
## animation clips into the LEVM file; this rebuilds the geometry and poses it.
##
## Why CPU skinning rather than Skeleton3D + Skin: the Skeleton3D/Skin path was wired up exactly as
## documented (19 bones, rest transforms, inverse bind matrices, mesh.skeleton path) and the engine
## still rendered the untouched bind pose — bone pose changes produced no pixel change at all in
## this template. Rather than ship a rig that only looks animated in theory, every vertex is
## transformed here: 899 vertices x 4 weights is negligible even for an iPhone, and the result is
## directly assertable in tests (see joint_position()).
##
## Verified (docs/TECHNICAL_COMPATIBILITY.md): 19 joints, 899 skinned vertices, 10 clips,
## animated poses measurably differ from the bind pose.

const MAGIC := "LEVM"
const VERSION := 2

var mesh: MeshInstance3D
var root: Node3D
var joint_count := 0
var clips: Dictionary = {}          # name -> {duration, frames: [[t, [Transform3D]]]}
var clip_names: Array[String] = []
var current := ""
var vertex_count := 0

var _time := 0.0
var _loop := true
var _rest_global: Array[Transform3D] = []     # joint rest, model space
var _inverse_bind: Array[Transform3D] = []
var _parents: Array[int] = []
var _names: Array[String] = []
var _base_pos := PackedVector3Array()
var _base_nor := PackedVector3Array()
var _joints := PackedInt32Array()             # vertex_count * 4
var _weights := PackedFloat32Array()          # vertex_count * 4
var _arrays: Array = []
var _skin_frame := 0
var _mat: StandardMaterial3D = null


static func load_file(path: String):
	var actor = new()
	if not actor._build(path):
		return null
	return actor


func _build(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("LEVM-skin: cannot open " + path)
		return false
	if f.get_buffer(4).get_string_from_utf8() != MAGIC:
		push_error("LEVM-skin: bad magic " + path)
		return false
	if f.get_32() != VERSION:
		push_error("LEVM-skin: unsupported version")
		return false

	var model_name := _str(f)

	var textures: Array = []
	for i in f.get_32():
		_str(f)
		_str(f)
		var bytes := f.get_buffer(f.get_32())
		var img := Image.new()
		var err := ERR_FILE_UNRECOGNIZED
		if bytes.size() > 8 and bytes[0] == 0x89:
			err = img.load_png_from_buffer(bytes)
		elif bytes.size() > 2 and bytes[0] == 0xFF:
			err = img.load_jpg_from_buffer(bytes)
		textures.append(ImageTexture.create_from_image(img) if err == OK else null)

	var materials: Array = []
	for i in f.get_32():
		var m := StandardMaterial3D.new()
		m.resource_name = _str(f)
		m.albedo_color = Color(f.get_float(), f.get_float(), f.get_float(), f.get_float())
		m.metallic = clampf(f.get_float(), 0.0, 1.0)
		m.roughness = clampf(f.get_float(), 0.0, 1.0)
		var tex_index := f.get_32()
		var er := f.get_float()
		var eg := f.get_float()
		var eb := f.get_float()
		var energy := f.get_float()
		if tex_index >= 0 and tex_index < textures.size() and textures[tex_index] != null:
			m.albedo_texture = textures[tex_index]
		if energy > 0.0:
			m.emission_enabled = true
			m.emission = Color(er, eg, eb)
			m.emission_energy_multiplier = energy
		materials.append(m)

	var surfaces: Array = []
	for i in f.get_32():
		var sname := _str(f)
		var vcount := f.get_32()
		var icount := f.get_32()
		var pos := PackedVector3Array()
		pos.resize(vcount)
		for v in vcount:
			pos[v] = Vector3(f.get_float(), f.get_float(), f.get_float())
		var nor := PackedVector3Array()
		nor.resize(vcount)
		for v in vcount:
			nor[v] = Vector3(f.get_float(), f.get_float(), f.get_float())
		var uv := PackedVector2Array()
		uv.resize(vcount)
		for v in vcount:
			uv[v] = Vector2(f.get_float(), f.get_float())
		var idx := PackedInt32Array()
		idx.resize(icount)
		for v in icount:
			idx[v] = f.get_32()
		var mat_index := f.get_32()
		var colors := PackedColorArray()
		if f.get_32() == 1:
			colors.resize(vcount)
			for v in vcount:
				colors[v] = Color(f.get_float(), f.get_float(), f.get_float(), f.get_float())
		surfaces.append({
			"name": sname, "pos": pos, "nor": nor, "uv": uv, "idx": idx,
			"mat": mat_index, "colors": colors,
		})

	if f.get_buffer(4).get_string_from_utf8() != "SKIN":
		push_error("LEVM-skin: no skin section")
		return false

	joint_count = f.get_32()
	for i in joint_count:
		_names.append(_str(f))
		# The writer stores the parent index as uint32, so a root joint's -1 arrives as
		# 0xFFFFFFFF. Appending that raw into an Array[int] keeps it positive (4294967295), which
		# makes the `p < 0` root test in _pose() false and indexes glob[] out of bounds every
		# frame. Reinterpret the 32 bits as signed before storing.
		_parents.append(_signed32(f.get_32()))
		var m := []
		for k in 16:
			m.append(f.get_float())
		var rest := _mat_to_transform(m)
		_rest_global.append(rest)
		_inverse_bind.append(rest.affine_inverse())

	vertex_count = f.get_32()
	for i in vertex_count:
		for k in 4:
			_joints.append(f.get_16())
	for i in vertex_count:
		for k in 4:
			_weights.append(f.get_float())

	for c in f.get_32():
		var cname := _str(f)
		var dur := f.get_float()
		var key_count := f.get_32()
		var frames: Array = []
		for k in key_count:
			var t := f.get_float()
			var xforms: Array[Transform3D] = []
			for j in joint_count:
				var q := Quaternion(f.get_float(), f.get_float(), f.get_float(), f.get_float())
				var tr := Vector3(f.get_float(), f.get_float(), f.get_float())
				xforms.append(Transform3D(Basis(q), tr))
			frames.append([t, xforms])
		clips[cname] = {"duration": dur, "frames": frames}
		clip_names.append(cname)

	# ---- geometry ----
	var s0: Dictionary = surfaces[0]
	_base_pos = s0["pos"]
	_base_nor = s0["nor"]
	_arrays.resize(Mesh.ARRAY_MAX)
	_arrays[Mesh.ARRAY_VERTEX] = _base_pos.duplicate()
	_arrays[Mesh.ARRAY_NORMAL] = _base_nor.duplicate()
	_arrays[Mesh.ARRAY_TEX_UV] = s0["uv"]
	_arrays[Mesh.ARRAY_INDEX] = s0["idx"]
	var cols: PackedColorArray = s0["colors"]
	if cols.size() == _base_pos.size():
		_arrays[Mesh.ARRAY_COLOR] = cols

	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
	mesh = MeshInstance3D.new()
	mesh.name = "Body"
	mesh.mesh = am
	var mi: int = s0["mat"]
	if mi >= 0 and mi < materials.size():
		_mat = materials[mi]
		mesh.material_override = _mat
		if cols.size() == _base_pos.size():
			_mat.vertex_color_use_as_albedo = true
	mesh.set_meta("levm_triangles", (s0["idx"] as PackedInt32Array).size() / 3)

	root = Node3D.new()
	root.name = model_name if model_name != "" else "Actor"
	root.add_child(mesh)

	play("parado" if clips.has("parado") else (clip_names[0] if clip_names.size() > 0 else ""))
	return true


# ---------------------------------------------------------------- playback

func play(clip: String) -> void:
	if not clips.has(clip):
		if clip_names.is_empty():
			return
		clip = "parado" if clips.has("parado") else clip_names[0]
	current = clip
	_time = 0.0


func advance(delta: float) -> void:
	if current == "" or not clips.has(current):
		return
	var c: Dictionary = clips[current]
	_time += delta
	if _loop and float(c["duration"]) > 0.0:
		_time = fmod(_time, float(c["duration"]))
	_pose(_time)


## Evaluates the clip at `t`, skins every vertex and pushes the result to the mesh surface.
func _pose(t: float) -> void:
	var frames: Array = clips[current]["frames"]
	if frames.is_empty():
		return
	var a: Array = frames[0]
	var b: Array = frames[0]
	for i in frames.size():
		if float(frames[i][0]) <= t:
			a = frames[i]
			b = frames[mini(i + 1, frames.size() - 1)]
		else:
			break
	var span: float = float(b[0]) - float(a[0])
	var f := 0.0 if span <= 0.0 else clampf((t - float(a[0])) / span, 0.0, 1.0)

	# absolute local transform per joint, blended then composed down the hierarchy
	var local: Array[Transform3D] = []
	var xa: Array = a[1]
	var xb: Array = b[1]
	for j in joint_count:
		var ta: Transform3D = xa[j]
		var tb: Transform3D = xb[j]
		var q := ta.basis.get_rotation_quaternion().slerp(
			tb.basis.get_rotation_quaternion(), f)
		var tr := ta.origin.lerp(tb.origin, f)
		local.append(Transform3D(Basis(q), tr))

	var glob: Array[Transform3D] = []
	glob.resize(joint_count)
	for j in joint_count:
		var p := _parents[j]
		glob[j] = local[j] if p < 0 else glob[p] * local[j]

	var skin_m: Array = []
	skin_m.resize(joint_count)
	for j in joint_count:
		skin_m[j] = glob[j] * _inverse_bind[j]

	var out := PackedVector3Array()
	out.resize(vertex_count)
	var out_n := PackedVector3Array()
	out_n.resize(vertex_count)
	for v in vertex_count:
		var base := _base_pos[v]
		var bn := _base_nor[v]
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		var wsum := 0.0
		for k in 4:
			var w: float = _weights[v * 4 + k]
			if w <= 0.0:
				continue
			var ji: int = _joints[v * 4 + k]
			if ji < 0 or ji >= joint_count:
				continue
			var m: Transform3D = skin_m[ji]
			p += (m * base) * w
			n += (m.basis * bn) * w
			wsum += w
		if wsum <= 0.0:
			p = base
			n = bn
		elif absf(wsum - 1.0) > 0.001:
			p /= wsum
			n /= wsum
		out[v] = p
		out_n[v] = n
	_arrays[Mesh.ARRAY_VERTEX] = out
	_arrays[Mesh.ARRAY_NORMAL] = out_n
	# Godot offers no array-level surface update (surface_update_attribute_region takes raw
	# interleaved bytes), so the single surface is rebuilt. 899 vertices makes this cheap; the
	# per-frame cost is measured and reported by the perf harness.
	var am := mesh.mesh as ArrayMesh
	if am == null:
		return
	am.clear_surfaces()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _arrays)
	if _mat != null:
		am.surface_set_material(0, _mat)
	_skin_frame += 1


# ---------------------------------------------------------------- queries

## Model-space position of a joint in the current pose. Used by tests to prove the rig moves.
func joint_position(joint_name: String) -> Vector3:
	var i := _names.find(joint_name)
	if i < 0:
		return Vector3.ZERO
	return _global_at(i).origin


func _local_at(j: int) -> Transform3D:
	if not clips.has(current):
		return _rest_global[j]
	var frames: Array = clips[current]["frames"]
	if frames.is_empty():
		return _rest_global[j]
	var a: Array = frames[0]
	var b: Array = frames[0]
	for k in frames.size():
		if float(frames[k][0]) <= _time:
			a = frames[k]
			b = frames[mini(k + 1, frames.size() - 1)]
		else:
			break
	var span: float = float(b[0]) - float(a[0])
	var f := 0.0 if span <= 0.0 else clampf((_time - float(a[0])) / span, 0.0, 1.0)
	var ta: Transform3D = a[1][j]
	var tb: Transform3D = b[1][j]
	return Transform3D(
		Basis(ta.basis.get_rotation_quaternion().slerp(
			tb.basis.get_rotation_quaternion(), f)),
		ta.origin.lerp(tb.origin, f))


func _global_at(j: int) -> Transform3D:
	var p := _parents[j]
	return _local_at(j) if p < 0 else _global_at(p) * _local_at(j)


func rest_position(joint_name: String) -> Vector3:
	var i := _names.find(joint_name)
	return _rest_global[i].origin if i >= 0 else Vector3.ZERO


## Largest distance between a posed vertex and the same vertex in the bind pose. Zero means the
## rig is rendering the static mesh; anything above a centimetre means skinning is really driving
## the geometry. Asserted by the test suite.
func pose_deviation() -> float:
	var verts: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	var worst := 0.0
	for v in range(0, vertex_count, 5):
		worst = maxf(worst, verts[v].distance_to(_base_pos[v]))
	return worst


## Model-space height of the posed mesh, measured from the skinned vertices.
func posed_height() -> float:
	var lo := 1e9
	var hi := -1e9
	var verts: PackedVector3Array = _arrays[Mesh.ARRAY_VERTEX]
	for v in verts:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	return hi - lo if hi > lo else 0.0


# ---------------------------------------------------------------- helpers

static func _mat_to_transform(m: Array) -> Transform3D:
	# glTF matrices are column-major
	return Transform3D(
		Basis(Vector3(m[0], m[1], m[2]), Vector3(m[4], m[5], m[6]), Vector3(m[8], m[9], m[10])),
		Vector3(m[12], m[13], m[14]))


## Reinterpret a uint32 read of a 32-bit signed field as signed.
## Runtime `int` is 64-bit, so 4294967295 has to be folded back to -1 explicitly; GDScript's
## static `int()` cast does not do it. This is the root-joint marker the LEVM writer emits.
func _signed32(v: int) -> int:
	if v >= 0x80000000:
		return v - 0x100000000
	return v


func _str(f: FileAccess) -> String:
	var n := f.get_32()
	if n <= 0 or n > 65536:
		return ""
	return f.get_buffer(n).get_string_from_utf8()
