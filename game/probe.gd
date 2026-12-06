extends Node

func _ready() -> void:
	print("PROBE-BEGIN")
	var checks := {
		"GLTFDocument": "GLTFDocument",
		"Image": "Image",
		"ArrayMesh": "ArrayMesh",
		"SurfaceTool": "SurfaceTool",
		"AudioStreamWAV": "AudioStreamWAV",
		"AudioStreamMP3": "AudioStreamMP3",
		"AudioStreamOggVorbis": "AudioStreamOggVorbis",
		"FontFile": "FontFile",
		"SystemFont": "SystemFont",
		"Label3D": "Label3D",
		"CSGShape3D": "CSGShape3D",
		"MultiMeshInstance3D": "MultiMeshInstance3D",
		"NavigationMesh": "NavigationMesh",
		"NavigationRegion3D": "NavigationRegion3D",
		"PhysicsServer3D": "PhysicsServer3D",
		"AnimationTree": "AnimationTree",
		"AnimationPlayer": "AnimationPlayer",
		"ResourceSaver": "ResourceSaver",
		"ResourceLoader": "ResourceLoader",
		"JSON": "JSON",
		"FastNoiseLite": "FastNoiseLite",
		"WorldEnvironment": "WorldEnvironment",
		"DirectionalLight3D": "DirectionalLight3D",
		"GPUParticles3D": "GPUParticles3D",
		"GridMap": "GridMap",
		"MeshLibrary": "MeshLibrary",
	}
	for k in checks:
		print("HAS %s = %s" % [k, ClassDB.class_exists(checks[k])])
	print("VER %s" % Engine.get_version_info().string)
	print("RENDERER %s" % RenderingServer.get_video_adapter_name())
	print("PROBE-END")
	get_tree().quit()
