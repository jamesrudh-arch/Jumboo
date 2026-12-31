extends SceneTree

var SavePaths: Node
## Renders a tight head shot of Marcus with the facial driver live, paused at the widest mouth opening of a line.
##
## The story shots frame a whole body: at that distance the mouth is a few pixels, so a screenshot from them
## cannot evidence a viseme. Two things make this shot trustworthy:
##   1. The camera angle is taken from the cinematic's OWN camera, so it looks at the face from wherever the
##      sequence already proved the face is visible - no guessing which way a Mixamo rig faces.
##   2. It advances until mouth_open crosses a threshold, then stops, so the frame is captured mid-vowel
##      rather than on whatever arbitrary weight the clock happened to land on.
## AT_MAX = search window in seconds, MIN_OPEN = required mouth_open, SHOT_OUT / SHOT_NAME as usual.
var _f := 0
var _vp: SubViewport
var _seq: Node
var _done := false

func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	_vp = SubViewport.new()
	_vp.size = Vector2i(720, 720)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	_seq = load("res://scenes/cinematics/opening.tscn").instantiate()
	_seq.manual_clock = true
	_vp.add_child(_seq)

func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		var at_max := float(OS.get_environment("AT_MAX"))
		var want := float(OS.get_environment("MIN_OPEN"))
		var want_shot := OS.get_environment("WANT_SHOT")
		var total := 0.0
		var face = _seq.get("_face")
		var best := 0.0
		var at := 0.0
		while total < at_max:
			_seq.advance(1.0 / 60.0)
			total += 1.0 / 60.0
			if face != null:
				var mo: float = face.mouth_open()
				if mo > best:
					best = mo
				at = total
				# Only take the frame while the sequence is already on a shot that frames Marcus: the "door"
				# and "window" shots look at his back, and a back-of-head close-up evidences nothing.
				# A negative threshold asks for the opposite frame: a closed mouth in the same shot, so the pair
				# reads as a controlled comparison rather than two unrelated screenshots.
				var hit := (mo <= -want) if want < 0.0 else (mo >= want)
				if hit and (want_shot == "" or _seq.shot == want_shot):
					break
		var mroot: Node3D = _seq.get_node("Marcus")
		var focus := Vector3(0, 1.66, 0)
		for n in mroot.find_children("*", "Skeleton3D", true, false):
			var sk := n as Skeleton3D
			for b in sk.get_bone_count():
				if String(sk.get_bone_name(b)).to_lower() == "mixamorig_head":
					focus = (sk.global_transform * sk.get_bone_global_pose(b)).origin
					break
		# Keep the sequence's own viewing direction, just step in close.
		var shot_cam: Camera3D = null
		for n in _seq.find_children("*", "Camera3D", true, false):
			if (n as Camera3D).current:
				shot_cam = n
				break
		var dir := Vector3(0, 0, 1)
		if shot_cam != null:
			dir = (shot_cam.global_position - focus).normalized()
		var cam := Camera3D.new()
		_vp.add_child(cam)
		# The head BONE origin sits at the base of the skull, so aiming at it frames hair and forehead. Drop the
		# aim to the middle of the face and stand back far enough that the whole head fits.
		var aim := focus + Vector3(0.0, -0.075, 0.0)
		cam.global_position = aim + dir * 0.82
		cam.look_at(aim, Vector3.UP)
		cam.fov = 30.0
		cam.current = true
		var mo2: float = face.mouth_open() if face != null else -1.0
		var act: float = face.activity() if face != null else -1.0
		print("FCAP name=%s at=%.2f peak_open=%.3f mouth_open=%.3f activity=%.3f cam_dir=%s" % [
			OS.get_environment("SHOT_NAME"), at, best, mo2, act, str(dir)])
		_done = true
	elif _done and _f > 6:
		_vp.get_texture().get_image().save_png(OS.get_environment("SHOT_OUT"))
		quit()
		return true
	return false
