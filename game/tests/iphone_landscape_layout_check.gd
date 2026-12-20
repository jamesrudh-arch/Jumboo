extends SceneTree

const SCENE := "res://scenes/ashfield.tscn"
const TEST_SIZES := [Vector2i(852, 393), Vector2i(812, 375)]

var failures := 0
var scene: Node


func _initialize() -> void:
	call_deferred("run_test")


func check(condition: bool, label: String) -> void:
	if condition:
		print("LANDSCAPE_LAYOUT PASS: " + label)
	else:
		failures += 1
		push_error("LANDSCAPE_LAYOUT FAIL: " + label)


func inside(control: Control, bounds: Vector2i, render_scale: Vector2) -> bool:
	var logical_rect := control.get_global_rect()
	var rect := Rect2(logical_rect.position * render_scale, logical_rect.size * render_scale)
	return (
		rect.position.x >= -1.0
		and rect.position.y >= -1.0
		and rect.end.x <= float(bounds.x) + 1.0
		and rect.end.y <= float(bounds.y) + 1.0
	)


func run_test() -> void:
	var suffix := str(Time.get_ticks_usec())
	var campaign = root.get_node_or_null("CampaignState")
	if campaign:
		campaign.save_path = "user://iphone_layout_%s.json" % suffix
		campaign.temp_path = campaign.save_path + ".tmp"
		campaign.backup_path = campaign.save_path + ".bak"
		campaign.reset_fresh()
		campaign.save_game()
	var packed: PackedScene = load(SCENE)
	check(packed != null, "integrated gameplay scene loads")
	if packed == null:
		quit(1)
		return
	scene = packed.instantiate()
	scene.get_node("Mission").checkpoint_path = "user://iphone_layout_m01_%s.json" % suffix
	root.add_child(scene)
	for _frame in 5:
		await process_frame
	var touch: CanvasLayer = scene.get_node("Touch")
	touch.set_enabled(true)
	var stick: Control = touch.get_node("TouchRoot/StickBase")
	var interact: Control = touch.get_node("TouchRoot/Btn_interact")
	var attack: Control = touch.get_node("TouchRoot/Btn_attack")
	var objective: Control = scene.get_node("HUD/Root/ObjectivePanel")
	var evidence: Control = scene.get_node("HUD/Root/EvidencePanel")
	var health: Control = scene.get_node("HUD/Root/HealthPanel")

	for size in TEST_SIZES:
		root.size = size
		await process_frame
		await process_frame
		var bounds := Vector2i(size.x, size.y)
		var visible_size := root.get_viewport().get_visible_rect().size
		var render_scale := Vector2(float(size.x) / visible_size.x, float(size.y) / visible_size.y)
		var prefix := "%dx%d" % [size.x, size.y]
		print("LANDSCAPE_LAYOUT SCALE %s -> logical=%s scale=%s" % [
			prefix, str(visible_size), str(render_scale)
		])
		check(inside(stick, bounds, render_scale), prefix + " joystick is fully within landscape viewport")
		check(inside(interact, bounds, render_scale), prefix + " interact control is fully within viewport")
		check(inside(attack, bounds, render_scale), prefix + " attack control is fully within viewport")
		check(not stick.get_global_rect().intersects(health.get_global_rect()), prefix + " joystick does not cover health readout")
		check(not objective.get_global_rect().intersects(evidence.get_global_rect()), prefix + " objective and evidence panels do not overlap")

	scene.queue_free()
	await process_frame
	print("LANDSCAPE_LAYOUT RESULT failures=%d" % failures)
	quit(1 if failures else 0)
