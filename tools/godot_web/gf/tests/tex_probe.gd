extends Node
## Proves, inside the runtime that renders the game, whether a given image buffer decodes.
func _ready() -> void:
	print("TEXPROBE start")
	var sc = load("res://sim/skinned_character.gd").load_file(
		"res://assets_skinned/readyplayer.levmsk")
	if sc == null:
		print("TEXPROBE load_failed")
		get_tree().quit()
		return
	for mat in sc.rig.materials:
		var img = mat["image"]
		print("TEXPROBE %-24s image=%s" % [mat["name"], "null" if img == null else "ok"])
	# Round-trip: take michelle's PNG, which DOES decode, and re-encode it as JPEG in this runtime,
	# then decode that. This isolates "this runtime cannot decode JPEG" from "these JPEG bytes are
	# unacceptable", which are different problems with different fixes.
	var mc = load("res://sim/skinned_character.gd").load_file(
		"res://assets_skinned/michelle.levmsk")
	if mc != null and mc.rig.materials.size() > 0:
		var src = mc.rig.materials[0]["image"]
		if src != null:
			var buf: PackedByteArray = src.save_jpg_to_buffer(0.9)
			print("TEXPROBE made_jpeg bytes=%d" % buf.size())
			var back := Image.new()
			var err := back.load_jpg_from_buffer(buf)
			print("TEXPROBE jpeg_roundtrip err=%d size=%dx%d" % [err, back.get_width(),
				back.get_height()])
			var png: PackedByteArray = src.save_png_to_buffer()
			var back2 := Image.new()
			var err2 := back2.load_png_from_buffer(png)
			print("TEXPROBE png_roundtrip err=%d size=%dx%d" % [err2, back2.get_width(),
				back2.get_height()])
	get_tree().quit()
