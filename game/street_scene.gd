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
var _blip_tick := 0
## Where the first mission points. The shop is the north end of Hearthline; the marker
## exists so the player has somewhere to go, not merely somewhere to stand.
const OBJECTIVE_AT := Vector3(6.0, 0.0, -74.0)
var _probed := false


func _ready() -> void:
	capture_clock = FileAccess.file_exists("res://.capture")
	_build_environment()
	_build_city()
	_spawn_player()
	_start_pressure()
	_build_ui()
	_checkpoint()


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


func _build_environment() -> void:
	world = WorldEnvironment.new()
	var env := Environment.new()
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
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.15
	sky_mat.sky_energy_multiplier = 0.9
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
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


func _start_pressure() -> void:
	pressure = Pressure.new()
	pressure.name = "StreetPressure"
	add_child(pressure)
	var bounds := Rect2(PLAY_ORIGIN.x - 70.0, PLAY_ORIGIN.y - 70.0, 140.0, 140.0)
	pressure.configure(player, bounds)
	# The street does not wait: the first wave walks in while the player is still
	# getting their bearings, which is the fiction of a block that has already
	# decided you are a problem.
	pressure.begin(1)
	pressure.wave_started.connect(_on_wave_started)
	pressure.wave_cleared.connect(_on_wave_cleared)
	pressure.body_spawned.connect(_on_body_spawned)
	pressure.offer_ready.connect(_on_offer_ready)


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
	# The mission: a statement the player can read, an objective they can walk to, and a
	# marker that says which way it is. Without these the street is a sandbox with a
	# health bar, which is what it looked like.
	hud.set_objective("REACH THE SHOP", "Sign of the V · north end", OBJECTIVE_AT)
	if touch and touch.has_method("_refresh_labels"):
		touch._refresh_labels()



func _process(dt: float) -> void:
	if not capture_clock:
		return
	_clock += dt
	_refresh_blips()
	var packed: bool = player != null and player.get_child_count() > 0
	# `CLOCK street <seconds>` for the harness, plus the build facts that are worth
	# seeing in the log: whether the scanned body loaded and how big the street is.
	if int(_clock * 10.0) % 5 == 0:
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
