extends SceneTree

func _initialize() -> void:
	print("SAVEPATHS_AUTOLOAD_READY=" + str(root.get_node_or_null("SavePaths") != null))
	print("GODOT_USER_DATA_DIR=" + OS.get_user_data_dir())
	print("XDG_DATA_HOME=" + OS.get_environment("XDG_DATA_HOME"))
	quit()
