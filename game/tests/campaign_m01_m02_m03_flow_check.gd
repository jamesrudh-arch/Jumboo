extends SceneTree

var SavePaths: Node
## Focused transition check for the new playable M01 -> M02 -> M03 continuation path.
## User campaign/checkpoint files are backed up in memory and restored verbatim.

var SAVES: Array[String] = []
var originals := {}
var failures := 0


func _check(ok: bool, label: String) -> void:
	print("FLOW %s %s" % ["PASS" if ok else "FAIL", label])
	if not ok: failures += 1


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("FLOW BLOCKED: isolated test root missing")
		quit(86)
		return
	SAVES=[SavePaths.path("campaign_save.json"),SavePaths.path("m01_checkpoint.json"),SavePaths.path("m03_checkpoint.json")]
	for path in SAVES:
		var exists := FileAccess.file_exists(path)
		originals[path]={"exists":exists,"contents":FileAccess.get_file_as_string(path) if exists else ""}
		if exists: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var m01_scene := (load("res://scenes/ashfield.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(m01_scene)
	current_scene=m01_scene
	await process_frame;await process_frame;await process_frame
	var m01:Node=m01_scene.get_node("Mission")
	var runtime:Node=m01_scene.get_node("MissionRuntime")
	runtime.begin(1)
	for i in runtime.objectives_for(1).size():runtime.complete_objective(1,i)
	runtime.record_decision(1,"protect_mags")
	m01.call("_finish_mission")
	var continue_m01:Button=m01_scene.get_node("M01CampaignContinue/ContinueToM02")
	_check(continue_m01.visible,"M01 completion shows continue-to-M02")
	continue_m01.pressed.emit()
	await process_frame;await process_frame;await process_frame;await process_frame
	var m02_scene:=current_scene as Node3D
	var m02:Node=m02_scene.get_node("Mission")
	var m02_runtime:Node=m02_scene.get_node("MissionRuntime")
	_check(bool(m02_runtime.completed.get(1,false)),"M01 -> M02 preserves completed campaign prerequisite")
	m02_runtime.begin(2)
	for i in m02_runtime.objectives_for(2).size():m02_runtime.complete_objective(2,i)
	m02_runtime.record_decision(2,"quiet_seizure")
	m02.set("_done", [true, true, true, true])
	m02.set("_decision","quiet_seizure")
	m02.call("_complete_ledger_intercept")
	if OS.get_environment("LEVERAGE_TEST_HANG_AFTER_M02_SAVE")=="1":
		print("CAMPAIGN_TIMEOUT_FAILPOINT: M02 save committed in isolated test root; awaiting parent kill")
		while true: OS.delay_msec(250)
	var continue_m02:Button=m02.get("_continue_button")
	_check(is_instance_valid(continue_m02) and continue_m02.visible,"M02 completion shows continue-to-M03")
	m02.call("_continue_to_m03")
	await process_frame;await process_frame;await process_frame;await process_frame
	var m03_scene:=current_scene as Node3D
	var m03:Node=m03_scene.get_node("Mission")
	_check(not bool(m03.get("_blocked")) and String(m03_scene.name)=="AshfieldM03",
		"M02 -> M03 enters the campaign-accessible M03 production scene")
	for path in SAVES:
		var original:Dictionary=originals[path]
		if bool(original.exists):
			var f:=FileAccess.open(path,FileAccess.WRITE)
			f.store_string(String(original.contents));f.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("CAMPAIGN FLOW RESULT %s failures=%d"%["PASS" if failures==0 else "FAIL",failures])
	quit(0 if failures==0 else 1)
