extends SceneTree

var SavePaths: Node

var failures := 0

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return
	call_deferred("run_test")

func control_inside_viewport(control: Control) -> bool:
	var rect := control.get_global_rect()
	var bounds := root.get_viewport().get_visible_rect()
	return rect.position.x >= 0.0 and rect.position.y >= 0.0 and rect.end.x <= bounds.size.x and rect.end.y <= bounds.size.y

func relative_luminance(color: Color) -> float:
	return 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b

func contrast_ratio(first: Color, second: Color) -> float:
	var a := relative_luminance(first)
	var b := relative_luminance(second)
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)

func run_test() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	var theme := load("res://themes/leverage_theme.tres") as Theme
	check(theme != null, "shared typography theme loads in Godot")
	if theme == null:
		quit(1)
		return
	check(theme.default_font != null, "theme provides its default font")
	check(theme.default_font.resource_path.ends_with("Inter-Variable.ttf"), "Inter is the global reading face")
	check(theme.default_font_size == 20, "global reading size is 20 logical pixels")
	var supported := theme.default_font.get_supported_chars()
	for letter in ["Ẹ", "Ọ", "Ṣ", "ṣ"]:
		check(supported.contains(letter), "Inter has Yoruba glyph %s" % letter)

	var m01 := (load("res://scenes/ashfield.tscn") as PackedScene).instantiate()
	root.add_child(m01)
	await process_frame
	await process_frame
	var hud_root := m01.get_node("HUD/Root") as Control
	for panel_name in ["ObjectivePanel", "EvidencePanel", "HealthPanel"]:
		check(control_inside_viewport(hud_root.get_node(panel_name) as Control), "M01 %s fits the default 1280x720 viewport" % panel_name)
	var title := m01.get_node("HUD/Root/ObjectivePanel/VBox/MissionTitle") as Label
	check(title.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "M01 mission title uses Bebas Neue")
	check(title.get_theme_font_size("font_size") == 36, "M01 mission title size is 36 logical pixels")
	var player := m01.get_node("Player")
	var hud := m01.get_node("HUD")
	for target in get_nodes_in_group("interactable"):
		if str(target.get("evidence_id")) in ["m01_latch", "m01_drawers", "m01_phone", "m01_receipt"]:
			target.interact(player)
	for target in get_nodes_in_group("interactable"):
		if str(target.get("world_event")) == "footprint":
			target.interact(player)
	hud._refresh()
	check(hud._evidence_count() == 4, "M01 evidence HUD excludes the three non-evidence footprint interactables")
	check(hud.get_node("Root/EvidencePanel/Evidence").text == "EVIDENCE  4 / 4", "M01 evidence counter stays within its authored 4-item total")
	var dialogue := m01.get_node("Dialogue")
	while dialogue.is_active():
		dialogue._advance()
	dialogue.ask("Mags", "The van comes Tuesdays.", [{"id": "protect", "text": "Keep her name out of it"}, {"id": "expose", "text": "Tell the collectors"}])
	await process_frame
	await process_frame
	var dialogue_panel := dialogue.get_node("Root/DialoguePanel") as Control
	check(control_inside_viewport(dialogue_panel), "M01 dialogue panel fits the default 1280x720 viewport")
	var objective_panel := hud_root.get_node("ObjectivePanel") as Control
	var health_panel := hud_root.get_node("HealthPanel") as Control
	check(not objective_panel.get_global_rect().intersects(dialogue_panel.get_global_rect()), "M01 objectives do not overlap dialogue at 1280x720")
	check(not health_panel.get_global_rect().intersects(dialogue_panel.get_global_rect()), "M01 health readout stays clear of dialogue at 1280x720")
	var speaker := dialogue.get_node("Root/DialoguePanel/VBox/Speaker") as Label
	check(speaker.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "M01 dialogue speaker uses Bebas Neue")
	var choices := dialogue.get_node("Root/DialoguePanel/VBox/Choices") as VBoxContainer
	check(choices.get_child_count() == 2, "M01 decision UI presents both authored choices")
	var choice_surface_tap := InputEventMouseButton.new()
	choice_surface_tap.button_index = MOUSE_BUTTON_LEFT
	choice_surface_tap.pressed = true
	dialogue._on_panel_gui_input(choice_surface_tap)
	check(dialogue.has_choices(), "tapping the modal choice plate cannot dismiss an unresolved decision")
	if choices.get_child_count() > 0:
		var first_choice := choices.get_child(0) as Button
		check(first_choice.custom_minimum_size.y == 56.0, "M01 choice target minimum height is 56 logical pixels")
		check(first_choice.get_theme_font("font").resource_path.ends_with("Inter-Variable.ttf"), "M01 choice text uses Inter")
	var m01_dialogue_line := dialogue.get_node("Root/DialoguePanel/VBox/Line") as Label
	check(m01_dialogue_line.get_theme_font_size("font_size") == 22, "M01 dialogue body is 22 logical pixels")

	var subtitles := CanvasLayer.new()
	subtitles.set_script(load("res://scripts/cinematic_subtitles.gd"))
	root.add_child(subtitles)
	await process_frame
	subtitles.show_cue(
		"MARCUS",
		"Ẹ̀yin, the courier uses this road every Tuesday after the market closes. Stay near the van, but keep outside the driver's mirrors; if he notices you, let him go and return to the last safe checkpoint."
	)
	var sub_speaker := subtitles.get("_speaker") as Label
	var sub_line := subtitles.get("_line") as Label
	var hint := subtitles.get("_hint") as Label
	check(sub_speaker.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "cinematic speaker uses Bebas Neue")
	check(sub_line.get_theme_font_size("font_size") == 30, "cinematic subtitle line is 30 logical pixels")
	check(hint.get_theme_font_size("font_size") == 18, "cinematic subtitle hint is 18 logical pixels")
	check(sub_line.text.contains("Ẹ̀yin"), "Yoruba subtitle text survives in the active label")
	await process_frame
	var subtitle_plate := subtitles.get("_plate") as PanelContainer
	print("SUBTITLE_LAYOUT default viewport=%s plate=%s" % [root.get_viewport().get_visible_rect().size, subtitle_plate.get_global_rect()])
	var subtitle_style := subtitle_plate.get_theme_stylebox("panel") as StyleBoxFlat
	var worst_case_backdrop := Color(
		subtitle_style.bg_color.r * subtitle_style.bg_color.a + 1.0 - subtitle_style.bg_color.a,
		subtitle_style.bg_color.g * subtitle_style.bg_color.a + 1.0 - subtitle_style.bg_color.a,
		subtitle_style.bg_color.b * subtitle_style.bg_color.a + 1.0 - subtitle_style.bg_color.a,
	)
	var minimum_text_contrast := 100.0
	for label in [sub_speaker, sub_line, hint]:
		minimum_text_contrast = minf(minimum_text_contrast, contrast_ratio(label.get_theme_color("font_color"), worst_case_backdrop))
	print("SUBTITLE_CONTRAST worst-case-white minimum=%.2f:1" % minimum_text_contrast)
	check(minimum_text_contrast >= 4.5, "cinematic text maintains at least 4.5:1 contrast over a worst-case white scene")
	check(control_inside_viewport(subtitle_plate), "cinematic subtitle background stays inside the default 1280x720 viewport")
	check(control_inside_viewport(sub_speaker) and control_inside_viewport(sub_line) and control_inside_viewport(hint), "cinematic speaker, Yoruba subtitle and hint fit the default viewport")
	check(subtitle_plate.get_global_rect().encloses(hint.get_global_rect()), "cinematic hint remains over the subtitle contrast plate")
	root.size = Vector2i(812, 375)
	await process_frame
	await process_frame
	hud._apply_typography()
	dialogue._apply_typography()
	print("RESPONSIVE_UI window=%s visible=%s" % [root.get_window().size, root.get_viewport().get_visible_rect().size])
	var objective_list := hud_root.get_node("ObjectivePanel/VBox/ObjectiveList") as RichTextLabel
	var visible_size := root.get_viewport().get_visible_rect().size
	var screen_scale := minf(root.get_window().size.x / visible_size.x, root.get_window().size.y / visible_size.y)
	check(float(objective_list.get_theme_font_size("normal_font_size")) * screen_scale >= 16.0, "M01 objective text reaches a 16 px on-screen mobile minimum")
	check(float(m01_dialogue_line.get_theme_font_size("font_size")) * screen_scale >= 18.0, "M01 dialogue body reaches an 18 px on-screen mobile minimum")
	var dialogue_hint := dialogue.get_node("Root/DialoguePanel/VBox/Hint") as Label
	check(float(dialogue_hint.get_theme_font_size("font_size")) * screen_scale >= 16.0, "M01 continue hint reaches a 16 px on-screen mobile minimum")
	print("SUBTITLE_LAYOUT 812x375 viewport=%s plate=%s" % [root.get_viewport().get_visible_rect().size, subtitle_plate.get_global_rect()])
	check(control_inside_viewport(subtitle_plate), "cinematic subtitle background stays inside the 812x375 landscape layout")
	check(control_inside_viewport(sub_speaker) and control_inside_viewport(sub_line) and control_inside_viewport(hint), "cinematic speaker, Yoruba subtitle and hint fit the landscape layout")
	check(subtitle_plate.get_global_rect().encloses(hint.get_global_rect()), "cinematic hint remains over the plate in landscape")
	for panel_name in ["ObjectivePanel", "EvidencePanel", "HealthPanel"]:
		check(control_inside_viewport(hud_root.get_node(panel_name) as Control), "M01 %s fits the 812x375 landscape layout" % panel_name)
	check(control_inside_viewport(dialogue_panel), "M01 dialogue panel fits the 812x375 landscape layout")
	check(not objective_panel.visible and not hud_root.get_node("EvidencePanel").visible and not health_panel.visible,
		"M01 compact HUD yields the 812x375 landscape viewport to modal dialogue")
	for choice in choices.get_children():
		check(control_inside_viewport(choice as Control), "M01 choice button fits the 812x375 landscape layout")
	root.size = Vector2i(390, 844)
	await process_frame
	await process_frame
	hud._apply_typography()
	dialogue._apply_typography()
	var evidence_panel := hud_root.get_node("EvidencePanel") as Control
	print("PORTRAIT_HUD objective=%s evidence=%s health=%s viewport=%s" % [
		objective_panel.get_global_rect(), evidence_panel.get_global_rect(), health_panel.get_global_rect(),
		root.get_viewport().get_visible_rect()])
	check(control_inside_viewport(objective_panel) and control_inside_viewport(evidence_panel)
		and control_inside_viewport(health_panel), "M01 portrait objective and status cards fit 390x844")
	check(not objective_panel.get_global_rect().intersects(evidence_panel.get_global_rect())
		and not objective_panel.get_global_rect().intersects(health_panel.get_global_rect()),
		"M01 portrait objective card has clear separation from evidence and health")
	check(not evidence_panel.get_global_rect().intersects(health_panel.get_global_rect()),
		"M01 portrait evidence and health share a non-overlapping status row")
	check(not objective_panel.visible and not evidence_panel.visible and not health_panel.visible,
		"M01 portrait HUD remains hidden behind modal dialogue")
	var touch_controls: Node = m01.get_node("Touch")
	touch_controls.set_enabled(true)
	touch_controls._layout_controls()
	var touch_root := touch_controls.get_node("TouchRoot") as Control
	for control_name in ["StickBase", "StickKnob", "Btn_attack", "Btn_interact", "Btn_jump", "Btn_run"]:
		check(control_inside_viewport(touch_root.get_node(control_name) as Control),
			"M01 portrait touch control %s stays inside 390x844" % control_name)
	var portrait_hint := dialogue.get_node("Root/DialoguePanel/VBox/Hint") as Label
	check(portrait_hint.text == "Tap a choice", "compact decision hint explains touch selection")
	dialogue._pick("ui_smoke_choice")
	dialogue.say("Marcus", "First tap advances one line.")
	dialogue.say("Marcus", "Second tap advances the next line.")
	await process_frame
	var continue_tap := InputEventMouseButton.new()
	continue_tap.button_index = MOUSE_BUTTON_LEFT
	continue_tap.pressed = true
	dialogue._on_panel_gui_input(continue_tap)
	var emulated_touch := InputEventScreenTouch.new()
	emulated_touch.pressed = true
	dialogue._on_panel_gui_input(emulated_touch)
	check(dialogue.is_active() and dialogue.line_label.text == "Second tap advances the next line.",
		"one compact-UI tap advances only one queued dialogue line")
	await create_timer(0.09).timeout
	dialogue._on_panel_gui_input(emulated_touch)
	check(not dialogue.is_active(), "a subsequent touch advances the next ordinary dialogue line")
	root.size = Vector2i(1280, 720)

	m01.queue_free()
	subtitles.queue_free()
	await process_frame
	var m02_path := "res://scenes/ashfield_m02.tscn"
	if ResourceLoader.exists(m02_path):
		var campaign = root.get_node_or_null("CampaignState")
		if campaign:
			campaign.save_path = "user://typography_m02_%s.json" % str(Time.get_ticks_usec())
			campaign.temp_path = campaign.save_path + ".tmp"
			campaign.backup_path = campaign.save_path + ".bak"
			campaign.reset_fresh()
			campaign.state.campaign.completed_missions.append("M01_THE_EMPTY_ROOM")
			campaign.save_game()
		var m02 := (load(m02_path) as PackedScene).instantiate()
		root.add_child(m02)
		await process_frame
		await process_frame
		var m02_title := m02.get_node("World/HUD/Root/ObjectivePanel/VBox/MissionTitle") as Label
		check(m02_title.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "M02 mission title uses Bebas Neue")
		check(m02_title.get_theme_font_size("font_size") == 36, "M02 mission title shares the 36 px hierarchy")
		check(m02.get_node_or_null("World/Dialogue") != null, "M02 uses the shared M01 dialogue and decision UI")
		m02.queue_free()
		await process_frame
	else:
		print("SKIP: optional M02 Ashfield scene is not present in this project branch")
	print("TYPOGRAPHY INTEGRATION RESULT: failures=%d" % failures)
	quit(1 if failures else 0)
