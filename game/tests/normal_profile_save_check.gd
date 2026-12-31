extends SceneTree
## Verifies normal user:// semantics in an isolated XDG profile, never in the owner's normal profile.

var SavePaths: Node
var failures := 0


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if SavePaths == null or not SavePaths.assert_isolated_context() or SavePaths.normal_test_profile != true:
		printerr("NORMAL PROFILE BLOCKED: this fixture requires the parent-created isolated normal profile")
		quit(86)
		return
	await process_frame
	var path: String = SavePaths.path("campaign_save.json")
	var runtime_script = load("res://scripts/mission_runtime.gd")
	var mode := OS.get_cmdline_user_args()
	if mode.has("--create"):
		var writer: Node = runtime_script.new()
		root.add_child(writer)
		writer.ensure_loaded()
		writer.begin(1)
		for i in writer.objectives_for(1).size(): writer.complete_objective(1,i)
		writer.record_decision(1,"isolated_normal_profile")
		writer.finish(1)
		writer.flags["isolation_probe"] = SavePaths.run_id
		var saved: bool = writer.save_to(path)
		print("NORMAL_PROFILE %s new normal-mode save persisted at user:// inside isolated XDG" % ["PASS" if saved else "FAIL"])
		quit(0 if saved else 1)
		return
	if mode.has("--verify"):
		var reader: Node = runtime_script.new()
		root.add_child(reader)
		reader.ensure_loaded()
		var loaded: bool = reader.load_from(path)
		var correct: bool = loaded and bool(reader.completed.get(1,false)) \
			and String(reader.decisions.get(1,""))=="isolated_normal_profile" \
			and String(reader.flags.get("isolation_probe",""))==SavePaths.run_id
		print("NORMAL_PROFILE %s fresh-process normal-mode load restored the exact isolated save loaded=%s completed=%s decisions=%s probe=%s expected_probe=%s path=%s" % [
			"PASS" if correct else "FAIL",str(loaded),str(reader.completed),str(reader.decisions),
			str(reader.flags.get("isolation_probe","")),SavePaths.run_id,path])
		var removed: bool = correct and SavePaths.delete_file(path)
		print("NORMAL_PROFILE %s isolated normal-mode test save removed by file-scoped API" % ["PASS" if removed else "FAIL"])
		quit(0 if correct and removed else 1)
		return
	printerr("NORMAL_PROFILE FAIL expected --create or --verify")
	quit(2)
