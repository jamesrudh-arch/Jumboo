extends Node3D
## Animation benchmark: 1 / 8 / 16 / 24 / 32 / 48 animated characters.
##
## WHAT THIS MEASURES, AND WHAT IT DOES NOT
##
## Only CPU-side animation work is measured: clip sampling, pose writes, and the scheduler's own
## bookkeeping. The renderer in this environment is the dummy backend, so no frame is rasterised and
## **no GPU cost, draw call or FPS is measured or claimed**. GPU-side skinning cost is a property of
## the device and the driver, and the only honest way to report it is on that device.
##
## Every character is loaded from disk, so the memory column includes the shared rigs. A rig is
## shared, so the first character of a model costs the clip data and the rest cost almost nothing:
## the figure reported per character is the marginal cost, which is the one that decides whether a
## 48-person crowd is affordable.

const SC = preload("res://sim/skinned_character.gd")
const Scheduler = preload("res://sim/animation_scheduler.gd")

const COUNTS := [1, 8, 16, 24, 32, 48]
const MODELS := ["xbot_ual", "soldier", "michelle"]
## Frames simulated per measurement. 240 at 60 Hz is four seconds of animation per character count.
const FRAMES := 240
const DT := 1.0 / 60.0

var _results: Array = []
var _dense_ok := false


func _mem_mb() -> float:
	return float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0


func _ready() -> void:
	print("ANIMBENCH start engine=%s frames=%d" % [Engine.get_version_info()["string"], FRAMES])
	var base_mem := _mem_mb()
	_run_dense(24, base_mem)
	for n in COUNTS:
		_run_count(int(n), base_mem)
	_report()
	get_tree().quit()


## Runs the acceptance scenario: `n` characters ALL within 45 m, which is the distance inside which
## every pedestrian must be genuinely animated. The spread run below it also exercises the STATIC
## band, but this one is the criterion, so it is measured separately and on its own line.
func _run_dense(n: int, base_mem: float) -> void:
	var before := _mem_mb()
	var chars: Array = []
	var entries: Array = []
	for i in n:
		var model: String = MODELS[i % MODELS.size()]
		var sc = SC.load_file("res://assets_skinned/%s.levmsk" % model)
		if sc == null:
			continue
		add_child(sc.root)
		# 1.5 m to 44 m: inside the FULL/REDUCED bands only, so every one of them animates.
		var d := 1.5 + 42.5 * (float(i) / maxf(1.0, float(n - 1)))
		chars.append(sc)
		entries.append({"sc": sc, "distance": d, "speed": 1.4 if (i % 4) != 0 else 0.0,
			"phase": i, "groups": 4})
	var after_load := _mem_mb()
	var sched = Scheduler.new()
	var samples: Array[float] = []
	var stats: Dictionary = {}
	for f in FRAMES:
		var t0 := Time.get_ticks_usec()
		stats = sched.update(entries, DT)
		samples.append(float(Time.get_ticks_usec() - t0))
	samples.sort()
	var avg := 0.0
	for v in samples:
		avg += v
	avg /= float(samples.size())
	print("ANIMBENCH DENSE n=%d avg_us=%.1f p95_us=%.1f max_us=%.1f full=%d reduced=%d static=%d "
		% [chars.size(), avg, samples[int(samples.size() * 0.95)], samples[samples.size() - 1],
			int(stats["full"]), int(stats["reduced"]), int(stats["static"])]
		+ "written=%d mem=%.2fMB" % [int(stats["written"]), after_load - base_mem])
	var share := avg / 16666.0
	var all_animating := int(stats["full"]) + int(stats["reduced"]) == chars.size()
	print("ANIMBENCH CHECK dense24_all_animating %d of %d : %s"
		% [int(stats["full"]) + int(stats["reduced"]), chars.size(),
			"PASS" if all_animating else "FAIL"])
	print("ANIMBENCH CHECK dense24_within_third_of_frame share=%.3f : %s"
		% [share, "PASS" if share <= 0.333 else "FAIL"])
	_dense_ok = all_animating and share <= 0.333
	for c in chars:
		c.free_scene()


func _run_count(n: int, base_mem: float) -> void:
	var before := _mem_mb()
	var chars: Array = []
	var entries: Array = []
	var built := 0
	for i in n:
		var model: String = MODELS[i % MODELS.size()]
		var sc = SC.load_file("res://assets_skinned/%s.levmsk" % model)
		if sc == null:
			continue
		add_child(sc.root)
		# A deliberately honest distance spread: characters from 2 m to 60 m, so the mix of FULL,
		# REDUCED and STATIC is the one a real street would produce rather than all-near or all-far.
		var d := 2.0 + 58.0 * (float(i) / maxf(1.0, float(n - 1)))
		var speed := 1.4 if (i % 3) != 0 else 0.0
		chars.append(sc)
		entries.append({"sc": sc, "distance": d, "speed": speed, "phase": i, "groups": 4})
		built += 1
	var after_load := _mem_mb()

	var sched = Scheduler.new()
	sched.enabled = true
	var samples: Array[float] = []
	var stats: Dictionary = {}
	for f in FRAMES:
		var t0 := Time.get_ticks_usec()
		stats = sched.update(entries, DT)
		samples.append(float(Time.get_ticks_usec() - t0))
	samples.sort()
	var avg := 0.0
	for s in samples:
		avg += s
	avg /= float(samples.size())
	var p50: float = samples[int(samples.size() * 0.5)]
	var p95: float = samples[mini(samples.size() - 1, int(samples.size() * 0.95))]
	var worst: float = samples[samples.size() - 1]

	# Back-to-back cost with NO scheduling, i.e. every character writing every frame. This is the
	# number the scheduler exists to avoid, and reporting both is what makes its benefit measurable
	# rather than asserted.
	var t0 := Time.get_ticks_usec()
	for f in 60:
		for c in chars:
			c.set_anim_level(SC.AnimLevel.FULL)
			c.advance(DT)
	var unscheduled := float(Time.get_ticks_usec() - t0) / 60.0

	var row := {
		"count": built,
		"avg_us": avg,
		"p50_us": p50,
		"p95_us": p95,
		"max_us": worst,
		"unscheduled_us": unscheduled,
		"mem_mb": after_load - base_mem,
		"marginal_mb": (after_load - before) / maxf(1.0, float(built)),
		"full": int(stats.get("full", 0)),
		"reduced": int(stats.get("reduced", 0)),
		"static": int(stats.get("static", 0)),
		"written": int(stats.get("written", 0)),
		"skipped": int(stats.get("skipped", 0)),
	}
	_results.append(row)
	print("ANIMBENCH ROW n=%2d avg_us=%7.1f p50=%7.1f p95=%7.1f max=%7.1f "
		% [built, avg, p50, p95, worst]
		+ "unsched=%7.1f full=%2d reduced=%2d static=%2d written=%4d mem=%6.2fMB marg=%5.2fMB"
		% [unscheduled, row["full"], row["reduced"], row["static"], row["written"],
			row["mem_mb"], row["marginal_mb"]])
	for c in chars:
		c.free_scene()


func _report() -> void:
	# Per-character animation cost, which is the figure a budget is written against.
	for r in _results:
		if int(r["count"]) > 0:
			print("ANIMBENCH PERCHAR n=%2d avg_us_per_char=%6.2f unscheduled_us_per_char=%6.2f"
				% [r["count"], float(r["avg_us"]) / float(r["count"]),
					float(r["unscheduled_us"]) / float(r["count"])])
	var ok := true
	# 24 simultaneously animated characters inside a 16.6 ms frame is the acceptance floor. The
	# animation share must leave room for simulation, physics and drawing, so the threshold is a
	# third of the frame, not all of it.
	var r24 := _find(24)
	if r24.is_empty():
		print("ANIMBENCH CHECK twenty_four_missing : FAIL")
		ok = false
	else:
		var share: float = float(r24["avg_us"]) / 16666.0
		var pass24 := share <= 0.333
		print("ANIMBENCH CHECK twenty_four_within_third_of_frame share=%.3f (%.0f us of 16666) : %s"
			% [share, float(r24["avg_us"]), "PASS" if pass24 else "FAIL"])
		ok = ok and pass24
	# The scheduler must actually be cheaper than writing everything every frame, or it is decoration.
	var scheduled_wins := true
	for r in _results:
		if float(r["avg_us"]) >= float(r["unscheduled_us"]) * 0.95:
			scheduled_wins = false
	print("ANIMBENCH CHECK scheduler_beats_dense_writes : %s" % ("PASS" if scheduled_wins else "FAIL"))
	ok = ok and scheduled_wins
	# Cost must scale with the number of animated characters, not with the number that exist.
	var scaling := true
	var prev := 0.0
	for r in _results:
		if float(r["avg_us"]) < prev - 1.0:
			scaling = false
		prev = float(r["avg_us"])
	print("ANIMBENCH CHECK cost_monotonic_with_count : %s" % ("PASS" if scaling else "FAIL"))
	ok = ok and scaling
	ok = ok and _dense_ok
	print("ANIMBENCH NOTE dummy renderer: no GPU, no draw calls, no FPS measured or claimed")
	print("ANIMBENCH RESULT %s rows=%d" % ["OK" if ok else "FAIL", _results.size()])


func _find(n: int) -> Dictionary:
	for r in _results:
		if int(r["count"]) == n:
			return r
	return {}
