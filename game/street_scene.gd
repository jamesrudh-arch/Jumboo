extends Node3D

## The street, playable: M01's block, with Marcus in it.
##
## This is the scene the opening hands off to. It assembles:
##   · the city ground and the authored block the shop sits on
##   · Marcus, as a realistic scanned body with retargeted clips
##   · the collector pressure, arriving in waves
##   · the HUD and the touch controls, which are the only interface on a phone
##
## Canon boundary: M01's own mission scripting (the call, Sade, the lane) is a
## separate layer. This scene is the *place* and the *fight*, so the mission layer
## can be built on top of a street that already works.

const Plan = preload("res://city/city_plan.gd")
const StreetBuilder = preload("res://city/street_builder.gd")
const Player = preload("res://player.gd")
const Pressure = preload("res://combat/street_pressure.gd")
const Hud = preload("res://ui/hud.gd")
const TouchControls = preload("res://ui/touch_controls.gd")

## A Hearthline plot: residential, low, warm sodium light, Marcus's own street.
const PLAY_ORIGIN := Vector2(0.0, -140.0)

var world: WorldEnvironment = null
var sun: DirectionalLight3D = null
var street: Node3D = null
var player: Node3D = null
var pressure: Node3D = null
var hud: CanvasLayer = null
var touch: CanvasLayer = null

## Capture harness hook: when a screenshot tool stages `res://.capture`, the street
## prints its own clock so a frame and the moment it shows can be paired. Off in
## play.
var capture_clock := false
var _clock := 0.0
var stars: MultiMeshInstance3D = null
var doors: Node3D = null
var sky_material: ProceduralSkyMaterial = null
var wildlife: Node3D = null
var crowd: Node3D = null
var mission = null
var _ambience := false
var _bird_clock := 3.0
var phone_speaker := ""
var phone_text := ""
var phone_until := 0.0
var moon: MeshInstance3D = null
var _sky_bucket := -1
var sky_dome: MeshInstance3D = null
var clouds: Node3D = null

var env: Environment = null
var _blip_tick := 0
## Where the first mission points. The shop is the north end of Hearthline; the marker
## exists so the player has somewhere to go, not merely somewhere to stand.
const OBJECTIVE_AT := Vector3(6.0, 0.0, -74.0)
var _probed := false


func _ready() -> void:
	capture_clock = FileAccess.file_exists("res://.capture")
	_build_environment()
	_build_city()
	_carve_lane()
	_spawn_player()
	_spawn_driveable_car()
	# After the player, because the crowd culls against the camera.
	_build_crowd()
	_start_pressure()
	_start_mission()
	_start_ambience()
	_build_ui()
	_checkpoint()
	# `--overview` parks a camera above the play area and makes it current, so the city can
	# be looked at as a plan rather than inferred from a shoulder-height view with a wall in
	# it. Diagnostics only; nothing in play reads it.
	if OS.get_cmdline_args().has("--overview"):
		_build_overview_camera()
	# Startup cost, printed once. The street takes minutes to build under a software
	# rasteriser, and without a number there is no way to tell a slow build from a ceiling
	# being hit - both look like a game that never draws.
	print("STREET built in %d ms" % Time.get_ticks_msec())


## The checkpoint beat.
##
## The opening ends inside the warehouse; this is the moment the game hands over. The
## player is told where they are and what they are doing, and is then in control - no
## cutscene, no fade, and no silent drop into a road. A checkpoint that re-states the
## mission is also the cheapest tutorial a game can have, which is why it is here and
## not in a menu.
func _checkpoint() -> void:
	if hud == null:
		return
	hud.show_banner("CHECKPOINT · HEARTHLINE", "walk out and reach the shop")
	hud.set_objective("REACH THE SHOP", "Sign of the V · north end", OBJECTIVE_AT)
	# A beat of grace before the block decides the player is a problem, so the banner can
	# be read. The waves were starting before the player had a chance to look around.
	player.control_enabled = true


## A high three-quarter view of the play area, for judging layout and lighting.
func _build_overview_camera() -> void:
	var eye := Camera3D.new()
	eye.name = "OverviewCamera"
	eye.fov = 62.0
	eye.near = 0.5
	eye.far = 900.0
	eye.position = Vector3(74.0, 58.0, -30.0)
	add_child(eye)
	eye.look_at(Vector3(0.0, 2.0, -112.0), Vector3.UP)
	eye.make_current()
	if player != null and player.camera != null:
		player.camera.current = false


func _build_environment() -> void:
	world = WorldEnvironment.new()
	env = Environment.new()
	# Night: a city does not get its light from the sky. The lamps do the work and
	# the sky is a low, cold fill so shadows are not black.
	# A real sky rather than a flat clear colour. At night the gradient does the work
	# colour cannot: dark overhead, a warm sodium haze at the horizon where the city's
	# own light bounces, and enough variation that the skyline is not a cut-out against
	# a single value.
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("0a1018")
	sky_mat.sky_horizon_color = Color("28323e")
	sky_mat.sky_curve = 0.22
	sky_mat.ground_bottom_color = Color("080c10")
	sky_mat.ground_horizon_color = Color("1a222b")
	sky.sky_material = sky_mat
	sky_material = sky_mat
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.15
	sky_mat.sky_energy_multiplier = 0.9
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky

	# The moon. Not a light - a disc on the sky, because the light already comes from the
	# sun and a second directional at 0.3 would flatten the street's own lamps.
	moon = MeshInstance3D.new()
	moon.name = "Moon"
	var disc := SphereMesh.new()
	disc.radius = 26.0
	disc.height = 52.0
	disc.radial_segments = 24
	disc.rings = 12
	moon.mesh = disc
	var moon_mat := StandardMaterial3D.new()
	moon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon_mat.albedo_color = Color("dfe8f2")
	moon_mat.emission_enabled = true
	moon_mat.emission = Color("cddcef")
	moon_mat.emission_energy_multiplier = 1.4
	moon.material_override = moon_mat
	# High and to the north-west, well outside the play area and inside the far clip.
	moon.position = Vector3(-180.0, 190.0, 260.0)
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)

	_build_stars()
	_build_sky_dome()
	_build_clouds()
	_build_wildlife()
	_build_obstacles()
	_build_doors()
	_build_destination()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("243445")
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.12
	env.fog_enabled = true
	env.fog_light_color = Color("16202a")
	env.fog_density = 0.006
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.02
	world.environment = env
	add_child(world)

	sun = DirectionalLight3D.new()
	sun.name = "MoonFill"
	sun.light_color = Color("9fb6cc")
	sun.light_energy = 0.30
	sun.rotation = Vector3(deg_to_rad(-38.0), deg_to_rad(36.0), 0.0)
	sun.shadow_enabled = false
	add_child(sun)

	# Lamps are laid out per district, on a spacing that suits a 180 m block - so the
	# ground the player actually stands on can be a lamp-free hole, and the street reads
	# as unlit geometry. Two sodium keys over the spawn do the work: one behind the
	# camera as a rim, one to the side throwing the pool the scene is played in.
	var key := OmniLight3D.new()
	key.name = "SpawnKey"
	key.light_color = Color("E0B77E")
	key.light_energy = 9.0
	key.omni_range = 26.0
	key.omni_attenuation = 1.2
	key.position = Vector3(1.5, 6.6, -117.0)
	add_child(key)

	var rim := OmniLight3D.new()
	rim.name = "SpawnRim"
	rim.light_color = Color("8EBAB6")
	rim.light_energy = 3.2
	rim.omni_range = 22.0
	rim.position = Vector3(11.0, 4.2, -126.0)
	add_child(rim)


## Stars, as points on a sphere. A city sky with no stars reads as a painted backdrop;
## the haze does most of the work, but the bright ones come through and that is what makes
## the sky have depth.
## Stars: 220 small quads on a sphere around the world, re-oriented towards the camera each
## frame. A city sky with no stars reads as a painted backdrop; the haze does most of the
## work, and the bright ones coming through is what gives the sky depth.
func _build_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4471
	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.albedo_color = Color(0.90, 0.94, 1.0)
	star_mat.emission_enabled = true
	star_mat.emission = Color(0.82, 0.88, 1.0)
	star_mat.emission_energy_multiplier = 1.6
	star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# A sprite, not a bare quad. 220 unshaded quads of 2.6 m at 600 m are opaque grey
	# squares: before the stars fade out at dawn, the sky fills with hard-edged slabs, which
	# is exactly what they looked like in a capture of the street. A star needs a soft round
	# core, so the falloff is generated.
	star_mat.albedo_texture = _sky_sprite(0.30)
	star_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	star_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	stars = MultiMeshInstance3D.new()
	stars.name = "Stars"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = 220
	for i in mm.instance_count:
		var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.16, 1.0), rng.randf_range(-1.0, 1.0))
		if dir.length() < 0.15:
			dir = Vector3(0.0, 1.0, 0.0)
		var at := dir.normalized() * 600.0
		var scale: float = rng.randf_range(0.5, 1.6)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * scale), at))
	stars.multimesh = mm
	stars.material_override = star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Behind everything and unlit; the sky shader draws the gradient under it.
	add_child(stars)


## Stars must face the camera or they vanish edge-on as the view turns.
func _turn_stars() -> void:
	if stars == null or player == null or player.camera == null:
		return
	var mm: MultiMesh = stars.multimesh
	if mm == null:
		return
	var cam: Vector3 = player.camera.global_position
	for i in mm.instance_count:
		var xf: Transform3D = mm.get_instance_transform(i)
		var at: Vector3 = xf.origin
		var up := Vector3.UP
		var forward: Vector3 = at - cam
		if forward.length() < 0.01:
			continue
		var right: Vector3 = up.cross(forward).normalized()
		var real_up: Vector3 = forward.normalized().cross(right).normalized()
		var scale: float = xf.basis.get_scale().x
		mm.set_instance_transform(i, Transform3D(Basis(right * scale, real_up * scale, forward.normalized() * scale), at))


## Proves the walls are solid: walk the player straight at the nearest building face and
## report how far they got. Capture builds only.
var _probe_done := false
func _collision_probe() -> void:
	if _probe_done or not capture_clock or player == null or _clock < 6.0:
		return
	_probe_done = true
	# Take the three buildings nearest the spawn and walk at them twice: once into the
	# wall beside the entrance, once into the doorway. The wall must stop Marcus, the door
	# must let him through to the core behind it. Anything else is the walking-through-
	# walls fault again.
	var candidates: Array = []
	for node in get_tree().get_nodes_in_group("__never__"):
		pass
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is StaticBody3D and n.name == "Body":
			var d: float = n.global_position.distance_to(Vector3(6.0, 0.0, -120.0))
			candidates.append([d, n])
		for c in n.get_children():
			stack.append(c)
	candidates.sort_custom(func(a, b): return a[0] < b[0])
	var report: Array = []
	for idx in mini(3, candidates.size()):
		var building: StaticBody3D = candidates[idx][1]
		var xf: Transform3D = building.global_transform
		for lane in ["wall", "door"]:
			# 2.2 m off the door centre puts the walk in solid wall.
			var lateral := 0.0 if lane == "door" else 2.2
			var from: Vector3 = xf * Vector3(lateral, 0.0, 6.0)
			player.global_position = from
			player.velocity = Vector3.ZERO
			var steps := 0
			var travelled := 0.0
			var hit := "none"
			while steps < 200:
				steps += 1
				player.velocity = (xf * Vector3(lateral, 0.0, -6.0)) - from
				player.velocity = player.velocity.normalized() * 5.0
				player.move_and_slide()
				travelled = player.global_position.distance_to(from)
				if player.get_slide_collision_count() > 0:
					hit = str(player.get_slide_collision(0).get_collider().name)
					break
				if travelled > 7.0:
					break
			report.append("b%d/%s %.2fm %s" % [idx, lane, travelled, hit])
	print("COLLIDE " + " | ".join(report))
	player.global_position = Vector3(6.0, 0.0, -120.0)


## The visible sky: a dome of vertex-coloured latitude bands, far enough out to sit behind
## every building and inside the camera's 400 m far clip. Rebuilt only when the hour moves,
## so a full day costs a handful of small mesh rebuilds rather than one per frame.
const DOME_RADIUS := 360.0
const DOME_BANDS := 12

func _build_sky_dome() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dome := MeshInstance3D.new()
	dome.name = "SkyDome"
	dome.material_override = mat
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	sky_dome = dome
	_recolour_dome(Color(0.039, 0.063, 0.094), Color(0.157, 0.196, 0.243))


## Cloud layer: soft, layered quads high above the city, drifting slowly and lit by the
## same colours as the sky. A clear gradient is what a render of a sky looks like; a sky with
## cloud in it is what a sky looks like.
## Cloud layer.
##
## These were quads with an alpha value and a comment claiming a radial fade, but no texture
## was ever assigned - so each one drew as a hard-edged translucent polygon, and from the
## street they read as grey slabs floating in the sky. A cloud sprite needs a soft falloff,
## so the falloff is generated here: a small radial-gradient image built at startup, then a
## chain of overlapping puffs per cloud, which is how a cumulus is shaped - a flat base and a
## swelling top, not one flat card.
func _build_clouds() -> void:
	var root := Node3D.new()
	root.name = "Clouds"
	add_child(root)
	clouds = root
	var sprite := _cloud_texture()
	var rng := RandomNumberGenerator.new()
	rng.seed = 771
	for c in 14:
		var centre := Vector3.ZERO
		var angle := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(150.0, 330.0)
		var base_height := rng.randf_range(88.0, 150.0)
		centre = Vector3(cos(angle) * dist, base_height, sin(angle) * dist)
		var spread := rng.randf_range(26.0, 60.0)
		# A cloud is a cluster of puffs: a wide flat base and a narrower, higher crown.
		var puffs := 7 + rng.randi_range(0, 4)
		for p in puffs:
			var t := float(p) / float(puffs - 1)
			var local := Vector3(rng.randf_range(-spread, spread), 0.0, rng.randf_range(-spread * 0.5, spread * 0.5))
			# Rises towards the middle of the cluster, so the top rounds off.
			local.y = spread * 0.30 * sin(t * PI) + rng.randf_range(-6.0, 12.0)
			var quad := QuadMesh.new()
			var size := rng.randf_range(70.0, 150.0)
			quad.size = Vector2(size, size * rng.randf_range(0.42, 0.62))
			var puff := MeshInstance3D.new()
			puff.mesh = quad
			puff.position = centre + local
			puff.look_at_from_position(puff.position, Vector3(0.0, centre.y * 0.7, 0.0), Vector3.UP)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			# Alpha comes from the texture, so the sprite can fade. Without this flag the
			# albedo texture's alpha is multiplied in but the vertex alpha is ignored, and
			# with `TRANSFORM` off a billboard would fight `look_at_from_position`.
			m.albedo_texture = sprite
			m.albedo_color = Color(1.0, 1.0, 1.0, rng.randf_range(0.35, 0.62))
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			m.no_depth_test = false
			puff.material_override = m
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(puff)


## A soft round sprite for a cloud: a wide, gentle falloff.
func _cloud_texture() -> ImageTexture:
	return _sky_sprite(1.25)


## A radial-gradient alpha sprite, generated once. 96 px is enough: it is never seen close.
##
## `power` shapes the falloff: low values give a wide soft blob (a cloud), high values give a
## tight bright core with a faint halo (a star).
func _sky_sprite(power: float) -> ImageTexture:
	var size := 96
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var u := (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(size) * 2.0 - 1.0
			# Slightly wider than tall, and a soft shoulder rather than a linear ramp, so
			# the edge of the puff disappears instead of stepping.
			var d := sqrt(u * u + v * v * 1.35)
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a = pow(a, power)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _recolour_dome(top: Color, horizon: Color) -> void:
	if sky_dome == null:
		return
	var verts := PackedVector3Array()
	var colours := PackedColorArray()
	var ground: Color = top.darkened(0.55)
	for band in DOME_BANDS:
		var t0: float = float(band) / float(DOME_BANDS)
		var t1: float = float(band + 1) / float(DOME_BANDS)
		# Elevation from above the camera's head down to below the horizon.
		var e0: float = lerpf(1.35, -0.5, t0)
		var e1: float = lerpf(1.35, -0.5, t1)
		var k0: float = pow(clampf(t0, 0.0, 1.0), 2.2)
		var k1: float = pow(clampf(t1, 0.0, 1.0), 2.2)
		var c0: Color = top.lerp(horizon, k0) if t0 < 0.9 else horizon.lerp(ground, clampf((t0 - 0.9) / 0.1, 0.0, 1.0))
		var c1: Color = top.lerp(horizon, k1) if t1 < 0.9 else horizon.lerp(ground, clampf((t1 - 0.9) / 0.1, 0.0, 1.0))
		var segments := 18
		for i in segments:
			var a0: float = TAU * float(i) / float(segments)
			var a1: float = TAU * float(i + 1) / float(segments)
			var p00 := Vector3(cos(a0) * cos(e0), sin(e0), sin(a0) * cos(e0)) * DOME_RADIUS
			var p01 := Vector3(cos(a1) * cos(e0), sin(e0), sin(a1) * cos(e0)) * DOME_RADIUS
			var p10 := Vector3(cos(a0) * cos(e1), sin(e1), sin(a0) * cos(e1)) * DOME_RADIUS
			var p11 := Vector3(cos(a1) * cos(e1), sin(e1), sin(a1) * cos(e1)) * DOME_RADIUS
			verts.append_array([p00, p01, p11, p00, p11, p10])
			colours.append_array([c0, c0, c1, c0, c1, c1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colours
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	sky_dome.mesh = mesh


## Marcus is going somewhere. A pool of light and a shaft of it coming down on the shop
## door he has been sent to, so the answer to "where am I going" is visible from thirty
## metres away and not just an arrow on the minimap.
## The clock. A full day runs in DAY_LENGTH seconds, starting just before first light, so
## a player who stands still for a minute watches the sky come up. Everything that depends
## on the hour hangs off this one value: sky colours, sun or moon light, and whether the
## street can be seen at all.
# Start in the working day, not at midnight. A playtest that opens at 00:40 shows the
# player a dark street and nothing else, and the first thing they said was that the city
# looked like a 1990s game - which is what any city looks like with no daylight on it.
# 08:10 gives a bright morning, long shadows, and visible colour on the walls.
const DAY_START_HOUR := 8.2
const DAY_LENGTH := 300.0
const SUNRISE_HOUR := 6.0
const SUNSET_HOUR := 18.6
var hour := DAY_START_HOUR

func _advance_clock(dt: float) -> void:
	hour = fmod(hour + dt * 24.0 / DAY_LENGTH, 24.0)
	# Height of the sun: -1 at midnight, +1 at noon.
	var t: float = (hour - SUNRISE_HOUR) / (SUNSET_HOUR - SUNRISE_HOUR)
	var height: float = sin(t * PI) if t > 0.0 and t < 1.0 else -clampf(absf(t - 0.5) * 2.0 - 0.0, 0.05, 1.0)
	if sky_material != null:
		# Four keys: night, first light, day, last light. Blended by sun height, with the
		# warm horizon colours only present while the sun is near it - that is what makes
		# a sunrise read as a sunrise rather than as a brighter night.
		var night_top := Color(0.039, 0.063, 0.094)
		var night_hor := Color(0.157, 0.196, 0.243)
		var dawn_top := Color(0.129, 0.165, 0.243)
		var dawn_hor := Color(0.780, 0.478, 0.310)
		var day_top := Color(0.243, 0.435, 0.694)
		var day_hor := Color(0.686, 0.784, 0.859)
		var top: Color
		var hor: Color
		if height < 0.0:
			var k: float = clampf((height + 0.45) / 0.45, 0.0, 1.0)
			top = night_top.lerp(dawn_top, k)
			hor = night_hor.lerp(dawn_hor, k * k)
		else:
			var k: float = clampf(height / 0.55, 0.0, 1.0)
			top = dawn_top.lerp(day_top, k)
			hor = dawn_hor.lerp(day_hor, k)
		sky_material.sky_top_color = top
		sky_material.sky_horizon_color = hor
		sky_material.ground_horizon_color = hor.darkened(0.55)
		sky_material.ground_bottom_color = top.darkened(0.6)
		sky_material.sky_energy_multiplier = lerpf(0.9, 1.35, clampf(height, 0.0, 1.0))
		# The Sky resource keeps drawing whatever colours it was generated with in this
		# build, so recolouring its material leaves midnight overhead at noon. The visible
		# sky is therefore a vertex-coloured dome whose bands are rebuilt when the hour
		# moves; the Environment's Sky stays behind it as the ambient/radiance source.
		var bucket := int(hour * 6.0)
		if bucket != _sky_bucket:
			_sky_bucket = bucket
			_recolour_dome(top, hor)
	if env != null:
		# Ambient and fog follow the clock. They were set once at build to a night value and
		# never touched, so even at 08:00 the street was lit as though it were 00:40: every
		# wall the same cold grey, which is most of why it read as a 90s render.
		var day_f: float = clampf(height, 0.0, 1.0)
		# Ambient does the shadow fill, not the lighting. Turned up to 1.15 it washed every
		# wall to white and the whole street read as a blown-out stock photo. Daylight is
		# the sun's job; ambient only stops the shadows going black.
		#
		# The relationship was the wrong way round, though: at noon the ambient *dropped*
		# while the sun went to full, so lit walls went to cream and shadowed walls to near
		# black in the same frame. A morning street is the opposite - the sun is hard, and
		# the skylight filling the shadows is at its strongest, because the sky is the
		# biggest light in the world and it is brightest at midday. Skylight also carries
		# the sky's blue, which is why shadows outdoors are blue and not grey.
		env.ambient_light_color = Color(0.13, 0.19, 0.27).lerp(Color(0.50, 0.58, 0.70), day_f)
		# Sun plus sky must not add up to more than about 1.3, or a mid-grey concrete slab
		# (albedo 0.43) comes back out at 220/255 and the yards read as white paper. That
		# arithmetic is the reason the lot mid-left of the spawn looked untextured.
		env.ambient_light_energy = lerpf(0.70, 0.52, day_f)
		env.fog_light_color = Color(0.09, 0.13, 0.17).lerp(Color(0.55, 0.60, 0.66), day_f)
		# Daytime air is much clearer than night air: fog that hides the skyline at night
		# turns a morning street into soup.
		env.fog_density = lerpf(0.006, 0.0016, day_f)
		env.tonemap_exposure = lerpf(1.05, 0.92, day_f)
		env.glow_intensity = lerpf(0.55, 0.22, day_f)
	if sun != null:
		# One directional for both: the moon is a weak cold fill, the sun is a hard warm
		# key. Between them the street goes from lamps-only to daylight.
		var day_amount: float = clampf(height, 0.0, 1.0)
		var dusk_amount: float = clampf(1.0 - absf(height) * 4.0, 0.0, 1.0)
		# 1.25 clipped every sunlit surface to white; the pair here keeps brick reading as
		# brick and concrete as concrete instead of as paper.
		sun.light_energy = lerpf(0.30, 0.80, day_amount)
		sun.light_color = Color(0.62, 0.71, 0.80).lerp(Color(1.0, 0.94, 0.84), day_amount)
		sun.light_color = sun.light_color.lerp(Color(1.0, 0.72, 0.52), dusk_amount * 0.7 * day_amount)
		sun.rotation = Vector3(deg_to_rad(-9.0 - 46.0 * clampf(height, -1.0, 1.0)),
			deg_to_rad(36.0 + 40.0 * day_amount), 0.0)
		sun.shadow_enabled = height > 0.02
		# Long morning shadows are what make a street read as three-dimensional. Off at
		# night (nothing casts anything useful) and soft in the middle of the day.
		if sun.shadow_enabled:
			# Two hard-edged wedges cut across the road: the shadow map's coverage ended
			# inside the visible street, so whatever stood beyond it cast nothing, and the
			# boundary was a straight black line on the tarmac. Widen the coverage to the
			# whole visible block and let the cascade split do the work, then blur it, because
			# a 09:00 sun does not have a razor edge.
			sun.shadow_blur = 2.6
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.08
			sun.directional_shadow_split_2 = 0.24
			sun.directional_shadow_split_3 = 0.55
			sun.directional_shadow_max_distance = 160.0
			sun.shadow_bias = 0.06
			sun.shadow_normal_bias = 1.4
	if stars != null:
		# Stars fade as the sky brightens, which is the detail that sells a real dawn.
		stars.visible = height < 0.16
	if street != null and street.materials.has("glass_lit"):
		# Interior light has to go out in daylight. These are emissive materials, and an
		# emissive window glows through a lit wall - at 08:00 the whole city read as if the
		# night lighting had simply been left switched on.
		var day_f: float = clampf(height, 0.0, 1.0)
		var warm := street.materials["glass_lit"] as StandardMaterial3D
		if warm != null:
			warm.emission_energy_multiplier = lerpf(0.85, 0.06, day_f)
		if street.materials.has("glass_cool"):
			var cool := street.materials["glass_cool"] as StandardMaterial3D
			if cool != null:
				cool.emission_energy_multiplier = lerpf(0.6, 0.04, day_f)
		if street.materials.has("sign"):
			var sign_mat := street.materials["sign"] as StandardMaterial3D
			if sign_mat != null:
				sign_mat.emission_energy_multiplier = lerpf(0.9, 0.25, day_f)
	if clouds != null:
		# Tint the cloud with the sky and drift it. At night there is no cloud to see past
		# the city's own light, so the layer fades out rather than sitting there as grey
		# rectangles on a dark sky.
		var day_f: float = clampf(height, 0.0, 1.0)
		clouds.position.x = fmod(clouds.position.x + 0.35 * (1.0 + day_f), 400.0)
		clouds.visible = day_f > 0.04
		if clouds.visible:
			var lit: Color = Color(0.20, 0.24, 0.30).lerp(Color(1.0, 0.99, 0.97), clampf(day_f * 2.0, 0.0, 1.0))
			# A touch of the horizon's warmth at dawn and dusk, which is what makes a
			# sunrise visible in the cloud rather than only in the sky behind it.
			var dusk: float = clampf(1.0 - absf(height) * 4.0, 0.0, 1.0)
			lit = lit.lerp(Color(0.95, 0.66, 0.52), dusk * 0.55)
			for puff in clouds.get_children():
				if puff is MeshInstance3D:
					var mi := puff as MeshInstance3D
					if mi.material_override is StandardMaterial3D:
						var m := mi.material_override as StandardMaterial3D
						m.albedo_color = Color(lit.r, lit.g, lit.b, m.albedo_color.a)
	if moon != null:
		moon.visible = height < 0.10
	if wildlife != null and wildlife.has_method("set_night"):
		wildlife.set_night(height < 0.12)


func _build_destination() -> void:
	var beacon := Node3D.new()
	beacon.name = "Destination"
	beacon.position = OBJECTIVE_AT
	add_child(beacon)
	# Threshold light on the ground: a ring you can see before you can see the sign.
	var ring := MeshInstance3D.new()
	var ring_mesh := CylinderMesh.new()
	ring_mesh.top_radius = 1.9
	ring_mesh.bottom_radius = 1.9
	ring_mesh.height = 0.03
	ring.mesh = ring_mesh
	ring.position.y = 0.06
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color("e0b77e")
	ring_mat.emission_enabled = true
	ring_mat.emission = Color("e0b77e")
	ring_mat.emission_energy_multiplier = 2.0
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color.a = 0.55
	ring.material_override = ring_mat
	beacon.add_child(ring)
	# A soft shaft of light rising from it, so it reads from the far end of the street.
	var shaft := MeshInstance3D.new()
	var shaft_mesh := CylinderMesh.new()
	shaft_mesh.top_radius = 1.2
	shaft_mesh.bottom_radius = 1.9
	shaft_mesh.height = 7.0
	shaft.mesh = shaft_mesh
	shaft.position.y = 3.5
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft_mat.albedo_color = Color(0.88, 0.72, 0.49, 0.10)
	shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shaft_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shaft.material_override = shaft_mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(shaft)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("e8c496")
	lamp.light_energy = 2.6
	lamp.omni_range = 9.0
	lamp.position.y = 2.6
	beacon.add_child(lamp)


## Doors: collected from the facades once they exist, then opened by proximity.
func _build_doors() -> void:
	doors = preload("res://city/doors.gd").new()
	doors.name = "Doors"
	add_child(doors)
	doors.bind_player(player)
	doors.collect()


## Every button, hit-tested for real: a touch event is pushed through the input pipeline at
## the centre of the control's rect, and we read the state the button is supposed to drive.
## Calling the handler directly would prove nothing - the faults were a panel swallowing
## the event, a control placed off-screen, and a handler that did not exist.
##
## `button_down` fires on the press and `pressed` fires on the release, so the probe samples
## twice: after the down (hold buttons) and after the up (tap buttons).
var _buttons_probed := false
var _reload_seen := false
## Walks the player toward the current objective, for captures only.
##
## A mission that cannot be completed in a run cannot be verified, and every step of Rent Day
## is a travel step until the fight. This drives the same `set_touch_move` the thumbstick
## drives, so what it proves about the mission is real even though the walking is scripted.
func _autowalk() -> void:
	var goal: Dictionary = mission.current_objective()
	if goal.is_empty() or player == null:
		return
	var at: Vector3 = goal.get("at", Vector3.ZERO)
	var to := Vector2(at.x - player.global_position.x, at.z - player.global_position.z)
	if to.length() < 2.0:
		player.set_touch_move(Vector2.ZERO)
		return
	var dir := to.normalized()
	# A world direction has to go through the inverse of the camera basis to become a stick
	# reading, because the player maps `(stick.x, 0, stick.y)` through `Basis(UP, camera_yaw)`.
	# Getting the sign of that last component wrong walked Marcus directly away from the
	# objective, into the roadworks barrier 20 m behind him, and looked exactly like a wall.
	var basis := Basis(Vector3.UP, _last_camera_yaw())
	var local := basis.inverse() * Vector3(dir.x, 0.0, dir.y)
	player.set_touch_move(Vector2(local.x, local.z) * 0.95)


## The first body in front of the player that they cannot pass, and what it is.
##
## Written because "the player stops at z = -94.6" is a symptom, not a diagnosis, and three
## guesses at the cause were wrong. This asks the physics server directly.
func _blocker_probe() -> void:
	if int(_clock * 10.0) % 20 != 0:
		return
	if player == null:
		return
	var from: Vector3 = player.global_position + Vector3(0.0, 1.0, 0.0)
	var to: Vector3 = from + Vector3(0.0, 0.0, -3.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		print("BLOCKER none ahead")
		return
	var obj = hit.get("collider")
	print("BLOCKER %s at %s" % [
		obj.name if obj is Node else "?",
		str((hit.get("position") as Vector3).snapped(Vector3.ONE * 0.1))])


func _last_camera_yaw() -> float:
	if player == null:
		return 0.0
	return float(player.get("camera_yaw"))


## Mission state, on the same cadence as the clock line, so the loop can be read out of a
## run rather than inferred from a screenshot.
func _mission_probe() -> void:
	if int(_clock * 10.0) % 10 != 0:
		return
	if mission == null:
		print("MISSION none")
		return
	var step: Dictionary = mission.current_step()
	var goal: Dictionary = mission.current_objective()
	print("MISSION step=%d kind=%s t=%.1f hostiles=%d live=%s goal=%s ppos=%s" % [
		mission.step_index,
		String(step.get("kind", "done")),
		mission.step_elapsed,
		pressure.live.size() if pressure != null else 0,
		str(goal.get("title", "-")),
		str(goal.get("at", "-")),
		str(player.global_position.snapped(Vector3.ONE * 0.1)) if player else "-"])


func _button_probe() -> void:
	if _buttons_probed or touch == null:
		return
	_buttons_probed = true
	var results: Array = []
	var pairs := [
		["fire", touch.fire_button],
		["melee", touch.melee_button],
		["reload", touch.reload_button],
		["crouch", touch.crouch_button],
		["swap", touch.swap_button],
	]
	for pair in pairs:
		var label: String = pair[0]
		var btn: Control = pair[1]
		if btn == null or not is_instance_valid(btn):
			results.append("%s=MISSING" % label)
			continue
		var rect: Rect2 = btn.get_global_rect()
		var at: Vector2 = rect.get_center()
		var press := InputEventScreenTouch.new()
		press.index = 0
		press.pressed = true
		press.position = at
		Input.parse_input_event(press)
		await get_tree().process_frame
		await get_tree().process_frame
		var held := ""
		if label == "fire" or label == "melee":
			held = "down:%s" % str(player._fire_held)
		var release := InputEventScreenTouch.new()
		release.index = 0
		release.pressed = false
		release.position = at
		Input.parse_input_event(release)
		await get_tree().process_frame
		await get_tree().process_frame
		var after := ""
		if label in ["crouch", "reload", "swap"]:
			after = "crouch=%s" % str(player.crouching)
		elif label == "reload":
			after = "loadout=%s" % String(player.resolver.loadout.current)
		elif label == "swap":
			after = "loadout=%s" % String(player.resolver.loadout.current)
		elif label == "melee":
			after = "state=%s" % player._locomotion
		results.append("%s%s %s" % [label, ("(" + held + ")") if held != "" else "", after])
	print("BUTTONS " + " | ".join(results))


## The mission street. Runs after the city and before the obstacles, so the corridor is
## emptied of buildings and the obstacle pass then never puts a car in the roadway.
func _carve_lane() -> void:
	var lane := preload("res://city/lane.gd").new()
	lane.name = "MissionLane"
	add_child(lane)
	lane.clear_lane(street)


func _build_obstacles() -> void:
	var props := preload("res://city/obstacles.gd").new()
	props.name = "Obstacles"
	add_child(props)
	props.build()


func _build_wildlife() -> void:
	var life := preload("res://city/wildlife.gd").new()
	life.name = "Wildlife"
	add_child(life)
	# Held so the clock can put the bats away at dawn and bring the birds out.
	wildlife = life


func _build_crowd() -> void:
	var people := preload("res://city/crowd.gd").new()
	people.name = "Crowd"
	add_child(people)
	crowd = people
	if player != null:
		people.follow(player)
	people.build(Vector2(PLAY_ORIGIN.x, PLAY_ORIGIN.y))


func _build_city() -> void:
	street = StreetBuilder.new()
	street.name = "CinderCity"
	add_child(street)
	# The street is drawn from boxes, and boxes have no collision. Without this the
	# player falls forever and the camera renders an empty sky - which reads as a
	# broken renderer rather than a missing floor, and cost a round of debugging.
	var floor_body := StaticBody3D.new()
	floor_body.name = "GroundCollision"
	# Static bodies teleport into place via `position`, not `global_position`: setting
	# the latter before entering the tree silently leaves the body at the origin.
	# Thick, not a sheet: a thin floor is what a fast body tunnels through.
	# Top face at y = 0: the box is 40 m tall, so its centre sits 20 m down.
	floor_body.position = Vector3(0.0, -20.0, 0.0)
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 40, 600)
	shape.shape = box
	shape.position.y = 0.0
	floor_body.add_child(shape)
	add_child(floor_body)


## One car on this street is the player's.
##
## The rest are parked scenery with collision boxes, which is honest for a street seen on
## foot and useless the moment someone wants to drive. This one sits kerbside a few metres
## from the warehouse door, facing down the road, so it is the first thing found when the
## player walks out - and it is built from the same `city/vehicle.gd` art as the scenery, so
## it does not look like a different game's car.
func _spawn_driveable_car() -> void:
	var packed := load("res://vehicle/driveable_car.gd")
	if packed == null:
		push_warning("No driveable car script; the street is on foot only.")
		return
	var car: Node3D = (packed as Script).new()
	car.name = "DriveableCar"
	car.add_to_group("vehicles")
	add_child(car)
	# Beside the checkpoint, on the road and pointing down the avenue. The first version put
	# it twenty metres away, which meant the player's first act in the city was to work out
	# which of the parked cars was theirs and walk around a roadworks barrier to reach it.
	# A checkpoint that hands you the keys should hand you the car.
	# Two and a half metres off the player's shoulder - inside `player.gd`'s 3.2 m interact
	# radius, so the first frame of the game has "get in" available rather than a car to
	# walk to. The x offset matches `_spawn_player`'s +6.0 so the two do not drift apart.
	car.call("place", Vector3(PLAY_ORIGIN.x + 3.6, 0.0, PLAY_ORIGIN.y + 20.0), 0.0)


func _spawn_player() -> void:
	player = Player.new()
	player.name = "Marcus"
	# The checkpoint. The opening ends inside the warehouse, so the street begins at the
	# warehouse door and the player is walked out of it, rather than being dropped into
	# the middle of a road with no explanation of where they came from.
	player.position = Vector3(PLAY_ORIGIN.x + 6.0, 0.15, PLAY_ORIGIN.y + 20.0)
	player.rotation.y = PI
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	player.add_child(shape)
	add_child(player)
	# The player starts with fists because that is what the fiction allows. The
	# ladder is earned, not granted.
	player.loadout.raise_tier(0)


## The sound of the block. Started with the street and left running.
##
## Two layers: a low traffic+wind bed that never stops, and birds scattered around the player
## on a loose timer. The birds matter more than they cost - a city with a continuous hum and
## nothing alive in it reads as a diorama, and three chirps every few seconds fixes that.
func _start_ambience() -> void:
	Sound.loop("amb_city", player.global_position if player != null else Vector3.ZERO, -12.0)
	_ambience = true


func _tick_ambience(dt: float) -> void:
	if not _ambience or player == null or not is_instance_valid(player):
		return
	# Keep the bed on the listener so it does not fall away as the player walks.
	var bed: AudioStreamPlayer3D = Sound.loop("amb_city", player.global_position, -12.0)
	if bed != null:
		bed.global_position = player.global_position
	_bird_clock -= dt
	if _bird_clock <= 0.0:
		_bird_clock = randf_range(2.5, 7.5)
		var at := player.global_position + Vector3(randf_range(-16.0, 16.0), randf_range(3.0, 7.0),
			randf_range(-16.0, 16.0))
		Sound.play("bird_chirp", at, -14.0, 0.18)


func _start_pressure() -> void:
	pressure = Pressure.new()
	pressure.name = "StreetPressure"
	add_child(pressure)
	var bounds := Rect2(PLAY_ORIGIN.x - 70.0, PLAY_ORIGIN.y - 70.0, 140.0, 140.0)
	pressure.configure(player, bounds)
	# The mission decides when this begins. Starting here meant a fight arrived before the
	# player had been told who anyone was.
	pressure.wave_started.connect(_on_wave_started)
	pressure.wave_cleared.connect(_on_wave_cleared)
	pressure.body_spawned.connect(_on_body_spawned)
	pressure.offer_ready.connect(_on_offer_ready)


## The job. Built after the player and the pressure manager, because it drives both.
##
## The first thing on screen now is a title card for the mission rather than a banner about a
## wave: the wave is the mission's third step, not the game.
func _start_mission() -> void:
	mission = preload("res://mission/mission.gd").new()
	mission.name = "Mission"
	add_child(mission)
	mission.step_started.connect(_on_mission_step)
	mission.mission_completed.connect(_on_mission_completed)
	mission.wants_call.connect(_on_mission_call)
	# The pressure director does not start itself any more: the mission owns when the fight
	# begins, because a fight with no framing is what the street had before.
	mission.play(mission.RENT_DAY)


func _on_mission_step(index: int, step: Dictionary) -> void:
	if hud == null:
		return
	var kind := String(step.get("kind", ""))
	# Objective marker only exists for steps that have somewhere to go. Showing a marker to
	# a point during a "hold the corner" step is how a map stops being believed.
	if step.has("title") and step.has("at"):
		hud.set_objective(String(step.get("title", "")), String(step.get("note", "")),
			step.get("at", Vector3.ZERO))
	elif hud.objective_panel != null:
		hud.objective_panel.visible = false
	if index == 0:
		hud.show_banner("RENT DAY", String(step.get("note", "")) + "  ·  " + String(mission.definition.get("title", "")))
	elif kind == "reach":
		hud.show_banner(String(step.get("title", "")), String(step.get("note", "")))
	elif kind == "clear":
		hud.show_banner(String(step.get("title", "")), String(step.get("note", "")))
		# The fight starts here, and only here.
		if pressure != null and not pressure.active:
			pressure.begin(1)
	elif kind == "escape":
		hud.show_banner(String(step.get("title", "")), String(step.get("note", "")))
		# The rest of them, arriving. Escalating on the escape step means the player has a
		# fight they can choose to have or to walk away from.
		if pressure != null:
			pressure.begin(2)


func _on_mission_call(speaker: String, line: String, seconds: float) -> void:
	# A call during play is a caption and a beat, never a modal: on a phone a full-screen
	# call during a fight blocks the controls.
	phone_speaker = speaker
	phone_text = line
	phone_until = _clock + seconds
	if hud != null:
		hud.show_banner(speaker, line)
	print("CALL %s: %s" % [speaker, line])


func _on_mission_completed(result: Dictionary) -> void:
	if hud != null:
		hud.show_banner("MISSION COMPLETE", String(result.get("title", "")).to_upper())
		hud.set_objective("MISSION COMPLETE", "Rent Day", player.global_position if player else Vector3.ZERO)
		if hud.objective_panel != null:
			hud.objective_panel.visible = false
	# The street keeps living after the job: they will come back, but not for a moment.
	if pressure != null:
		pressure.stop()
	print("MISSION %s complete in %.1fs" % [result.get("id", ""), result.get("seconds", 0.0)])


func _build_ui() -> void:
	touch = TouchControls.new()
	touch.name = "TouchControls"
	add_child(touch)
	touch.bind_player(player)

	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.bind_player(player)
	hud.bind_world(self)
	# After the HUD exists: the touch layer's menu button routes to it.
	touch.bind_hud(hud)
	# The mission: a statement the player can read, an objective they can walk to, and a
	# marker that says which way it is. Without these the street is a sandbox with a
	# health bar, which is what it looked like.
	hud.set_objective("REACH THE SHOP", "Sign of the V · north end", OBJECTIVE_AT)
	if touch and touch.has_method("_refresh_labels"):
		touch._refresh_labels()



## Feeds the mission the two things it cannot get for itself: how many hostiles are alive and
## where the player is. This is on the **physics** step to match the clock the mission advances
## on. It used to be on `_process`, which on this renderer does not reliably run - so the
## mission's `reach` step saw a position that never changed and its `clear` step always saw
## zero hostiles, and every step of every run resolved by timing out rather than by playing.
func _physics_process(_dt: float) -> void:
	if mission == null or player == null:
		return
	if not is_instance_valid(player) or not player.is_inside_tree():
		return
	mission.note_hostiles(pressure.live.size() if pressure != null else 0)
	mission.check_world(player.global_position, false)
	_tick_ambience(_dt)


func _process(dt: float) -> void:
	# The world runs in the shipped build, not only in captures. This used to sit behind
	# the capture-clock flag, so in play nothing moved: no dawn, no stars turning, no
	# minimap repaint. Only the diagnostics below are capture-only.
	_clock += dt
	_advance_clock(dt)
	if mission != null and player != null and capture_clock:
		_autowalk()
	_refresh_blips()
	_turn_stars()
	if capture_clock:
		_collision_probe()
		_mission_probe()
		_blocker_probe()
	# Buttons are probed as soon as the interface exists, not on a clock threshold: the
	# probe awaits frames, and a coroutine that starts late never finishes inside a
	# capture window.
	_button_probe()
	var packed: bool = player != null and player.get_child_count() > 0
	# `CLOCK street <seconds>` for the harness, plus the build facts that are worth
	# seeing in the log: whether the scanned body loaded and how big the street is.
	if int(_clock * 10.0) % 5 == 0:
		if not capture_clock:
			return
		# Where things actually are, not just that they exist: a body at the wrong
		# scale or under the floor looks identical to a missing one in a screenshot.
		var meshes := 0
		var bounds := AABB()
		if player and player.model:
			var stack: Array = [player.model]
			while not stack.is_empty():
				var node: Node = stack.pop_back()
				if node is MeshInstance3D:
					meshes += 1
					var mi := node as MeshInstance3D
					if mi.mesh:
						bounds = mi.get_aabb() if meshes == 1 else bounds.merge(mi.get_aabb())
				for c in node.get_children():
					stack.append(c)
		print("CLOCK street %.2f bodies=%d model=%s meshes=%d ppos=%s cpos=%s aabb=%s" % [
			_clock,
			pressure.live.size() if pressure else 0,
			"scan" if (player and player.model != null) else "placeholder",
			meshes,
			str(player.global_position.snapped(Vector3.ONE * 0.1)) if player else "-",
			str(player.camera.global_position.snapped(Vector3.ONE * 0.1)) if player and player.camera else "-",
			"%.1fx%.1fx%.1f" % [bounds.size.x, bounds.size.y, bounds.size.z]])
		if player:
			var hits: int = player.get_slide_collision_count()
			var hit_names: Array = []
			for h in hits:
				var c: KinematicCollision3D = player.get_slide_collision(h)
				var o = c.get_collider()
				hit_names.append(o.name if o is Node else "?")
			print("  phys floor_y=%.2f floor=%s vy=%.2f hits=%d on=%s ctrl=%s" % [
				player.global_position.y, str(player.is_on_floor()), player.velocity.y,
				hits, str(hit_names), str(player.control_enabled)])


func _refresh_blips() -> void:
	if hud == null or hud.minimap == null or pressure == null:
		return
	_blip_tick += 1
	# Four times a second is plenty for a map that is 168 px across, and re-drawing it
	# every frame is a waste on a phone.
	if _blip_tick % 15 != 0:
		return
	var entries: Array = []
	for body in pressure.live:
		if is_instance_valid(body):
			entries.append({"at": body.global_position, "hostile": true})
	hud.minimap.set_blips(entries)


func _on_wave_started(index: int, title: String, threat: float) -> void:
	if hud:
		hud.show_banner("WAVE %d · %s" % [index, title.to_upper()], "threat %.1f" % threat)


func _on_wave_cleared(index: int) -> void:
	if hud:
		hud.show_banner("STREET CLEAR", "wave %d" % index)
	if mission != null:
		mission.note_wave_cleared()


func _on_body_spawned(body: Node3D) -> void:
	# Every new body has to be visible to the resolver, or shots pass through it.
	if player and player.resolver:
		player.resolver.bodies.append(body)
		body.died.connect(func(b: Node3D) -> void:
			if player and player.resolver:
				player.resolver.bodies.erase(b))


func _on_offer_ready(options: Array) -> void:
	if hud:
		hud.show_offer(options, pressure)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
