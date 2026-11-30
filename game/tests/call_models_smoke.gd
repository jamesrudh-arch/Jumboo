extends SceneTree

## Checks the cooked-asset recipes that let the browser build run the opening.
##
## Every one of these encodes something that was wrong once and was expensive to find,
## so they are asserted rather than remembered:
##   godot --headless --script res://tests/call_models_smoke.gd
## The engine should print "CALL MODELS SMOKE: ok" and exit 0.

const RECIPE_DIR := "res://asset_records/call/"
const NAMES: Array[String] = ["pickup", "conversation"]

var failures: Array[String] = []


func _check(condition: bool, message: String) -> void:
	if condition:
		print("  ok   ", message)
	else:
		failures.append(message)
		print("  FAIL ", message)


func _load_meta(name: String) -> Dictionary:
	var path := RECIPE_DIR + name + ".json"
	_check(FileAccess.file_exists(path), name + ".json exists")
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(parsed is Dictionary, name + ".json parses")
	return parsed if parsed is Dictionary else {}


func _initialize() -> void:
	print("CALL MODELS SMOKE")
	# The call script looks these up by name; renaming any of them breaks the scene.
	# The two models do not carry the same furniture: the desk ("table") and the incoming
	# call's "answer" controls exist only in the pickup, and the conversation is the
	# model with the 27 elapsed-call counters. One shared list applied to both reported
	# four false failures on the conversation.
	for model in NAMES:
		var name: String = model
		var required_nodes: Array = [
			"phone grip control", "char1", "decline button", "decline caption",
			"call state", "lower note", "caller name", "display surface",
		]
		if model == "pickup":
			required_nodes += ["table", "answer button", "answer caption", "caller detail"]
		else:
			required_nodes += ["elapsed call 00", "elapsed call 26"]
		var meta := _load_meta(name)
		if meta.is_empty():
			continue
		var bin_path := RECIPE_DIR + name + ".bin"
		_check(FileAccess.file_exists(bin_path), name + ".bin exists")

		var nodes: Array = meta.get("nodes", [])
		var node_names := {}
		for node in nodes:
			node_names[String(node.get("name", ""))] = true
		for required in required_nodes:
			_check(node_names.has(required), "%s has node '%s'" % [name, required])

		# A skeleton whose bones are not in the tree animates nothing.
		var skeletons: Array = meta.get("skeletons", [])
		_check(skeletons.size() == 1, name + " has one skeleton")
		if skeletons.size() == 1:
			var skeleton: Dictionary = skeletons[0]
			var bones: Array = skeleton.get("bones", [])
			_check(bones.size() > 0, "%s skeleton has %d bones" % [name, bones.size()])
			# The inverse bind matrices are what keep the mesh assembled; substituting
			# bone rests for them spikes the character into a starburst.
			_check(skeleton.get("ibm", null) != null, name + " carries inverse bind matrices")
			if skeleton.get("ibm", null) != null:
				_check(int(skeleton["ibm"]["count"]) == bones.size() * 16,
					"%s has 16 floats of bind matrix per bone" % name)

		# The animation is what moves the opening on: without it `animation_finished`
		# never fires and main.gd waits forever.
		_check(meta.get("animation", null) != null, name + " has an animation")
		var animation: Dictionary = meta.get("animation", {})
		_check(float(animation.get("duration", 0.0)) > 0.0,
			"%s animation is %.2fs" % [name, float(animation.get("duration", 0.0))])
		_check(animation.get("tracks", []).size() > 0,
			"%s has %d animation tracks" % [name, animation.get("tracks", []).size()])

		# Textures: PNG only, because this build has no JPEG decoder, and every skinned
		# surface must reference a file that exists.
		var textured := 0
		var surfaces := 0
		for mesh in meta.get("meshes", []):
			for surface in mesh.get("surfaces", []):
				surfaces += 1
				var file = surface.get("textureFile", null)
				if file == null:
					continue
				textured += 1
				var path := RECIPE_DIR + String(file)
				_check(FileAccess.file_exists(path), "%s texture exists: %s" % [name, file])
				_check(String(file).ends_with(".png"),
					"%s texture is PNG (this build cannot decode JPEG)" % name)
		_check(textured > 0, "%s has %d textured surfaces of %d" % [name, textured, surfaces])

	print("CALL MODELS SMOKE: ", "ok" if failures.is_empty() else "%d failure(s)" % failures.size())
	quit(0 if failures.is_empty() else 1)
