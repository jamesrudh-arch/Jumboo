extends SceneTree

## What can this engine actually do? Cheap capability probe.
##
## The browser build is not the native build: it is compiled from a trimmed source
## set, and glTF in particular was absent from the one shipped so far. Every
## decision about how bodies are loaded depends on the answer, so it is asked once
## and printed rather than assumed.

func _initialize() -> void:
	print("CAPABILITY gltf_document: ", ClassDB.class_exists("GLTFDocument"))
	print("CAPABILITY gltf_state: ", ClassDB.class_exists("GLTFState"))
	print("CAPABILITY animation_player: ", ClassDB.class_exists("AnimationPlayer"))
	print("CAPABILITY skeleton3d: ", ClassDB.class_exists("Skeleton3D"))
	print("CAPABILITY navigation_agent: ", ClassDB.class_exists("NavigationAgent3D"))
	print("CAPABILITY audio_stream_wav: ", ClassDB.class_exists("AudioStreamWAV"))
	print("CAPABILITY image_loader_png: ", ClassDB.class_exists("Image"))
	print("CAPABILITY engine: ", Engine.get_version_info())
	print("CAPABILITY renderer: ", RenderingServer.get_video_adapter_name())
	print("CAPABILITY device: ", RenderingServer.get_video_adapter_name())
	quit(0)
