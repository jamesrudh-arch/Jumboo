extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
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
	var title := m01.get_node("HUD/Root/ObjectivePanel/VBox/MissionTitle") as Label
	check(title.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "M01 mission title uses Bebas Neue")
	check(title.get_theme_font_size("font_size") == 36, "M01 mission title size is 36 logical pixels")
	var dialogue := m01.get_node("Dialogue")
	while dialogue.is_active():
		dialogue._advance()
	dialogue.ask("Mags", "The van comes Tuesdays.", [{"id": "protect", "text": "Keep her name out of it"}, {"id": "expose", "text": "Tell the collectors"}])
	await process_frame
	await process_frame
	var speaker := dialogue.get_node("Root/DialoguePanel/VBox/Speaker") as Label
	check(speaker.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "M01 dialogue speaker uses Bebas Neue")
	var choices := dialogue.get_node("Root/DialoguePanel/VBox/Choices") as VBoxContainer
	check(choices.get_child_count() == 2, "M01 decision UI presents both authored choices")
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
	subtitles.show_cue("MARCUS", "Ẹ̀yin, this route is watched.")
	var sub_speaker := subtitles.get("_speaker") as Label
	var sub_line := subtitles.get("_line") as Label
	var hint := subtitles.get("_hint") as Label
	check(sub_speaker.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "cinematic speaker uses Bebas Neue")
	check(sub_line.get_theme_font_size("font_size") == 30, "cinematic subtitle line is 30 logical pixels")
	check(hint.get_theme_font_size("font_size") == 18, "cinematic subtitle hint is 18 logical pixels")
	check(sub_line.text.contains("Ẹ̀yin"), "Yoruba subtitle text survives in the active label")

	m01.queue_free()
	subtitles.queue_free()
	await process_frame
	var campaign = root.get_node_or_null("CampaignState")
	if campaign:
		campaign.save_path = "user://typography_m02_%s.json" % str(Time.get_ticks_usec())
		campaign.temp_path = campaign.save_path + ".tmp"
		campaign.backup_path = campaign.save_path + ".bak"
		campaign.reset_fresh()
		campaign.state.campaign.completed_missions.append("M01_THE_EMPTY_ROOM")
		campaign.save_game()
	var m02 := (load("res://scenes/ashfield_m02.tscn") as PackedScene).instantiate()
	root.add_child(m02)
	await process_frame
	await process_frame
	var m02_title := m02.get_node("World/HUD/Root/ObjectivePanel/VBox/MissionTitle") as Label
	check(m02_title.get_theme_font("font").resource_path.ends_with("BebasNeue-Regular.ttf"), "M02 mission title uses Bebas Neue")
	check(m02_title.get_theme_font_size("font_size") == 36, "M02 mission title shares the 36 px hierarchy")
	check(m02.get_node_or_null("World/Dialogue") != null, "M02 uses the shared M01 dialogue and decision UI")
	m02.queue_free()
	await process_frame
	print("TYPOGRAPHY INTEGRATION RESULT: failures=%d" % failures)
	quit(1 if failures else 0)
