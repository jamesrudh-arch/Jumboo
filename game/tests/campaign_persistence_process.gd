extends SceneTree

const CampaignStateScript = preload("res://campaign/campaign_state.gd")
const SAVE_PATH := "user://campaign_cross_process_smoke.json"


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Expected one mode: write or read")
		quit(2)
		return
	var state = CampaignStateScript.new()
	state.save_path = SAVE_PATH
	state.temp_path = SAVE_PATH + ".tmp"
	state.backup_path = SAVE_PATH + ".bak"
	root.add_child(state)
	match args[0]:
		"write":
			state.reset_fresh()
			var required: Array[String] = ["search_home", "reconstruct_route"]
			var ok := state.begin_mission("M01_THE_EMPTY_ROOM", [], required)
			ok = ok and state.set_mission_objective(
				"M01_THE_EMPTY_ROOM", "search_home", true, {"evidence": "phone_record"}
			)
			ok = ok and state.commit_choice(
				"M01_THE_EMPTY_ROOM:mags", "protect_mags", {"m01_mags_protected": true}
			)
			if not ok:
				push_error("Cross-process fixture could not be saved")
				quit(1)
				return
			print("CAMPAIGN_PROCESS WRITE PASS")
			quit(0)
		"read":
			var loaded := state.load_game()
			var mission: Dictionary = state.state.missions.get("M01_THE_EMPTY_ROOM", {})
			var objective: Dictionary = mission.get("objectives", {}).get("search_home", {})
			var choice: Dictionary = state.state.choices.get("M01_THE_EMPTY_ROOM:mags", {})
			var ok := loaded
			ok = ok and state.state.campaign.active_mission == "M01_THE_EMPTY_ROOM"
			ok = ok and bool(objective.get("complete", false))
			ok = ok and choice.get("option_id", "") == "protect_mags"
			ok = ok and bool(state.state.world_flags.get("m01_mags_protected", false))
			if not ok:
				push_error("Cross-process save did not restore mission progress, choice, and consequence")
				quit(1)
				return
			print("CAMPAIGN_PROCESS READ PASS")
			quit(0)
		_:
			push_error("Unknown mode: " + args[0])
			quit(2)
