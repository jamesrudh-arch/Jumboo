extends Node
## Single save-path authority. Test runs must receive a unique, parent-created root before Godot starts.
## The launcher redirects XDG_DATA_HOME as a second independent barrier for every legacy user:// call.

const TEST_MODE_ENV := "LEVERAGE_TEST_MODE"
const TEST_BASE_ENV := "LEVERAGE_TEST_BASE"
const TEST_ROOT_ENV := "LEVERAGE_TEST_ROOT"
const TEST_ID_ENV := "LEVERAGE_TEST_RUN_ID"
const PROBE_ENV := "LEVERAGE_SAVE_PATH_PROBE"
const NORMAL_PROFILE_ENV := "LEVERAGE_NORMAL_TEST_PROFILE"
const MARKER := ".leverage-test-root.json"

var test_mode := false
var valid := false
var test_root := ""
var test_base := ""
var run_id := ""
var probe_only := false
var normal_test_profile := false
var validation_error := ""


func _init() -> void:
	probe_only = OS.get_environment(PROBE_ENV) == "1"
	test_mode = OS.get_environment(TEST_MODE_ENV) == "1"
	normal_test_profile = OS.get_environment(NORMAL_PROFILE_ENV) == "1"
	if probe_only:
		valid = true
		return
	if test_mode:
		_validate_test_root()
	elif normal_test_profile:
		_validate_normal_test_profile()
	else:
		# Headless and --script sessions are automated or diagnostic contexts. Refuse to let them
		# quietly use the player's ordinary user:// namespace when the isolated launcher is omitted.
		var args := OS.get_cmdline_args()
		if DisplayServer.get_name() == "headless" or args.has("--script"):
			validation_error = "headless/script run requires the isolated-test launcher"
			valid = false
		else:
			valid = true


func _enter_tree() -> void:
	if not valid and not probe_only:
		push_error("SavePaths blocked unsafe startup: " + validation_error)
		get_tree().quit(86)


func _validate_test_root() -> void:
	test_base = OS.get_environment(TEST_BASE_ENV).simplify_path()
	test_root = OS.get_environment(TEST_ROOT_ENV).simplify_path()
	run_id = OS.get_environment(TEST_ID_ENV)
	if test_base.is_empty() or test_root.is_empty() or run_id.is_empty():
		validation_error = "test mode requires base, unique root, and run ID"
		return
	if not test_base.is_absolute_path() or not test_root.is_absolute_path():
		validation_error = "test base/root must be absolute filesystem paths"
		return
	if test_root == test_base or not test_root.begins_with(test_base.path_join("")):
		validation_error = "test root is not a strict child of its permitted base"
		return
	if not DirAccess.dir_exists_absolute(test_root):
		validation_error = "parent-created test root does not exist"
		return
	var marker_path := test_root.path_join(MARKER)
	if not FileAccess.file_exists(marker_path):
		validation_error = "test-root marker is missing"
		return
	var marker = JSON.parse_string(FileAccess.get_file_as_string(marker_path))
	if not marker is Dictionary or String(marker.get("run_id", "")) != run_id \
			or String(marker.get("root", "")).simplify_path() != test_root \
			or String(marker.get("base", "")).simplify_path() != test_base:
		validation_error = "test-root marker does not match this process's run identity"
		return
	var xdg := OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not xdg.begins_with(test_root.path_join("xdg")):
		validation_error = "XDG_DATA_HOME is not under this isolated test root"
		return
	valid = true


func _validate_normal_test_profile() -> void:
	test_base = OS.get_environment(TEST_BASE_ENV).simplify_path()
	test_root = OS.get_environment(TEST_ROOT_ENV).simplify_path()
	run_id = OS.get_environment(TEST_ID_ENV)
	if not test_base.is_absolute_path() or not test_root.is_absolute_path() or run_id.is_empty():
		validation_error = "isolated normal profile requires absolute base/root and run ID"
		return
	if test_root == test_base or not test_root.begins_with(test_base.path_join("")):
		validation_error = "isolated normal profile root is outside its permitted base"
		return
	var marker_path := test_root.path_join(MARKER)
	if not DirAccess.dir_exists_absolute(test_root) or not FileAccess.file_exists(marker_path):
		validation_error = "isolated normal profile root/marker is missing"
		return
	var marker = JSON.parse_string(FileAccess.get_file_as_string(marker_path))
	if not marker is Dictionary or String(marker.get("run_id", "")) != run_id:
		validation_error = "isolated normal profile marker does not match this process"
		return
	var xdg := OS.get_environment("XDG_DATA_HOME").simplify_path()
	if xdg != test_root.path_join("xdg-normal"):
		validation_error = "normal-mode test profile XDG path is outside its isolated root"
		return
	valid = true


func assert_test_context() -> bool:
	return test_mode and valid and not probe_only


func assert_isolated_context() -> bool:
	return valid and not probe_only and (test_mode or normal_test_profile)


func require_valid() -> bool:
	if valid and not probe_only:
		return true
	push_error("SavePaths refused operation: " + validation_error)
	return false


func path(relative_name: String) -> String:
	if not require_valid():
		return ""
	if relative_name.is_empty() or relative_name.is_absolute_path() or relative_name.contains("://"):
		push_error("SavePaths refused non-relative save name")
		return ""
	var normalized := relative_name.replace("\\", "/").simplify_path()
	if normalized.begins_with("../") or normalized == ".." or normalized.begins_with("/"):
		push_error("SavePaths refused traversal save name: " + relative_name)
		return ""
	if not test_mode and normalized.contains("/"):
		push_error("SavePaths normal profile only accepts top-level save files")
		return ""
	if test_mode:
		var save_root := test_root.path_join("saves")
		if not DirAccess.dir_exists_absolute(save_root):
			var err := DirAccess.make_dir_recursive_absolute(save_root)
			if err != OK:
				push_error("SavePaths cannot create isolated save root: " + str(err))
				return ""
		return save_root.path_join(normalized)
	return "user://" + normalized


func is_safe_path(path_value: String) -> bool:
	if not require_valid() or path_value.is_empty():
		return false
	if test_mode:
		if path_value.begins_with("user://") or not path_value.is_absolute_path():
			return false
		var absolute := path_value.simplify_path()
		return absolute.begins_with(test_root.path_join("saves/"))
	if not path_value.begins_with("user://"):
		return false
	var relative := path_value.substr("user://".length()).replace("\\", "/").simplify_path()
	if relative.is_empty() or relative == ".." or relative.begins_with("../") or relative.contains("/"):
		return false
	var absolute := _absolute(path_value).simplify_path()
	var user_root := ProjectSettings.globalize_path("user://").simplify_path()
	return absolute.begins_with(user_root.path_join(""))


func load_json(path_value: String) -> Variant:
	if not is_safe_path(path_value):
		push_error("SavePaths refused unsafe load path: " + path_value)
		return null
	for candidate in [path_value, path_value + ".prev"]:
		if not FileAccess.file_exists(candidate):
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(candidate))
		if parsed is Dictionary:
			return parsed
	return null


func write_json_atomic(path_value: String, payload: Dictionary) -> bool:
	if not is_safe_path(path_value):
		push_error("SavePaths refused unsafe write path: " + path_value)
		return false
	var absolute := _absolute(path_value)
	var parent := absolute.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		if DirAccess.make_dir_recursive_absolute(parent) != OK:
			return false
	var text := JSON.stringify(payload)
	var nonce := "%s-%s" % [str(Time.get_ticks_usec()), str(randi())]
	var temporary := absolute + ".tmp-" + nonce
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	var failpoint := OS.get_environment("LEVERAGE_TEST_FAILPOINT")
	if test_mode and failpoint == "partial-atomic-write" and path_value.ends_with("interrupted-save.json") and FileAccess.file_exists(absolute):
		var midpoint := maxi(1, text.length() / 2)
		file.store_string(text.substr(0, midpoint))
		file.flush()
		file.close()
		print("SAVE_PATH_FAILPOINT partial atomic temp is open; parent may terminate this process")
		while true:
			OS.delay_msec(250)
	file.store_string(text)
	file.flush()
	file.close()
	var previous := absolute + ".prev"
	if FileAccess.file_exists(absolute):
		if FileAccess.file_exists(previous):
			if not _remove_safe_file(previous):
				_remove_safe_file(temporary)
				return false
		if DirAccess.rename_absolute(absolute, previous) != OK:
			_remove_safe_file(temporary)
			return false
	if DirAccess.rename_absolute(temporary, absolute) != OK:
		if FileAccess.file_exists(previous):
			DirAccess.rename_absolute(previous, absolute)
		_remove_safe_file(temporary)
		return false
	return true


func delete_file(path_value: String) -> bool:
	if not is_safe_path(path_value):
		push_error("SavePaths refused unsafe delete path: " + path_value)
		return false
	var ok := true
	for candidate in [path_value, path_value + ".prev"]:
		if FileAccess.file_exists(candidate) and not _remove_safe_file(_absolute(candidate)):
			ok = false
	return ok


func test_root_path() -> String:
	return test_root if test_mode and valid else ""


func _absolute(path_value: String) -> String:
	return ProjectSettings.globalize_path(path_value) if path_value.begins_with("user://") else path_value


func _remove_safe_file(absolute_path: String) -> bool:
	if test_mode:
		var normalized := absolute_path.simplify_path()
		if not normalized.begins_with(test_root.path_join("saves/")):
			push_error("SavePaths blocked cleanup outside the test save root")
			return false
	return DirAccess.remove_absolute(absolute_path) == OK
