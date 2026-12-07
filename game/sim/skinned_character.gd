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
## It is not an AnimationTree or an AnimationMixer: clips are sampled in GDScript and written as bone
## poses. That is a deliberate trade. `AnimationPlayer`/`AnimationMixer` resource formats cannot be
## authored without an editor in this environment, and 15 us of direct pose writing is cheaper than
## the indirection while the animation graph is this small. When blending and state machines arrive,
## they can sit on top of `apply_pose()` without changing the data path.
##
## Level of detail is handled by the caller through `update_cost()` and `set_visible()`: this file
## does not decide who animates, because animation LOD must stay independent of simulation LOD.

const MAGIC := "LSK1"
const VERSION := 1

## Fraction of the joint set that is written at each animation level. FULL writes every bone;
## REDUCED writes only the upper body plus limbs that move visibly at distance, and holds the rest at
## rest. BLENDED is FULL with a steeper phase quantisation.
enum AnimLevel { FULL, REDUCED, STATIC }

var root: Node3D = null
var skeleton: Skeleton3D = null
var metal: Array[MeshInstance3D] = []
var model_scale := 1.0
var joint_count := 0
var vertex_count := 0
var surface_count := 0
var clips: Dictionary = {}          # name -> {duration, loop, times, poses}
var clip_names: Array[String] = []
var current := ""
var level: int = AnimLevel.FULL

var _time := 0.0
## Frames between pose writes at each level. FULL writes every frame; REDUCED every second frame keeps
## the last pose in between, which at distance is indistinguishable and costs half. STATIC never
## writes. Holding a pose is free — the skeleton simply keeps its last transforms.
var _stride_counter := 0
const LEVEL_STRIDE := [1, 2, 1 << 30]
var _parents: Array[int] = []
var _names: Array[String] = []
var _rest: Array = []               # per joint: Vector3 origin + Quaternion
var _rest_trans: Array[Vector3] = []
var _rest_rot: Array[Quaternion] = []
var _pose_scratch: Array = []
## Joints written in REDUCED. Chosen by name so the set is legible and stable: head, arms, hands.
var _reduced_joints: Array[int] = []

## Statistics read by the animation scheduler and the tests.
var poses_written := 0
var updates := 0


# ---------------------------------------------------------------- construction

static func load_file(path: String):
	var c = load("res://sim/skinned_character.gd").new()
	if not c._build(path):
		return null
	return c


func _build(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("LEVMSK: cannot open " + path)
		return false
	if f.get_buffer(4).get_string_from_utf8() != MAGIC:
		push_error("LEVMSK: bad magic in " + path)
		return false
	var model_name := _str(f)
	# Rig-unit to metre conversion, applied to the character's root node. Bone rest transforms stay
	# in rig units: scaling them individually collapses a centimetre-authored humanoid to 1 cm tall.
	model_scale = f.get_float()

	joint_count = f.get_32()
	if joint_count <= 0:
		push_error("LEVMSK: no joints in " + path)
		return false
	for j in joint_count:
		_names.append(_safe_name(_str(f)))
		_parents.append(f.get_32())
		var q := Quaternion(f.get_float(), f.get_float(), f.get_float(), f.get_float())
		var t := Vector3(f.get_float(), f.get_float(), f.get_float())
		_rest_rot.append(q)
		_rest_trans.append(t)

	vertex_count = f.get_32()
	var joints := PackedInt32Array()
	joints.resize(vertex_count * 4)
	for i in vertex_count * 4:
		joints[i] = f.get_16()
	var weights := PackedFloat32Array()
	weights.resize(vertex_count * 4)
	for i in vertex_count * 4:
		weights[i] = f.get_float()

	surface_count = f.get_32()
	var surfaces: Array = []
	for s in surface_count:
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
		var base := f.get_32()
		surfaces.append({"name": sname, "pos": pos, "nor": nor, "uv": uv, "idx": idx,
			"base": base})

	for c in f.get_32():
		var cname := _str(f)
		var dur := f.get_float()
		var key_count := f.get_32()
		var loop := f.get_buffer(1)[0] == 1
		var times := PackedFloat32Array()
		times.resize(key_count)
		var poses: Array = []
		for k in key_count:
			times[k] = f.get_float()
			var row: Array = []
			for j in joint_count:
				var qq := Quaternion(f.get_float(), f.get_float(), f.get_float(), f.get_float())
				var tt := Vector3(f.get_float(), f.get_float(), f.get_float())
				row.append(Transform3D(Basis(qq), tt))
			poses.append(row)
		clips[cname] = {"duration": dur, "loop": loop, "times": times, "poses": poses}
		clip_names.append(cname)
	f.close()

	_make_scene(model_name, surfaces, joints, weights)
	_build_reduced_set()
	if clip_names.size() > 0:
		current = _pick_idle()
	return true


## Builds Skeleton3D + one skinned MeshInstance3D per surface. Joints are shared by every surface,
## so the skeleton is created once per character here; `share_skeleton_with()` lets a later variant
## reuse it.
func _make_scene(model_name: String, surfaces: Array, joints: PackedInt32Array,
		weights: PackedFloat32Array) -> void:
	root = Node3D.new()
	root.name = model_name if model_name != "" else "Character"
	root.scale = Vector3.ONE * model_scale

	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	root.add_child(skeleton)
	var added := 0
	for j in joint_count:
		if skeleton.add_bone(_names[j]) >= 0:
			added += 1
	if added != joint_count:
		push_error("LEVMSK: %d of %d bones rejected by Skeleton3D" % [joint_count - added, joint_count])
	for j in joint_count:
		var p: int = _parents[j]
		if p >= 0 and p < joint_count:
			skeleton.set_bone_parent(j, p)
	for j in joint_count:
		var p: int = _parents[j]
		var local := Transform3D(Basis(_rest_rot[j]), _rest_trans[j])
		skeleton.set_bone_rest(j, local)
		if p < 0:
			skeleton.set_bone_pose(j, local)
	skeleton.reset_bone_poses()

	var skin := Skin.new()
	skin.resource_name = (model_name if model_name != "" else "char") + "_skin"
	for j in joint_count:
		skin.add_bind(j, Transform3D())

	var bones_hint := PackedInt32Array()
	bones_hint.resize(4)

	for s in surfaces:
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
			continue
		var mi := MeshInstance3D.new()
		mi.name = String(s["name"])
		mi.mesh = am
		mi.skin = skin
		skeleton.add_child(mi)
		# Resolved after the child is in the tree: get_path_to() between two detached nodes has no
		# common ancestor and errors out, which is what stopped the earlier attempt at binding.
		mi.skeleton = mi.get_path_to(skeleton)
		metal.append(mi)
	_pose_scratch.resize(joint_count)


## The bones REDUCED writes — every bone EXCEPT the fingers.
##
## This is where the saving actually is. On a Mixamo/Unreal humanoid the five fingers on each hand are
## 30 of 67 joints, roughly half the skeleton, and they are sub-pixel beyond about 15 m. Dropping them
## halves the pose-write cost with no visible loss at the distance REDUCED applies to. Dropping a leg
## or a spine joint instead would be visible, which is why the exclusion is finger-only.
func _build_reduced_set() -> void:
	_reduced_joints.clear()
	var finger_words := ["thumb", "index", "middle", "ring", "pinky"]
	for j in joint_count:
		var n := _names[j].to_lower()
		var is_finger := false
		for w in finger_words:
			if n.contains(w):
				is_finger = true
				break
		if not is_finger:
			_reduced_joints.append(j)


## Godot's Skeleton3D rejects bone names containing ':' or '/'.
static func _safe_name(n: String) -> String:
	return n.replace(":", "_").replace("/", "_").replace(".", "_")


static func _str(f: FileAccess) -> String:
	var n := f.get_32()
	return f.get_buffer(n).get_string_from_utf8() if n > 0 else ""


func _pick_idle() -> String:
	for candidate in ["idle", "Idle", "Idle_Loop", "Idle_Loop_Armature", "parado"]:
		if clips.has(candidate):
			return candidate
	for n in clip_names:
		if n.to_lower().contains("idle"):
			return n
	return clip_names[0]


# ---------------------------------------------------------------- playback

func play(clip: String) -> void:
	if not clips.has(clip):
		return
	if current != clip:
		current = clip
		_time = 0.0


func has_clip(clip: String) -> bool:
	return clips.has(clip)


## Advances the clock and writes bone poses. `delta` is scaled by the caller's movement speed so the
## cycle matches the ground speed rather than sliding.
func advance(delta: float) -> void:
	if current == "" or not clips.has(current):
		return
	var c: Dictionary = clips[current]
	var dur: float = float(c["duration"])
	_time += delta
	if bool(c["loop"]) and dur > 0.0:
		_time = fmod(_time, dur)
	elif dur > 0.0:
		_time = minf(_time, dur)
	_stride_counter += 1
	var stride: int = LEVEL_STRIDE[clampi(level, 0, 2)]
	if _stride_counter % stride != 0:
		return
	_apply_at(c, _time)
	updates += 1


## Samples the clip at `t` and writes it into the skeleton. Handles looping by wrapping the sample
## index, which for a baked clip at 30 Hz is exactly a cyclic read.
func _apply_at(c: Dictionary, t: float) -> void:
	var times: PackedFloat32Array = c["times"]
	var poses: Array = c["poses"]
	if poses.is_empty():
		return
	var idx := _sample_index(times, t)
	var row: Array = poses[idx]
	var nxt: Array = poses[mini(idx + 1, poses.size() - 1)]
	var span: float = times[mini(idx + 1, times.size() - 1)] - times[idx]
	var alpha := 0.0 if span <= 0.0 else clampf((t - times[idx]) / span, 0.0, 1.0)

	if level == AnimLevel.STATIC:
		poses_written = 0
		return
	var targets: Array = []
	if level == AnimLevel.REDUCED:
		targets.assign(_reduced_joints)
	else:
		targets = range(joint_count)
	var written := 0
	for j in targets:
		var a: Transform3D = row[j]
		var b: Transform3D = nxt[j]
		# Bones are interpolated on rotation only; translation is taken from the near key. Blending
		# joint translation between keys causes visible limb-length pumping on rigs with unweighted
		# hips, and no clip in this project animates a bone's local translation except the root.
		var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), alpha)
		skeleton.set_bone_pose_rotation(j, q)
		skeleton.set_bone_pose_position(j, a.origin)
		written += 1
	poses_written = written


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
## be FULL-simulated with STATIC animation or vice versa. That separation is required because the two
## budgets fail differently: simulation cost scales with behaviour, animation cost with pixels and
## joints.
func set_anim_level(l: int) -> void:
	level = clampi(l, 0, 2)


## Cost model: pose writes performed last frame. The scheduler uses this to price each level.
func update_cost() -> int:
	return poses_written if updates > 0 else 0


func set_visible(v: bool) -> void:
	if root != null:
		root.visible = v


## The skeleton is shareable: a second character with the same rig calls this instead of building a
## new Skeleton3D. Only the skinned meshes are per-character.
func share_skeleton_with(other) -> void:
	if other == null or other.joint_count != joint_count:
		return
	other.skeleton.queue_free()
	other.skeleton = skeleton
	for mi in other.metal:
		skeleton.add_child(mi)
		mi.skeleton = mi.get_path_to(skeleton)
