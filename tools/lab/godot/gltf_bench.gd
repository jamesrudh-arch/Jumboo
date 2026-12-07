extends SceneTree
## Loads every .glb in the staged library through the native glTF importer and reports
## timing, success rate, node/tri counts. This is the measurement the project never had.
func _initialize() -> void:
	# Optional: dump clip names for a single file so the retarget map can be built from real names.
	var one := OS.get_environment("GLTF_ONE")
	if one != "":
		_dump_clips(one)
		quit()
		return
	var files: Array = []
	_collect("res://assets/library", files)
	print("BENCH files=%d" % files.size())
	var ok := 0
	var fail := 0
	var t_total := 0
	var tris_total := 0
	var skins := 0
	var clips := 0
	var tris := 0
	var nodes := 0
	var failures: Array = []
	var slowest := ["", 0]
	for f in files:
		var t0 := Time.get_ticks_msec()
		var doc = ClassDB.instantiate("GLTFDocument")
		var st = ClassDB.instantiate("GLTFState")
		var err = doc.append_from_file(f, st)
		if err != OK:
			fail += 1
			if failures.size() < 12:
				failures.append("%s err=%d" % [f.get_file(), err])
			continue
		var scene = doc.generate_scene(st)
		if scene == null:
			fail += 1
			continue
		ok += 1
		var dt := Time.get_ticks_msec() - t0
		t_total += dt
		if dt > int(slowest[1]):
			slowest = [f.get_file(), dt]
		var stack := [scene]
		while not stack.is_empty():
			var n = stack.pop_back()
			nodes += 1
			if n is MeshInstance3D and n.mesh:
				tris += n.mesh.get_faces().size() / 3
				if n.skin != null:
					skins += 1
			if n is AnimationPlayer:
				clips += n.get_animation_list().size()
			for c in n.get_children():
				stack.append(c)
		scene.free()
	tris_total = tris
	print("BENCH ok=%d fail=%d total_ms=%d avg_ms=%.1f nodes=%d tris=%d skinned_meshes=%d clips=%d"
		% [ok, fail, t_total, float(t_total) / maxf(1.0, float(ok)), nodes, tris_total, skins,
			clips])
	print("BENCH slowest=%s:%dms" % [slowest[0], slowest[1]])
	if not failures.is_empty():
		print("BENCH failures ", failures)
	quit()

func _dump_clips(path: String) -> void:
	var doc = ClassDB.instantiate("GLTFDocument")
	var st = ClassDB.instantiate("GLTFState")
	if doc.append_from_file(path, st) != OK:
		print("CLIPS load_failed")
		return
	var scene = doc.generate_scene(st)
	var ap: AnimationPlayer = _walk(scene, "AnimationPlayer")
	var skel: Skeleton3D = _walk(scene, "Skeleton3D")
	if ap == null:
		print("CLIPS none")
		return
	var names: Array = ap.get_animation_list()
	names.sort()
	print("CLIPS count=%d bones=%d" % [names.size(), skel.get_bone_count() if skel else -1])
	for n in names:
		print("CLIP %s" % n)


func _walk(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _walk(c, cls)
		if r:
			return r
	return null


func _collect(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	for f in d.get_files():
		if f.ends_with(".glb"):
			out.append(dir_path + "/" + f)
	for sub in d.get_directories():
		_collect(dir_path + "/" + sub, out)
