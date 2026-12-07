extends SceneTree
## Can this environment create a real RenderingDevice? If yes, frames can be rendered offscreen.
## If not, no rendered frame is possible here and that stays a documented blocker.
func _initialize() -> void:
	print("RD_PROBE display=", DisplayServer.get_name())
	print("RD_PROBE video_adapter=", RenderingServer.get_video_adapter_name())
	var rd: RenderingDevice = RenderingServer.create_local_rendering_device()
	if rd == null:
		print("RD_PROBE local_rendering_device=NULL")
		quit(1)
		return
	print("RD_PROBE device=", rd.get_device_name())
	print("RD_PROBE vendor=", rd.get_device_vendor_name())
	print("RD_PROBE api=", rd.get_device_api_version())
	print("RD_PROBE RD_CREATED_OK")
	quit(0)
