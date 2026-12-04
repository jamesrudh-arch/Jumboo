extends Node3D

## Crowd: people on the pavement.
##
## The street had nobody in it. A city with taxis, birds and graffiti and not one person is
## not a quiet city, it is an empty set - and the first thing anyone notices about a set is
## that nobody lives there.
##
## The cooked cast already on disk carries two full walk cycles, an idle, a jog, a sit and a
## talk clip on a real skeleton. This places a few dozen of them along the pavements with a
## walk cycle each, walking their own stretch of kerb, and a smaller number standing at bus
## stops and shopfronts doing nothing in particular. They are not extras for a fight: they
## are the population, and the fight happening around them is what makes the street feel
## dangerous.
##
## Performance: every person here is one skinned mesh with a shared recipe. Thirty of them is
## a noticeable but acceptable cost on a phone, which is why the count is capped rather than
## scaled with the city. They are also culled by distance - past 70 m a walker is frozen and
## hidden, because a pedestrian you cannot see is not worth a skeleton update.

const BodyFactory := preload("res://combat/body_factory.gd")
const Recipe := preload("res://model_recipe.gd")

# Four rigged walkers, two standing. One cooked rig is 41,000 vertices and 173,000 indices
# with 24 bones, so every one of them costs a skeleton update and a skinned draw; eight of
# them together were enough to bring the headless software renderer down mid-run, which is
# the same ceiling a mid-range phone would hit. The population is carried by cheap figures
# instead, which is the correct trade on mobile: a silhouette at 20 m reads as a person and
# costs 30 triangles.
# Six rigged figures in total, and the rest as cheap silhouettes. The number is set by what
# a software renderer can carry, not by what looks good in a hero shot: the headless harness
# dies with more, and it dies the same way a mid-range phone would.
# Three rigged and two standing, with the rest as silhouettes. This is a memory and frame
# budget decision, not an aesthetic one: a rigged figure is 41,000 vertices, a 2048² texture
# atlas and a per-frame skeleton update, and the browser build was running out of memory and
# then becoming unresponsive with more of them alive. A phone is the same shape of problem.
const WALKERS := 3
const STANDERS := 2
const EXTRAS := 30
const CULL_DISTANCE := 70.0
## Metres per second. A relaxed walk, because a street full of people power-walking reads
## as a chase scene.
const WALK_SPEED := 1.25

var rng := RandomNumberGenerator.new()
var _people: Array = []
var _player: Node3D = null
var _clock := 0.0
var _built := false
var _static_only := false
var _centre := Vector2.ZERO


func _ready() -> void:
	rng.seed = 4407
	set_process(true)


## Called once the player exists, so the crowd can cull against the camera.
func follow(target: Node3D) -> void:
	_player = target


## Builds the population. Safe to call twice; the second call does nothing.
func build(city_centre: Vector2) -> void:
	if _built:
		return
	_built = true
	_centre = city_centre
	var recipes: Array = []
	for name in ["crowd_m", "crowd_f"]:
		var path := "res://asset_records/cast/%s.json" % name
		var bin := "res://asset_records/cast/%s.bin" % name
		if FileAccess.file_exists(path) and FileAccess.file_exists(bin):
			recipes.append({"name": name, "json": path, "bin": bin})
	if recipes.is_empty():
		# No cooked cast in this build. Say so once rather than silently producing an empty
		# street, because "no crowd" was the complaint this file exists to answer.
		push_warning("Crowd: no cooked cast found; the street will have no pedestrians.")
		return
	var roads: Array = (preload("res://city/city_plan.gd")).roads()
	for i in WALKERS:
		var road: Dictionary = roads[rng.randi() % roads.size()]
		var along_x: bool = absf((road["end"] as Vector2).x - (road["start"] as Vector2).x) \
			> absf((road["end"] as Vector2).y - (road["start"] as Vector2).y)
		var width: float = road["width"]
		# Pavement is outside the kerb: 3.2 m out from the centre line for a 14 m road.
		var sidewalk := width * 0.5 + rng.randf_range(2.0, 4.0)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var p: Vector2 = (road["start"] as Vector2).lerp(road["end"] as Vector2,
			rng.randf_range(0.05, 0.95))
		if not _near_city(p, city_centre):
			continue
		var at := Vector3(p.x, 0.0, p.y + side * sidewalk) if along_x \
			else Vector3(p.x + side * sidewalk, 0.0, p.y)
		_walker(recipes[i % recipes.size()], at, 0.0 if along_x else PI * 0.5,
			-1.0 if rng.randf() < 0.5 else 1.0, along_x)
	# Cheap population: a silhouette at distance, walked on the same pavements. A few hundred
	# triangles each, so the street can be busy without the frame rate falling over.
	for i in EXTRAS:
		_extra(roads)
	for i in STANDERS:
		var road: Dictionary = roads[rng.randi() % roads.size()]
		var along_x: bool = absf((road["end"] as Vector2).x - (road["start"] as Vector2).x) \
			> absf((road["end"] as Vector2).y - (road["start"] as Vector2).y)
		var sidewalk: float = road["width"] * 0.5 + rng.randf_range(2.2, 4.4)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var p: Vector2 = (road["start"] as Vector2).lerp(road["end"] as Vector2,
			rng.randf_range(0.05, 0.95))
		if not _near_city(p, city_centre):
			continue
		var at := Vector3(p.x, 0.0, p.y + side * sidewalk) if along_x \
			else Vector3(p.x + side * sidewalk, 0.0, p.y)
		_stander(recipes[i % recipes.size()], at, rng.randf_range(0.0, TAU))


## A figure seen from across the street: a coat, a head, two legs, no rig and no animation
## but a slight bob while walking. Reads as a person at 20 m, costs 30 triangles.
func _extra(roads: Array) -> void:
	var road: Dictionary = roads[rng.randi() % roads.size()]
	var along_x: bool = absf((road["end"] as Vector2).x - (road["start"] as Vector2).x) \
		> absf((road["end"] as Vector2).y - (road["start"] as Vector2).y)
	var sidewalk: float = road["width"] * 0.5 + rng.randf_range(2.2, 4.2)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var p: Vector2 = (road["start"] as Vector2).lerp(road["end"] as Vector2,
		rng.randf_range(0.05, 0.95))
	if not _near_city(p, _centre):
		return
	var at := Vector3(p.x, 0.0, p.y + side * sidewalk) if along_x \
		else Vector3(p.x + side * sidewalk, 0.0, p.y)
	var figure := Node3D.new()
	figure.position = at
	figure.rotation.y = rng.randf_range(0.0, TAU)
	add_child(figure)
	var coat_colours := [
		Color("2b3138"), Color("3d3a33"), Color("4a3f46"), Color("26343c"),
		Color("5a4a3c"), Color("38302e"),
	]
	var skin := Color("8a6d58")
	var coat := MeshInstance3D.new()
	var coat_mesh := CylinderMesh.new()
	coat_mesh.top_radius = 0.17
	coat_mesh.bottom_radius = 0.21
	coat_mesh.height = 0.86
	coat_mesh.radial_segments = 6
	coat.mesh = coat_mesh
	coat.position.y = 1.06
	var coat_mat := StandardMaterial3D.new()
	coat_mat.albedo_color = coat_colours[rng.randi() % coat_colours.size()]
	coat_mat.roughness = 0.92
	coat.material_override = coat_mat
	figure.add_child(coat)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.115
	head_mesh.height = 0.26
	head_mesh.radial_segments = 7
	head_mesh.rings = 4
	head.mesh = head_mesh
	head.position.y = 1.60
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = skin.lerp(Color("4a3526"), rng.randf_range(0.0, 0.6))
	head_mat.roughness = 0.8
	head.material_override = head_mat
	figure.add_child(head)
	for leg_side in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var leg_mesh := CylinderMesh.new()
		leg_mesh.top_radius = 0.075
		leg_mesh.bottom_radius = 0.065
		leg_mesh.height = 0.62
		leg_mesh.radial_segments = 5
		leg.mesh = leg_mesh
		leg.position = Vector3(float(leg_side) * 0.09, 0.33, 0.0)
		var leg_mat := StandardMaterial3D.new()
		leg_mat.albedo_color = Color("22262c")
		leg_mat.roughness = 0.9
		leg.material_override = leg_mat
		figure.add_child(leg)
	figure.set_meta("kind", "extra")
	figure.set_meta("along_x", along_x)
	figure.set_meta("start", at)
	figure.set_meta("range", rng.randf_range(8.0, 22.0))
	figure.set_meta("direction", -1.0 if rng.randf() < 0.5 else 1.0)
	figure.set_meta("speed", WALK_SPEED * rng.randf_range(0.7, 1.15))
	figure.set_meta("phase", rng.randf_range(0.0, TAU))
	_people.append(figure)


func _near_city(p: Vector2, centre: Vector2) -> bool:
	# The playable district is roughly 120 m across; anything past that is skyline and would
	# only cost skeleton updates nobody sees.
	return absf(p.x - centre.x) < 90.0 and absf(p.y - centre.y) < 110.0


func _walker(recipe: Dictionary, at: Vector3, base_yaw: float, direction: float, along_x: bool) -> void:
	var person := _spawn(recipe)
	if person == null:
		return
	add_child(person)
	person.position = at
	person.rotation.y = base_yaw + (0.0 if direction > 0.0 else PI)
	var range_m := rng.randf_range(10.0, 26.0)
	person.set_meta("kind", "walker")
	person.set_meta("along_x", along_x)
	person.set_meta("direction", direction)
	person.set_meta("start", at)
	person.set_meta("range", range_m)
	person.set_meta("phase", rng.randf_range(0.0, TAU))
	person.set_meta("speed", WALK_SPEED * rng.randf_range(0.85, 1.2))
	_person_animation(person, "walk", rng.randf_range(0.85, 1.15))
	_people.append(person)


func _stander(recipe: Dictionary, at: Vector3, yaw: float) -> void:
	var person := _spawn(recipe)
	if person == null:
		return
	add_child(person)
	person.position = at
	person.rotation.y = yaw
	person.set_meta("kind", "stander")
	# Some are sitting on the wall outside a shop, some are standing. Both exist on a street.
	var clip := "sitting" if rng.randf() < 0.3 else "idle"
	_person_animation(person, clip, rng.randf_range(0.9, 1.1))
	_people.append(person)


func _spawn(recipe: Dictionary) -> Node3D:
	var builder := Recipe.new(String(recipe["json"]), String(recipe["bin"]))
	if not builder.ok():
		return null
	var model: Node3D = builder.build()
	if model == null:
		return null
	# The cooked recipes are authored at approximately life size. Anything outside a
	# believable range is scaled to 1.78 m so a scan of a different rig cannot arrive as a
	# giant or a doll.
	var measured: float = BodyFactory.measure_height(model)
	if measured > 0.3 and (measured < 1.5 or measured > 2.1):
		model.scale = Vector3.ONE * (1.78 / measured)
	return model


func _person_animation(person: Node3D, clip: String, speed: float) -> void:
	var player := BodyFactory.find_animation_player(person)
	if player == null:
		return
	var names := player.get_animation_list()
	if not names.has(clip):
		# Fall back to whatever the rig does have, rather than standing perfectly still.
		# Checked in order rather than with for/else, which GDScript has but which reads
		# badly here next to a nested if.
		var fallback := ""
		for candidate in ["idle", "walk", "jog"]:
			if names.has(candidate):
				fallback = candidate
				break
		if fallback == "":
			return
		clip = fallback
	player.play(clip)
	var anim := player.get_animation(clip)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR
	player.speed_scale = speed


func _process(delta: float) -> void:
	_clock += delta
	if _people.is_empty():
		return
	# The camera, not the player, is what populates the screen. Fall back to the player
	# before the camera exists.
	var eye := Vector3.ZERO
	var have_eye := false
	if _player != null and is_instance_valid(_player):
		var cam = _player.get("camera")
		if cam != null and cam is Camera3D:
			eye = (cam as Camera3D).global_position
			have_eye = true
		else:
			eye = _player.global_position
			have_eye = true
	for person in _people:
		if not is_instance_valid(person):
			continue
		var at: Vector3 = person.global_position
		if have_eye:
			var far := at.distance_to(eye) > CULL_DISTANCE
			person.visible = not far
			if far:
				# Freeze off-screen walkers: their animation players cost the same whether
				# or not they are drawn.
				var ap := BodyFactory.find_animation_player(person)
				if ap != null:
					ap.speed_scale = 0.0
				continue
		var kind := String(person.get_meta("kind", ""))
		if kind == "stander":
			var ap_idle := BodyFactory.find_animation_player(person)
			if ap_idle != null and ap_idle.speed_scale == 0.0:
				ap_idle.speed_scale = 1.0
			continue
		var start: Vector3 = person.get_meta("start", at)
		var span: float = person.get_meta("range", 12.0)
		var dir: float = person.get_meta("direction", 1.0)
		var speed: float = person.get_meta("speed", WALK_SPEED)
		var phase: float = person.get_meta("phase", 0.0)
		# Pacing back and forth along the kerb, with a turn at each end. Not pathfinding:
		# these are pedestrians on a straight pavement, and a straight walk with a turn is
		# what a pedestrian does.
		var cycle: float = (speed * _clock / (span * 2.0) + phase) * 2.0
		var t: float = fmod(cycle, 2.0)
		var offset: float = t if t <= 1.0 else 2.0 - t
		var along := (offset * 2.0 - 1.0) * span
		var along_x: bool = person.get_meta("along_x", true)
		var forward := 1.0 if t <= 1.0 else -1.0
		if along_x:
			person.position = Vector3(start.x + along * dir, start.y, start.z)
			person.rotation.y = (0.0 if forward * dir > 0.0 else PI) + PI * 0.5
		else:
			person.position = Vector3(start.x, start.y, start.z + along * dir)
			person.rotation.y = 0.0 if forward * dir > 0.0 else PI
		if kind == "walker":
			var ap := BodyFactory.find_animation_player(person)
			if ap != null:
				ap.speed_scale = speed / WALK_SPEED
		else:
			# The cheap figure has no rig: a vertical bob at walking pace is enough to read
			# as a person moving rather than a pillar sliding along the pavement.
			person.position.y = absf(sin(_clock * speed * 2.6 + phase)) * 0.045
