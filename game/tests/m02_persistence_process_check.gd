extends SceneTree
## A separate Godot process verifies that M02's real saved choice, evidence and completion survive exit.


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("M02 persistence check requires the campaign save path")
		quit(2)
		return
	var campaign = root.get_node("CampaignState")
	campaign.save_path = args[0]
	campaign.temp_path = args[0] + ".tmp"
	campaign.backup_path = args[0] + ".bak"
	var loaded: bool = campaign.load_game()
	var mags_choice: Dictionary = campaign.state.choices.get("M01_THE_EMPTY_ROOM:mags", {})
	var ok: bool = (
		loaded
		and campaign.state.campaign.completed_missions.has("M02_THE_COLLECTION_ROUTE")
		and mags_choice.get("option_id", "") == "expose_mags"
		and int(campaign.state.world_flags.get("local_heat", 0)) == 1
		and campaign.state.choices.has("M02_THE_COLLECTION_ROUTE:ledger")
		and campaign.state.evidence.has("m02_paper_ledger")
		and campaign.state.evidence.has("m01_receipt")
		and bool(campaign.state.world_flags.get("m02_ledger_seized_quietly", false))
		and int(campaign.state.world_flags.get("local_heat", 0)) > 0
	)
	if ok:
		print(
			"M02 PROCESS PASS: completion, choice, consequences and M01/M02 evidence survived restart"
		)
	else:
		push_error(
			"M02 PROCESS FAIL: saved campaign is missing the completed route, choice, consequence or evidence"
		)
	quit(0 if ok else 1)
