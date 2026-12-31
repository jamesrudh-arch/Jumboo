extends SceneTree

var SavePaths: Node
## Must be launched by tools/testing/run_isolated_godot_test.py, before any fixture is loaded.

var failures := 0


func check(ok: bool, label: String) -> void:
	print("SAVEPATH %s %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1


func _initialize() -> void:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("SAVEPATH BLOCKED: test process has no validated isolated root")
		quit(86)
		return
	var path: String = SavePaths.path("save-path-check/campaign.json")
	var root_path: String = SavePaths.test_root_path().path_join("saves")
	check(not path.is_empty() and path.begins_with(root_path.path_join("")), "save_path_is_inside_unique_test_root")
	check(SavePaths.is_safe_path(path), "isolated_path_is_accepted")
	check(not SavePaths.is_safe_path("user://campaign_save.json"), "normal_user_path_is_rejected_in_test_mode")
	check(SavePaths.path("../escape.json").is_empty(), "path_traversal_is_rejected")
	var payload := {"version":1,"test":"save-load-delete","nonce":SavePaths.run_id}
	check(SavePaths.write_json_atomic(path,payload), "isolated_atomic_save_created")
	var loaded: Variant = SavePaths.load_json(path)
	check(loaded is Dictionary and String(loaded.get("nonce",""))==SavePaths.run_id, "isolated_save_load_round_trip")
	check(SavePaths.delete_file(path), "isolated_save_and_backup_deleted")
	check(not FileAccess.file_exists(path), "isolated_save_deleted_without_recursive_cleanup")
	var external_guard := OS.get_environment("LEVERAGE_TEST_OUTSIDE_GUARD")
	check(not external_guard.is_empty() and not SavePaths.is_safe_path(external_guard), "outside-guard-path-is-rejected")
	check(not SavePaths.delete_file(external_guard), "cleanup-refuses-path-outside-test-root")
	var linked_guard: String = SavePaths.path("linked-outside-guard.json")
	check(FileAccess.file_exists(linked_guard), "test-root-symlink-fixture-present")
	check(SavePaths.delete_file(linked_guard), "cleanup-unlinks-in-root-symlink-without-recursing")
	check(not FileAccess.file_exists(linked_guard), "test-root-symlink-removed")
	if OS.get_environment("LEVERAGE_TEST_FAILPOINT")=="partial-atomic-write":
		var interrupted_path: String = SavePaths.path("interrupted-save.json")
		check(SavePaths.write_json_atomic(interrupted_path,{"marker":"pre-interruption"}), "atomic-target-seeded-before-kill")
		SavePaths.write_json_atomic(interrupted_path,{"marker":"replacement","payload":"x".repeat(2_000_000)})
		printerr("SAVEPATH FAIL: parent did not terminate during partial write")
		quit(91)
		return
	print("SAVEPATH RESULT %s failures=%d" % ["PASS" if failures==0 else "FAIL", failures])
	quit(0 if failures==0 else 1)
