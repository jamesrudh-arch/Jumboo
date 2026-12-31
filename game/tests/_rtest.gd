extends SceneTree

var SavePaths: Node
func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	print("RT display=", DisplayServer.get_name())
	print("RT video_adapter=", RenderingServer.get_video_adapter_name())
	print("RT driver=", RenderingServer.get_video_adapter_vendor())
	print("RT viewport_size=", root.get_viewport().size)
	var img = root.get_viewport().get_texture().get_image() if root.get_viewport().get_texture() else null
	print("RT image=", "null" if img == null else ("%dx%d" % [img.get_width(), img.get_height()]))
	if img:
		img.save_png("/tmp/rtest.png")
		print("RT saved")
	quit(0)
