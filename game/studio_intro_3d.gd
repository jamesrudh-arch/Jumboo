extends Node3D

# Approved GLB geometry, shown as an isolated real-time 3D opening shot.
# The lighting/motion are an in-engine interpretation, not the offline render.
var camera: Camera3D
var studio_group: Node3D
var title_group: Node3D
var city_text: Node3D
var tagline: Node3D
var icon: Node3D
var key_light: OmniLight3D
var ident: AudioStreamPlayer
const BrandGeometry := preload("res://brand_geometry.gd")
# Orthographic frame width per phase (KEEP_WIDTH). Measured: the v2 lockup is
# 8.34 units wide, the studio mark 3.62 — each gets a margin rather than a crop.
var capture_clock := false
const STUDIO_FRAME_WIDTH := 4.6
const TITLE_FRAME_WIDTH := 9.4
var timer := 0.0
var phase := "studio"
var load_error := ""
var audio_path := ""

func _ready() -> void:
	var bg := MeshInstance3D.new()
	var plane := QuadMesh.new()
	plane.size = Vector2(40, 25)
	bg.mesh = plane
	bg.position = Vector3(0, 2.5, -3)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("10171d") # Approved Ink token.
	bg.material_override = material
	add_child(bg)
	studio_group = _load_model("res://assets/brand/dyoungs_studio_mark_3d.glb", "studio")
	if not studio_group:
		return
	studio_group.name = "ApprovedStudioMark"
	add_child(studio_group)
	title_group = _load_model("res://assets/brand/leverage_wordmark_v2_3d.glb", "wordmark")
	if not title_group:
		return
	title_group.name = "ApprovedLeverageWordmark"
	add_child(title_group)
	city_text = title_group.get_node_or_null("Cinder City")
	tagline = title_group.get_node_or_null("Tagline")
	icon = _load_model("res://assets/brand/leverage_icon_3d.glb", "icon")
	if not icon:
		return
	icon.name = "ApprovedFulcrumIcon"
	# The icon is separate from the wordmark and appears after the title. Its offset is set
	# against the v2 lockup's actual half-width, not the old asset's.
	icon.scale = Vector3.ONE * 0.19
	icon.position = Vector3(5.05, 0.62, 0)
	title_group.add_child(icon)
	title_group.hide()
	key_light = OmniLight3D.new()
	key_light.position = Vector3(-4, 5, 6)
	key_light.light_color = Color("d9e7ef")
	key_light.light_energy = 3.0
	key_light.omni_range = 24
	add_child(key_light)
	var rim := OmniLight3D.new()
	rim.position = Vector3(5, 4, 3)
	rim.light_color = Color("e0b77e") # Approved Amber token.
	rim.light_energy = 2.5
	rim.omni_range = 24
	add_child(rim)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# The approved lockup is 8.34 units wide and about one unit tall; the studio mark
	# is 3.62 wide and 4.70 tall. An orthographic camera that keeps *height* shows only
	# 3.8 units across a portrait phone, which cuts the wordmark to a fragment, so the
	# frame is kept by width and each phase sets the width it needs.
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = TITLE_FRAME_WIDTH
	add_child(camera)
	_update_camera()
	camera.make_current()
	ident = AudioStreamPlayer.new()
	audio_path = "res://assets/brand/dyoungs_studio_sting.wav"
	ident.stream = _load_audio(audio_path)
	ident.volume_db = -4.0
	add_child(ident)
	ident.play()

# Standard imported scenes are preferred. If the editor has not completed its
# import, parse the original binary glTF instead of failing at script preload.
## A model from the approved .glb when this build can read glTF, and from the cooked
## geometry of that same file when it cannot. The cooked route exists because the
## browser engine build has no glTF at all; without it the opening draws nothing.
func _load_model(path: String, cooked_name: String) -> Node3D:
	var loaded := BrandGeometry.load_any(path, cooked_name)
	var model = loaded[0]
	if model == null:
		load_error = loaded[1]
	return model

func _load_audio(path: String) -> AudioStream:
	if ResourceLoader.exists(path, "AudioStream"):
		var imported := load(path) as AudioStream
		if imported:
			return imported
	var audio := AudioStreamWAV.load_from_file(path)
	if not audio:
		push_warning("Could not load identity audio: " + path)
	return audio

func reveal_title() -> void:
	phase = "title"
	timer = 0.0
	studio_group.hide()
	title_group.show()
	# The approved v2 lockup is geometry only. Where the old asset carried lettering
	# children, this one carries the wordmark and nothing else, so any child that is not
	# present is skipped rather than treated as an error.
	if city_text: city_text.hide()
	if tagline: tagline.hide()
	if icon: icon.hide()
	audio_path = "res://assets/brand/leverage_title_sting.wav"
	ident.stream = _load_audio(audio_path)
	ident.play()
	_update_camera()

func _update_camera() -> void:
	var progress := smoothstep(0.0, 1.0, clampf(timer / 4.0, 0.0, 1.0))
	var angle := lerpf(0.34, 0.0, progress)
	# The studio mark is a tall portrait form; the title lockup is wide and shallow. They
	# cannot share a target height or a distance.
	var is_title := phase == "title"
	var target := Vector3(0, 2.85 if is_title else 2.45, 0)
	var dist := 26.0 if is_title else 18.0
	camera.size = TITLE_FRAME_WIDTH if is_title else STUDIO_FRAME_WIDTH
	camera.position = target + Vector3(dist * sin(angle), lerpf(0.8, 0.2, progress), dist * cos(angle))
	camera.look_at(to_global(target), Vector3.UP)

func _process(delta: float) -> void:
	# --capture-clock prints the engine's own notion of time, so a capture harness can
	# pair a frame with the moment it depicts instead of guessing from wall time.
	if capture_clock and phase != "idle" and int(timer * 10.0) != int((timer - delta) * 10.0):
		print("CLOCK ", phase, " ", "%.2f" % timer)
	if load_error != "" or not camera:
		return
	timer += delta
	_update_camera()
	key_light.position.x = lerpf(5.0, -4.0, clampf(timer / 4.0, 0.0, 1.0))
	if phase == "title":
		if timer >= 0.9 and city_text: city_text.show()
		if timer >= 1.7 and tagline: tagline.show()
		if timer >= 2.5: icon.show()
