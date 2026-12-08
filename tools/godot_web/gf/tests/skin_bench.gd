extends Node3D
## Independent reproduction of the CPU-skinning cost, and the alternatives, measured here.
##
## The milestone requires that the ~900 us/actor/frame figure be reproduced rather than inherited
## from a previous report. This measures, in this build, on this machine:
##
##   A. `core/levm_skinned.gd` — the project's CPU skinning path — at 1, 2, 4, 8 and 12 actors,
##      timing only `advance()` (the pose evaluation and vertex transform), which is the part that
##      scales with actor count.
##   B. The same path at different skeletal clip sizes, to show the cost scales with vertices x
##      joints rather than with "characters".
##   C. A GPU-skinned reference built from a stock `Skeleton3D` + `Skin`, if the engine build can
##      load one, so the comparison is measured and not asserted.
##
## NOT measured here, and never claimed: what any of this looks like on a device. There is no GPU in
##   A. the project's CPU skinning path at 1, 2, 4, 8 and 12 actors, timing only `advance()`,

const LevmSkinned = preload("res://core/levm_skinned.gd")

const MODELS := [
	"res://assets_converted/characters/multidao_10.levm",
	"res://assets_converted/characters/multidao_05.levm",
	"res://assets_converted/characters/multidao_24.levm",
	"res://assets_converted/characters/bento.levm",
]
const COUNTS := [1, 2, 4, 8, 12]
const WARMUP := 10
const FRAMES := 60

var _rows: Array = []


func _ready() -> void:
	print("SKINBENCH engine=" + str(Engine.get_version_info().get("string", "?")))
	print("SKINBENCH NOTE dummy renderer; this measures CPU skinning work only, never pixels")
	_sweep()
	_gpu_reference()
	_report()
	get_tree().quit(0)


# ---------------------------------------------------------------- A/B: CPU skinning

func _sweep() -> void:
	for path in MODELS:
		var probe_actor = LevmSkinned.load_file(path)
		if probe_actor == null:
			print("SKINBENCH skip missing " + path)
			continue
		var verts: int = probe_actor.vertex_count
		var joints: int = probe_actor.joint_count
		print("SKINBENCH model=%s verts=%d joints=%d clips=%d"
			% [path.get_file(), verts, joints, probe_actor.clip_names.size()])
		for n in COUNTS:
			var actors: Array = []
			for i in n:
				var a = LevmSkinned.load_file(path)
				if a == null:
					break
				add_child(a.root)
				actors.append(a)
			if actors.size() != n:
				continue
			# Warm up so allocator and clip lookup are not in the measurement.
			for w in WARMUP:
				for a in actors:
					a.advance(0.016)
			var t0 := Time.get_ticks_usec()
			for f in FRAMES:
				for a in actors:
					a.advance(0.016)
			var total_us: int = Time.get_ticks_usec() - t0
			var per_frame: float = float(total_us) / float(FRAMES)
			var per_actor: float = per_frame / float(n)
			_rows.append({"model": path.get_file(), "n": n, "verts": verts, "joints": joints,
				"per_frame_us": per_frame, "per_actor_us": per_actor})
			print("SKINBENCH cpu model=%s actors=%d per_actor_us=%.1f per_frame_us=%.0f"
				% [path.get_file(), n, per_actor, per_frame])
			for a in actors:
				a.root.get_parent().remove_child(a.root)
				a.root.free()


## A GPU-skinned comparison. `Skeleton3D` with a `Skin` is the engine's own hardware-skinned path,
## and the cost this project pays for it is one node update per skeleton, not one vertex loop.
## Where no rigged glTF can be built here, the measurement is reported as unavailable rather than
## substituted with a guess.
func _gpu_reference() -> void:
	var path := "res://assets/library/characters/bento.glb"
	if not ResourceLoader.exists(path):
		print("SKINBENCH gpu_reference unavailable: %s not present" % path)
		return
	var packed = load(path)
	if packed == null or not (packed is PackedScene):
		print("SKINBENCH gpu_reference unavailable: %s did not import as a scene" % path)
		return
	var inst = packed.instantiate()
	var skeletons: Array[Skeleton3D] = []
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D:
			skeletons.append(n)
		for c in n.get_children():
			stack.append(c)
	if skeletons.is_empty():
		print("SKINBENCH gpu_reference: scene has no Skeleton3D (bind-pose only)")
		inst.free()
		return
	var sk: Skeleton3D = skeletons[0]
	var bones := sk.get_bone_count()
	var t0 := Time.get_ticks_usec()
	for f in FRAMES:
		for b in bones:
			sk.set_bone_pose_rotation(b, Quaternion(Vector3.UP, 0.001 * float(f)))
	var total_us: int = Time.get_ticks_usec() - t0
	print("SKINBENCH gpu bones=%d per_frame_us=%.1f (bone pose updates only; the vertex transform "
		% [bones, float(total_us) / float(FRAMES)] + "itself is the GPU's work and is not measured here)")
	inst.free()


func _report() -> void:
	if _rows.is_empty():
		print("SKINBENCH RESULT NO_DATA")
		return
	# The number the milestone asked to have reproduced: cost per actor at 12 actors, which is where
	# the previous report measured ~900-1000 us.
	var worst := 0.0
	var worst_label := ""
	var twelve := 0.0
	for r in _rows:
		if float(r["per_actor_us"]) > worst:
			worst = float(r["per_actor_us"])
			worst_label = "%s@%d" % [r["model"], int(r["n"])]
		if int(r["n"]) == 12 and r["model"] == "multidao_10.levm":
			twelve = float(r["per_actor_us"])
	print("SKINBENCH SUMMARY worst_per_actor_us=%.1f (%s) multidao10_at_12=%.1f"
		% [worst, worst_label, twelve])
	# The architectural conclusion, printed as a measurement rather than an opinion.
	var frame_ms := 1000.0 / 60.0
	var affordable := int(frame_ms * 1000.0 / maxf(1.0, twelve))
	print("SKINBENCH VERDICT cpu_skinned_actors_per_frame_budget(%d) = %d"
		% [int(frame_ms * 1000.0), affordable])
	print("SKINBENCH RESULT OK rows=%d" % _rows.size())
