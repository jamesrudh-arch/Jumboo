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
var capture_clock := false
# Orthographic frame width per phase (KEEP_WIDTH), in world units across the screen.
# These are fallbacks only: `_fit_frames()` measures both lockups from their own bounds
# and overwrites the measured values before the camera is built. The original constants
# were guessed, and a guess that is too tight puts the camera *inside* the mark, which
# is what "there is no DeYoung logo" looked like - one enormous letter filling the frame.
const STUDIO_FRAME_WIDTH := 11.0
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
	_grade_wordmark(title_group)
	# The studio mark needs the same treatment. Its raw materials are a near-black metal
	# (albedo ~0.14) lit by two lights, which on an Ink backdrop renders as an almost
	# invisible silhouette - the reason "there is no DeYoung logo" held even after the
	# framing was fixed. The approved D'Youngs cut is an Ink/Paper pair: a dark D with a
	# Paper interior and an Amber Y.
	_grade_wordmark(studio_group, true)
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
	# Measure first: the frame width has to exist before the camera is positioned, otherwise
	# the first frame is composed against a constant and only corrects itself later.
	_fit_frames()
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	# An orthographic camera that keeps *height* shows only a narrow band across a
	# landscape screen and cuts the wordmark to a fragment, so the frame is kept by
	# width and each phase uses the width measured for it in `_fit_frames()`.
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
## Measures each lockup and sets the orthographic frame width to fit it with a margin.
##
## The camera is orthographic and keeps its *width*, so the frame width is the number of
## world units visible across the screen. A mark that is 9 units wide needs a frame wider
## than 9, and the original constant of 4.6 put the camera inside the letters.
var STUDIO_FRAME_WIDTH_MEASURED := 11.0
var TITLE_FRAME_WIDTH_MEASURED := 9.4


func _fit_frames() -> void:
	var studio_box := _model_box(studio_group)
	var title_box := _model_box(title_group)
	# `Camera3D.size` with KEEP_WIDTH and an orthographic projection is the visible
	# *width* on a landscape viewport and the visible height on a portrait one. The scene is
	# landscape, so the fit has to allow for the aspect: a mark needs a frame whose width is
	# wider than it is and whose height covers its height too.
	var aspect := 16.0 / 9.0
	if get_viewport() != null:
		var vp := get_viewport().get_visible_rect().size
		if vp.y > 0.0:
			aspect = vp.x / vp.y
	if studio_box.size.x > 0.1:
		var by_width: float = studio_box.size.x * 1.25
		var by_height: float = studio_box.size.y * 1.5 * aspect
		STUDIO_FRAME_WIDTH_MEASURED = maxf(by_width, by_height)
	if title_box.size.x > 0.1:
		var tw: float = title_box.size.x * 1.12
		var th: float = title_box.size.y * 1.6 * aspect
		TITLE_FRAME_WIDTH_MEASURED = maxf(tw, th)


## The centre of a model's bounds, in its own parent space.
func _model_centre(root: Node3D) -> Vector3:
	var box := _model_box(root)
	return box.get_center()


func _model_box(root: Node3D) -> AABB:
	if root == null or not is_instance_valid(root):
		return AABB()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var found := false
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var xf: Transform3D = entry[1]
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			if mi.mesh:
				var aabb := mi.get_aabb()
				for corner in 8:
					var p := xf * aabb.get_endpoint(corner)
					lo = Vector3(minf(lo.x, p.x), minf(lo.y, p.y), minf(lo.z, p.z))
					hi = Vector3(maxf(hi.x, p.x), maxf(hi.y, p.y), maxf(hi.z, p.z))
					found = true
		for child in node.get_children():
			if child is Node3D:
				stack.append([child, xf * (child as Node3D).transform])
			else:
				stack.append([child, xf])
	if not found:
		return AABB()
	return AABB(lo, hi - lo)


## A model from the approved .glb when this build can read glTF, and from the cooked
## geometry of that same file when it cannot. The cooked route exists because the
## browser engine build has no glTF at all; without it the opening draws nothing.
func _load_model(path: String, cooked_name: String) -> Node3D:
	# A print either side, because this is where the real entry path stops: the browser
	# build has ClassDB.class_exists("GLTFDocument") true but no glTF module behind it, so
	# the glTF branch is taken and never returns. Without the two prints the whole boot is a
	# silent 40-second pause on a title card.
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
	# The target is the model's own centre, not a guessed height. The original constants
	# assumed the lockups sat at 2.45-2.85 on the Y axis; the D'Youngs mark is centred near
	# 1.0, so the camera aimed well above it and the top of a letter filled the frame.
	var centre := _model_centre(title_group if is_title else studio_group)
	var target := centre
	var dist := 26.0 if is_title else 18.0
	camera.size = TITLE_FRAME_WIDTH_MEASURED if is_title else STUDIO_FRAME_WIDTH_MEASURED
	# Near and far have to bracket the subject. An orthographic camera with the default
	# near plane at 0.05 is fine at 18 units; at 4 units it clips, which also produces the
	# "one giant letter" symptom from the other direction.
	camera.near = 0.5
	camera.far = 200.0
	camera.position = target + Vector3(dist * sin(angle), lerpf(0.8, 0.2, progress), dist * cos(angle))
	# `look_at` needs the node to be inside the tree; `_update_camera` is first called from
	# `_ready`, and the intro is built before it is added as a child. Thirty "Node not
	# inside tree" errors and a camera pointing at the origin is what that produced, and
	# the intro then never presented.
	if camera.is_inside_tree():
		camera.look_at(target, Vector3.UP)
	else:
		camera.look_at_from_position(camera.position, target, Vector3.UP)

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

## The approved lockup is polished metal — M_Steel at 0.9 metallic, M_Bronze at 0.17
## roughness; see `docs/previews/brand/leverage-wordmark-3200.png`. A 0.9-metallic
## surface takes nearly all its colour from what it reflects, and a title card on an Ink
## backdrop has nothing for it to reflect, so what shipped was a black wordmark with one
## stray highlight. A reflection sky was tried and gave four unreadable streaks; a
## runtime shader was tried and this build compiles no shader code at run time. So the
## approved look is baked into the geometry instead: a vertical steel gradient per
## element with a bright crown, vertex colours, an unshaded material. The `.glb` is not
## modified — the colours are written into an in-memory copy of each mesh at load.
func _grade_wordmark(root: Node3D, is_studio_mark := false) -> void:
	var steel := _vertex_colour_material()
	var bronze := _vertex_colour_material()
	for child in root.get_children():
		var mesh_node := child as MeshInstance3D
		if not mesh_node or not mesh_node.mesh:
			continue
		if not mesh_node.mesh is ArrayMesh:
			continue
		# The approved cut is polished steel with a bronze V and its fulcrum; the strap
		# under it is the "CINDER CITY" line, in cool silver. L2 is the V — the same
		# node that is "Letter 3 V part 1" in the icon build.
		var name := String(mesh_node.name)
		var top := Color("d9e4ea")
		var foot := Color("6f7d86")
		var is_bronze := name.begins_with("Fulcrum") or name.begins_with("L2")
		if is_bronze:
			top = Color("f6cf9a")
			foot = Color("a55f24")
		if is_studio_mark:
			# "D" is the outer frame (surface 0), "Y" the core (surface 1), and the
			# "Studio name" typography is the small D'YOUNGS GAMES line underneath.
			# The cooked loader replaces every space in a surface name with an underscore,
			# so "DY | Y core_1" arrives as "DY_|_Y_core_1". Undo that before matching,
			# rather than trying to guess the underscore form of each name.
			var plain := name.replace("_", " ")
			if plain.contains("| D"):
				top = Color("f0ede5")
				foot = Color("b9bfc2")
			elif plain.contains("| Y"):
				top = Color("f6cf9a")
				foot = Color("b57a34")
			elif plain.contains("Studio"):
				top = Color("e5e3db")
				foot = Color("97a0a3")
			else:
				top = Color("f0ede5")
				foot = Color("a8b0b3")
			is_bronze = false
		var baked := _bake_vertical_gradient(mesh_node.mesh as ArrayMesh, top, foot)
		if baked == null:
			continue
		var material := bronze if is_bronze else steel
		# `material_override` on the instance, not a surface material and not a surface
		# override: on this build the first two were silently ignored for these nodes (a
		# magenta surface material changed nothing on screen, while hiding the node
		# blanked its letter — which is how the difference was pinned down). The
		# backdrop quad already proves `material_override` is the path that renders.
		mesh_node.mesh = baked
		mesh_node.material_override = material


func _vertex_colour_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	# Unshaded: the gradient is the whole look, and it must not double-apply lighting on
	# a surface whose real material is a mirror.
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_BACK
	return material


## Writes a vertical ramp into the mesh's vertex colours, normalised to that element's
## own bounding box so a stubby "CINDER CITY" glyph and a full-height letter both read.
func _bake_vertical_gradient(source: ArrayMesh, top: Color, foot: Color) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	if arrays.is_empty():
		return null
	var vertices = arrays[Mesh.ARRAY_VERTEX]
	if vertices == null or vertices.is_empty():
		return null
	var lo: float = INF
	var hi: float = -INF
	for v in vertices:
		lo = minf(lo, v.y)
		hi = maxf(hi, v.y)
	var span: float = maxf(hi - lo, 0.0001)
	var colours := PackedColorArray()
	colours.resize(vertices.size())
	for i in vertices.size():
		var band: float = clampf((vertices[i].y - lo) / span, 0.0, 1.0)
		var base: Color = foot.lerp(top, smoothstep(0.0, 1.0, band))
		# A specular crown across the upper third: what makes it read as metal.
		var crown: float = smoothstep(0.66, 0.97, band) * 0.35
		colours[i] = Color(minf(base.r + crown, 1.0), minf(base.g + crown, 1.0), minf(base.b + crown, 1.0), 1.0)
	arrays[Mesh.ARRAY_COLOR] = colours
	var baked := ArrayMesh.new()
	baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return baked
