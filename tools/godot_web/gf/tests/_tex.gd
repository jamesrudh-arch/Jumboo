extends SceneTree
func _initialize() -> void:
	print("ERRLIST ERR_FILE_CORRUPT=%d ERR_FILE_UNRECOGNIZED=%d" % [ERR_FILE_CORRUPT, ERR_FILE_UNRECOGNIZED])
	for m in ["soldier", "readyplayer"]:
		var SC = load("res://sim/skinned_character.gd")
		var c = SC.load_file("res://assets_skinned/%s.levmsk" % m)
		if c == null:
			print("TEX %s NULL" % m)
			continue
		var rig = c.rig
		rig.build_materials()
		var n_img := 0
		for mat in rig.materials:
			if mat["image"] != null:
				n_img += 1
		print("TEX %s materials=%d decoded_images=%d" % [m, rig.materials.size(), n_img])
	quit()
