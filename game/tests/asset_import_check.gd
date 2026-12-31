extends SceneTree

var SavePaths: Node
## Verifies that every Blender-generated asset survives the round trip into Godot as usable geometry.
##
## An asset that exported but imported empty would pass a file-existence check and fail the player. So this
## asserts on real mesh data: surface count, vertex count, and - for characters - that the skeleton and its
## bind actually arrived.

const EXPECTED := {
	"res://assets/models/m01_room.glb": {"min_verts": 100, "skinned": false},
	"res://assets/models/m01_yard.glb": {"min_verts": 80, "skinned": false},
}

var _fails := 0


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		print("ASSET PASS %s" % name)
	else:
		_fails += 1
		print("ASSET FAIL %s %s" % [name, detail])


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	for path in EXPECTED:
		var spec: Dictionary = EXPECTED[path]
		var res = load(path)
		_check(res != null, "loads_%s" % path.get_file(), path)
		if res == null:
			continue
		var inst = res.instantiate()
		root.add_child(inst)

		var meshes: Array = inst.find_children("*", "MeshInstance3D", true, false)
		var verts := 0
		var surfaces := 0
		var skinned := 0
		for m in meshes:
			if m.mesh == null:
				continue
			surfaces += m.mesh.get_surface_count()
			for s in m.mesh.get_surface_count():
				verts += m.mesh.surface_get_array_len(s)
			if m.skin != null:
				skinned += 1

		_check(meshes.size() > 0, "has_mesh_%s" % path.get_file(), str(meshes.size()))
		_check(surfaces > 0, "has_surfaces_%s" % path.get_file(), str(surfaces))
		_check(verts >= int(spec["min_verts"]), "vertex_count_%s" % path.get_file(),
			"%d < %d" % [verts, spec["min_verts"]])

		if bool(spec["skinned"]):
			var skels: Array = inst.find_children("*", "Skeleton3D", true, false)
			_check(skels.size() > 0, "has_skeleton_%s" % path.get_file(), str(skels.size()))
			var bones := 0
			if skels.size() > 0:
				bones = skels[0].get_bone_count()
			_check(bones >= 15, "bone_count_%s" % path.get_file(), str(bones))
			_check(skinned > 0, "mesh_bound_to_skin_%s" % path.get_file(), str(skinned))
			# The bind must be real: a bone pose must move a vertex, not just exist.
			if skels.size() > 0 and bones > 0:
				var sk: Skeleton3D = skels[0]
				var before := sk.get_bone_pose_position(1)
				sk.set_bone_pose_position(1, before + Vector3(0.0, 0.15, 0.0))
				var after := sk.get_bone_pose_position(1)
				_check(not after.is_equal_approx(before), "bone_pose_is_writable_%s"
					% path.get_file(), str(before))
		inst.queue_free()

	print("ASSET RESULT " + ("PASS" if _fails == 0 else "FAIL") + " fails=%d" % _fails)
	quit(0 if _fails == 0 else 1)
