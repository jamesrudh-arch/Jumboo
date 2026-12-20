extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("run_test")


func check(condition: bool, label: String) -> void:
	if condition:
		print("OPENING_TO_GAMEPLAY PASS: " + label)
	else:
		failures += 1
		push_error("OPENING_TO_GAMEPLAY FAIL: " + label)


func run_test() -> void:
	var suffix := str(Time.get_ticks_usec())
	var campaign = root.get_node_or_null("CampaignState")
	if campaign:
		campaign.save_path = "user://opening_to_gameplay_%s.json" % suffix
		campaign.temp_path = campaign.save_path + ".tmp"
		campaign.backup_path = campaign.save_path + ".bak"
		campaign.reset_fresh()
		campaign.save_game()

	var main = load("res://main.tscn").instantiate()
	main.studio_duration = 0.01
	main.title_duration = 0.01
	main.establishing_duration = 0.0
	main.gameplay_checkpoint_override = "user://opening_to_gameplay_m01_%s.json" % suffix
	root.add_child(main)
	var ashfield: Node = null
	for _frame in 7200:
		await process_frame
		ashfield = main.get_node_or_null("Ashfield")
		if ashfield != null:
			break
	if ashfield == null and is_instance_valid(main.call_scene):
		var pending = main.call_scene
		var animation_position := -1.0
		if pending.conversation_animation:
			animation_position = pending.conversation_animation.current_animation_position
		print("OPENING_TO_GAMEPLAY DEBUG phase=%s error=%s conversation_position=%.2f" % [
			str(pending.phase), str(pending.error_message), animation_position
		])
	check(ashfield != null, "completed approved opening call enters the Ashfield M01 scene")
	if ashfield:
		for _frame in 4:
			await process_frame
		check(ashfield.get_node_or_null("Player") != null, "opening transition instantiates the playable player")
		check(ashfield.get_node_or_null("Mission") != null, "opening transition starts the integrated M01 mission")
		check(
			str(ashfield.get_node("Mission").phase) in ["search_home", "reconstruct_route"],
			"first visible objective is active after the call"
		)
	main.queue_free()
	await process_frame
	print("OPENING_TO_GAMEPLAY RESULT failures=%d" % failures)
	quit(1 if failures else 0)
