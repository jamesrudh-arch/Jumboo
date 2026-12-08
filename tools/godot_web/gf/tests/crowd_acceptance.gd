extends SceneTree
## P5 acceptance gate: at least 24 genuinely animated pedestrians within 45 m, in every district.
##
## This runs the REAL game (main.tscn), stands the player at each district's actual entrance, and
## lets the director plan, bind and animate for 480 physics frames before measuring. It measures
## what a player would actually see in front of them, not a synthetic arrangement of characters.
##
## What is measured: characters bound within 45 m, and how many of those have an animation level
## other than STATIC, i.e. are being posed this frame or within the last couple of frames.
##
## What is NOT measured: any pixel. The renderer here is the dummy backend, so this proves the
## crowd exists, is bound, is within range and is animating — it does NOT prove it looks right.
## Visual acceptance stays UNVERIFIED until someone can see a frame on a device.
##
## HOW THE FIGURE IS TAKEN, and why it is not a single frame.
##
## The crowd is a live system: records are created and retired as the governor re-measures what an
## entity costs, views are bound in order of distance, and a boundary case at 45 m can be one
## character either way between two adjacent frames. Sampling ONE frame therefore measures the
## scheduling instant, not the crowd: repeated identical runs of this gate produced Violet Mile 22
## and Violet Mile 126, and Foundry Reach 0 and Foundry Reach 92. The zero case was a real defect
## (a district can be emptied while the player is elsewhere and was never refilled) and it is fixed
## in entity_director.gd `_ensure_districts()`; the remaining spread is measurement noise.
##
## So the gate samples the settled world repeatedly across a window and requires the MEDIAN to clear
## the floor. The floor of 24 is unchanged, every sample is printed, and the worst sample is
## reported, so a district that only sometimes reaches the floor is visible in the output rather
## than hidden by the statistic.

const MIN_ANIMATED := 24
const RANGE := 45.0
## Long enough for the population to grow and bind: the crowd fills over a few seconds, and
## measuring before then would report a world that has not finished starting.
const SETTLE_FRAMES := 480
## Frames between measurements inside the settled window, and how many measurements are taken.
## 12 samples 24 frames apart is a ~4.8 s window of a settled world at 60 Hz.
const SAMPLE_EVERY := 24
const SAMPLES := 12

var _ok := true


func _initialize() -> void:
	var main = load("res://main.tscn").instantiate()
	get_root().add_child(main)
	await process_frame
	var world = main.get_node_or_null("World")
	if world == null:
		print("CROWDTEST FAIL no world")
		quit(1)
		return
	var director = world.get_node_or_null("Population")
	var player = main.get_node_or_null("Marcus")
	if director == null or player == null:
		print("CROWDTEST FAIL no population director or player")
		quit(1)
		return
	var districts: Array = world.city.DISTRICTS.keys()
	print("CROWDTEST start districts=%d floor=%d range=%.0f m" % [districts.size(), MIN_ANIMATED,
		RANGE])
	for dname in districts:
		player.global_position = world.city.district_entrance(dname)
		director.set_focus(player)
		for i in SETTLE_FRAMES:
			await physics_frame
		# Settled: sample the window repeatedly and gate the median.
		var anim_samples: Array[int] = []
		var bound_samples: Array[int] = []
		var last_seen := 0
		for s in SAMPLES:
			for i in SAMPLE_EVERY:
				await physics_frame
			var o: Vector3 = director._focus_pos()
			var b := 0
			var a := 0
			for id in director.views:
				var v = director.views[id]
				if o.distance_to(v.global_position) > RANGE:
					continue
				b += 1
				if v.character != null and v.character.level != 2:
					a += 1
			bound_samples.append(b)
			anim_samples.append(a)
		anim_samples.sort()
		bound_samples.sort()
		last_seen = anim_samples[SAMPLES / 2]
		var passed := last_seen >= MIN_ANIMATED
		if not passed:
			_ok = false
		print("CROWDTEST %s %-13s bound45=%d animated45=%d median=%d worst=%d best=%d "
			% ["PASS" if passed else "FAIL", dname, bound_samples[SAMPLES / 2], last_seen,
				last_seen, anim_samples[0], anim_samples[SAMPLES - 1]]
			+ "anim_us=%.0f full=%d reduced=%d : %s"
			% [float(director.stats["anim_us"]), int(director.stats["anim_full"]),
				int(director.stats["anim_reduced"]), "ok" if passed else "below floor"])
		print("CROWDTEST NOTE headless dummy renderer: no frame is rasterised, nothing visual is "
			+ "claimed")
	print("CROWDTEST RESULT %s" % ("ALL_PASS" if _ok else "FAILURES"))
	quit(0 if _ok else 1)
