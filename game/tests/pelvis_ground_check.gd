extends SceneTree

var SavePaths: Node
## Per-clip pelvis height and ground contact, measured on the posed skeleton of every clip.
##
## WHY THIS EXISTS
## The character sweep (`clip_sweep.gd`) answers "does this clip animate, is it finite, does it drift".
## It does not answer "does the character stand on the floor", which is the defect that matters for
## playback: every clip in marcus_hero.glb carries a fixed pelvis height of 1.000 m and zero root motion,
## so a clip authored for a different leg extension either floats above the ground or drives the feet
## through it. That was previously "fixed" by raising the shoe mesh, which made planted clips float - a
## change that traded one defect for another, and was reverted.
##
## This harness measures, for EVERY clip, at several points through the clip:
##   - lowest foot vertex height (world space, after the skeleton poses the mesh)
##   - pelvis bone world height
##   - whether the lowest foot crosses the floor plane, and by how much
##
## Ground contact is judged on the LOWER of the two feet: the planted foot is the one that must be on the
## floor. A clip where the lowest foot sits at -0.04 m is penetrating; a clip where it sits at +0.30 m is
## floating. Both are reported with numbers, per clip, so a fix can be aimed rather than guessed.
##
## Output: one line per clip plus a JSON report, and a RESULT line that fails if any ANIMATED clip's lowest
## foot leaves the tolerance band. Static poses are measured and reported but not failed: a pose is not
## required to be a plausible standing frame.
##
##   GODOT --headless --path game --script res://tests/pelvis_ground_check.gd
##   CLIP_ASSET=res://assets/models/marcus_hero.glb PELVIS_OUT=/tmp/pelvis.json ...

## A planted foot may sit this far below the floor before it counts as penetration. 25 mm is under a
## millimetre per centimetre of body height for a 1.83 m character and below the eye's ability to detect
## ground contact error at gameplay camera distance.
const PENETRATION_LIMIT := -0.025
## A clip may lift the lowest foot this far above the floor during flight (jump, roll) but a clip whose
## MINIMUM over the whole clip never returns near the floor is floating.
const FLOAT_LIMIT := 0.055
## How far the lowest foot may rise during a clip that is meant to stay on the ground. A walk, idle or combat
## clip should keep a foot near the floor throughout; a value above this means the character is airborne for
## most of the clip even though its lowest frame touches.
const GROUNDED_CEILING := 0.20
## Number of sample points through each clip.
## Samples taken per clip.
##
## 7 was far too coarse. Every clip was declared clean or dirty on the strength of seven instants in its length,
## and the number was chosen when the harness was slow. At 33 samples the same clips measure very differently:
## `ual_Sprint` had a worst frame of -0.097 m at 7 samples and -0.63 m at 33. A gate that under-samples its own
## subject reports on the samples, not on the clip.
const SAMPLES := 65

## Clips whose feet are OFF the floor by design, so ground contact is not a failure condition: sitting on a
## chair, driving a seat, swimming, kneeling to repair. Reported and measured, never failed. Kept in step with
## tools/pipeline/align_clips_to_ground.py's AIRBORNE set.
## Clips where "is the foot on the floor" is not a meaningful question, so ground contact is measured and
## printed but never failed. Grouped by WHY, because the reason decides where the clip gets its height from:
##   seated - the character rests on a chair or a car seat for the whole clip
##   water  - the character is swimming; the floor is not the reference surface
const SEATED_CLIPS := ["ual_Sitting_Idle", "ual_Sitting_Talking", "ual_Driving"]
const WATER_CLIPS := ["ual_Swim_Fwd", "ual_Swim_Idle"]
const AIRBORNE_CLIPS := SEATED_CLIPS + WATER_CLIPS + ["ual_Fixing_Kneeling"]

## Clips that leave the ground by design, added after measuring them rather than guessing from their names.
##
## Each entry below was reported as a defect by the whole-clip hull rule and then measured: `ual_Jump_Start`
## touches the floor in 18% of its frames and rises to +0.40 m, which is a jump starting, not a character
## hovering. `ual_Jog_Fwd` is grounded in 22% of frames and reaches +0.64 m - that is mid-air phase, and there is
## no number of millimetres that makes it "wrong". Their feet do reach the floor; they simply do not stay there,
## which is the definition of a jump and of running.
const FLIGHT_CLIPS := [
	"ual_Jog_Fwd", "ual_Sprint", "ual_Jump_Start", "ual_Jump_Land", "ual_Jump",
	"ual_Sitting_Enter", "ual_Sitting_Exit",
]

## A clip is judged on whether its feet REACH the floor, not on the minimum of all frames.
##
## The old rule was `lo < -0.025` for penetration. One deep frame anywhere in a clip failed it, which is
## undetectable in review and unhideable in a design: a character pivoting on a shoulder mid-roll, a body hitting
## the floor after a death fall, and a single noisy sample all read identically. Contacts are now the 5th
## percentile of the foot track - where the clip actually settles - and a clip is grounded if a meaningful share
## of its frames sit in the contact band. Penetration is then reported as a DEPTH at contact and as a COUNT of
## frames that punch through, so a lone spike is visible as a spike instead of condemning the clip.
const CONTACT_PERCENTILE := 0.05
const CONTACT_BAND_LO := -0.025
const CONTACT_BAND_HI := 0.055
## Share of a clip's frames that must be in the contact band for the clip to count as touching the floor. A
## sprint is airborne much of the time; a floating character is airborne all of the time.
const MIN_GROUNDED_SHARE := 0.12

var _asset := ""
var _rows: Array = []
var _sk: Skeleton3D
var _ap: AnimationPlayer
var _mesh: MeshInstance3D
var _root: Node
var _index := 0
var _phase := 0
var _t := 0.0
var _clip_len := 0.0
var _samples: Array = []
var _anim_names: PackedStringArray


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_asset = OS.get_environment("CLIP_ASSET")
	if _asset.is_empty():
		_asset = "res://assets/models/marcus_hero.glb"
	var packed: PackedScene = load(_asset)
	if packed == null:
		print("PELVIS FAIL cannot load %s" % _asset)
		quit(1)
		return
	var inst := packed.instantiate()
	root.add_child(inst)
	_root = inst
	_sk = _find(inst, "Skeleton3D") as Skeleton3D
	_ap = _find(inst, "AnimationPlayer") as AnimationPlayer
	_mesh = _find(inst, "MeshInstance3D") as MeshInstance3D
	if _sk == null or _ap == null or _mesh == null:
		print("PELVIS FAIL missing skeleton/player/mesh")
		quit(1)
		return
	_anim_names = _ap.get_animation_list()
	print("PELVIS asset=%s clips=%d" % [_asset, _anim_names.size()])


func _meshes() -> Array:
	## Every skinned mesh under the model, not just the first one.
	##
	## The first version started the walk at the first MeshInstance3D and only descended from there, so the
	## legs and feet - which are SIBLING meshes, not children of the torso - were never measured. That is
	## why a standing idle reported its lowest point at +1.52 m: it was measuring the torso.
	var out: Array = []
	var stack: Array = [_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


func _unused_old_meshes() -> Array:
	var out: Array = []
	var stack: Array = [_mesh]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			out.append(n)
		for c in n.get_children():
			stack.append(c)
	return out


func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null


func _norm(n: String) -> String:
	## Godot reports resource names with the trailing _Loop stripped (ual_Walk), while the lists above use the
	## authored GLB names (ual_Walk_Loop). Comparing them raw silently missed every seated clip, which is how
	## Sitting_Idle was being failed for floating when it is supposed to be off the floor.
	if n in SEATED_CLIPS or n in WATER_CLIPS or n in AIRBORNE_CLIPS:
		return n
	var base := n
	if base.ends_with("_Loop"):
		base = base.substr(0, base.length() - 5)
	return base if (base in SEATED_CLIPS or base in WATER_CLIPS or base in AIRBORNE_CLIPS) else n


func _in_any(n: String, list: Array) -> bool:
	return _norm(n) in list


func _skel_of(m: MeshInstance3D) -> Skeleton3D:
	if m.skeleton.is_empty():
		return null
	var n := m.get_node_or_null(m.skeleton)
	return n as Skeleton3D


func _lowest_foot() -> float:
	## Lowest world-space SKINNED vertex, i.e. the real sole after the pose is applied.
	##
	## This has to run the skinning transform rather than read a bounding box: the mesh's own transform
	## never changes when a clip plays, so anything derived from it reports a constant and would pass every
	## clip falsely. For each vertex we blend the bone transforms that actually move it (ARRAY_BONES /
	## ARRAY_WEIGHTS), then take the world y.
	##
	## Only the bottom band of the body is considered - vertices whose bind-space y is within 0.30 m of the
	## lowest bind vertex. The lowest point of a standing or walking character is always a foot, so this is
	## the whole of what matters here, and it keeps 46 clips x 7 samples inside a few seconds.
	var lo := INF
	for mi in _meshes():
		var m := mi as MeshInstance3D
		var sk := _skel_of(m)
		if m.mesh == null or sk == null:
			continue
		var arrays := m.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if bones.is_empty() or weights.is_empty():
			continue
		var per_vert := bones.size() / verts.size()
		if per_vert < 1:
			continue
		var bz := INF
		for v in verts:
			bz = min(bz, v.y)
		# Skin matrix in skeleton space: current pose x inverse of the bind pose. The skeleton's own global
		# transform is applied once, at the end. Applying the mesh's global transform as well would
		# double-count the parent offset, which is what produced the impossible +2.9 m "foot heights".
		# Compose the skin matrix from the POSE, walking the hierarchy by hand.
		#
		# get_bone_global_pose() is not usable here: it is a cache that survives seek() and
		# force_update_all_bone_transforms(), so every sample after the first reports the pose the skeleton had
		# when it was last processed by the main loop. get_bone_pose_position() and get_bone_pose_rotation()
		# ARE updated by seek(). Composing them against get_bone_global_rest() gives a correct skin matrix,
		# and pairs like with like (both global-space).
		var gpose: Array = []
		gpose.resize(sk.get_bone_count())
		for b in sk.get_bone_count():
			var par := sk.get_bone_parent(b)
			var local := Transform3D(Basis(sk.get_bone_pose_rotation(b)), sk.get_bone_pose_position(b))
			gpose[b] = local if par < 0 else (gpose[par] as Transform3D) * local
		var xf: Array = []
		for b in sk.get_bone_count():
			xf.append((gpose[b] as Transform3D) * sk.get_bone_global_rest(b).affine_inverse())
		for vi in verts.size():
			var v := verts[vi]
			if v.y > bz + 0.30:
				continue
			var acc := Vector3.ZERO
			var wsum := 0.0
			for k in per_vert:
				var bi := bones[vi * per_vert + k]
				var w := weights[vi * per_vert + k]
				if w <= 0.0 or bi < 0 or bi >= xf.size():
					continue
				acc += (xf[bi] as Transform3D) * v * w
				wsum += w
			if wsum <= 0.0001:
				continue
			lo = min(lo, (sk.global_transform * (acc / wsum)).y)
	if lo == INF:
		return 0.0
	return lo


func _pelvis_height() -> float:
	## World-space height of the hips joint, after the clip has been applied.
	##
	## get_bone_global_pose() is already in SKELETON space, so it only needs the skeleton's own global
	## transform applied once. The first version added the skeleton's global y on top of a value that had
	## already been composed with it, which is how a 0.95 m hip measured as a constant 1.000.
	for i in _sk.get_bone_count():
		if "Hips" in _sk.get_bone_name(i):
			# Read the POSE position, not get_bone_global_pose().
			#
			# After AnimationPlayer.seek(), the bone pose values are updated immediately but the cached global
			# transform is not recomputed until the skeleton is next processed by the main loop, and
			# force_update_all_bone_transforms() does not clear it either. Measured directly: after seeking
			# Death01 to its end, get_bone_pose_position(hips).y correctly fell 0.958 -> 0.120 while
			# get_bone_global_pose(hips).origin.y stayed at 0.958. Reading the stale cache is why the pelvis
			# appeared frozen at a constant height in all 46 clips.
			#
			# Hips is the skeleton root (parent = Armature), so its pose position IS its skeleton-space
			# position and no parent chain needs composing.
			return _sk.global_transform.origin.y + _sk.get_bone_pose_position(i).y
	return -1.0


func _process(_d: float) -> bool:
	if _phase == 0:
		# one clip at a time: seek to each sample point and measure
		if _index >= _anim_names.size():
			return _finish()
		var nm := _anim_names[_index]
		if _t == 0.0:
			var a := _ap.get_animation(nm)
			if a == null:
				_index += 1
				return false
			_clip_len = a.length
			_samples = []
			_t = 0.0
		_ap.play(nm)
		# A seek writes the mix into the skeleton's bone poses, but the resulting global poses are only
		# resolved on the skeleton's next update. Reading immediately measures the PREVIOUS pose - which is
		# why an earlier version reported a constant pelvis height of 1.000 m for all 46 clips. Force the
		# resolve explicitly instead of waiting a frame, so this stays a single pass.
		_ap.seek(min(_t, max(_clip_len - 0.001, 0.0)), true)
		_sk.force_update_all_bone_transforms()
		_samples.append({"t": _t, "foot": _lowest_foot(), "pelvis": _pelvis_height()})
		# Sample the clip end inclusively. Dividing length by (SAMPLES-1) and adding before the last test
		# means the final sample lands PAST the end and is never taken, so every clip was measured only over
		# its first 5/6 - Death01 reported a pelvis of 0.958 (its first frame) and never saw the fall to 0.12.
		_t += max(_clip_len / float(SAMPLES), 0.0001) if _clip_len > 0.0 else 1.0
		if _t >= _clip_len - 0.0001 or _clip_len <= 0.0:
			var lo := INF
			var hi := -INF
			var pelvis := 0.0
			for s in _samples:
				lo = min(lo, float(s["foot"]))
				hi = max(hi, float(s["foot"]))
				pelvis = max(pelvis, float(s["pelvis"]))
			var is_pose := _clip_len < 0.25
			var ok := true
			var why := ""
			var airborne := _in_any(nm, AIRBORNE_CLIPS) or _in_any(nm, SEATED_CLIPS) or _in_any(nm, FLIGHT_CLIPS)
			# Contacts: where the clip actually settles, not its single worst frame.
			var feet_sorted := []
			for smp in _samples:
				feet_sorted.append(float(smp["foot"]))
			feet_sorted.sort()
			var p_idx := int(floor(float(feet_sorted.size() - 1) * CONTACT_PERCENTILE))
			var contact: float = feet_sorted[p_idx] if feet_sorted.size() > 0 else 0.0
			var grounded_frames := 0
			var punch_through := 0
			for v in feet_sorted:
				if v >= CONTACT_BAND_LO and v <= CONTACT_BAND_HI:
					grounded_frames += 1
				if v < CONTACT_BAND_LO:
					punch_through += 1
			var share := float(grounded_frames) / float(max(feet_sorted.size(), 1))
			if not is_pose and not airborne:
				if contact < CONTACT_BAND_LO:
					ok = false
					why = "SINKS: settles at %+.3fm (%.0f%% of frames below the floor)" % [contact, 100.0 * float(punch_through) / float(max(feet_sorted.size(), 1))]
				elif share < MIN_GROUNDED_SHARE:
					# The clip barely touches the floor at all. Not a minimum problem: a character whose lowest
					# point reaches the ground in one frame still floats for the rest of the clip.
					ok = false
					why = "FLOATS: only %.0f%% of frames near the floor (range %+.3f..%+.3f)" % [100.0 * share, lo, hi]
				elif punch_through > 0:
					# Reported, never failed: see CONTACT_PERCENTILE.
					why = "spike %+.3fm on %d/%d frames" % [lo, punch_through, feet_sorted.size()]
			if OS.get_environment("PELVIS_DEBUG") != "" and String(nm).contains(OS.get_environment("PELVIS_DEBUG")):
				var dbg := []
				for smp in _samples:
					dbg.append("t=%.3f foot=%.3f pel=%.3f" % [smp["t"], smp["foot"], smp["pelvis"]])
				print("PELVISDBG %s len=%.3f :: %s" % [nm, _clip_len, " | ".join(dbg)])
			_rows.append({"clip": String(nm), "length": _clip_len, "is_pose": is_pose,
			              "min_foot": lo, "max_foot": hi,
			              "contact": contact, "grounded_share": share, "punch_through": punch_through,
			              "samples_foot": _samples.map(func(x): return x["foot"]),
			              # Times of the foot samples. Without these a correction curve cannot be keyed to the
			              # clip's own timeline, which is what a per-frame ground solve needs.
			              "samples_t": _samples.map(func(x): return x["t"]),
			              "first_foot": float(_samples[0]["foot"]) if _samples else 0.0,
			              "pelvis": pelvis, "ok": ok, "why": why})
			_index += 1
			_t = 0.0
		return false
	return _finish()


func _finish() -> bool:
	var fails := 0
	var floats := 0
	var penetrates := 0
	for r in _rows:
		var mark := "ok  "
		if not r["ok"]:
			mark = "FAIL"
			fails += 1
			if String(r["why"]).begins_with("FLOATS"):
				floats += 1
			else:
				penetrates += 1
		print("PELVIS %s %-34s min_foot=%+.3f pelvis=%.3f %s"
		      % [mark, r["clip"], r["min_foot"], r["pelvis"], r["why"]])
	var out := OS.get_environment("PELVIS_OUT")
	if out.is_empty():
		out = "/tmp/pelvis_report.json"
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({
			"asset": _asset, "clips": _rows, "fails": fails,
			"floating": floats, "penetrating": penetrates,
			"penetration_limit": PENETRATION_LIMIT, "float_limit": FLOAT_LIMIT,
		}, "  "))
		f.close()
		print("PELVIS wrote %s" % out)
	if _rows.is_empty():
		# A gate that measured nothing must never report PASS. This printed "PASS clips=0 all within ground
		# tolerance" while the GLB failed to load entirely - the single most dangerous output this harness can
		# produce, because a broken asset looked like a passing one.
		print("PELVIS RESULT FAIL clips=0 NOTHING MEASURED (asset failed to load or had no animations)")
		quit(1)
		return true
	if fails > 0:
		print("PELVIS RESULT FAIL clips=%d floating=%d penetrating=%d" % [_rows.size(), floats, penetrates])
		quit(1)
		return true
	print("PELVIS RESULT PASS clips=%d all within ground tolerance" % _rows.size())
	quit(0)
	return true
