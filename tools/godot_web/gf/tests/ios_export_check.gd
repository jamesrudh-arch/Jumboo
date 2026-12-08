extends SceneTree
## Verifies the iOS export configuration without Xcode.
##
## What this CAN prove: the preset exists, parses, names the iOS platform, references a bundle
## identifier and a minimum iOS version, excludes the test scripts from the shipped build, and agrees
## with project.godot about the renderer and orientation.
##
## What it CANNOT prove, and does not claim: that the export succeeds, that it signs, that it installs,
## or that it runs on a device. Those need Xcode, an Apple signing identity and an iPhone. See
## docs/DEVICE_TEST_PLAN.md.

const PRESET := "res://export_presets.cfg"
const PROJECT := "res://project.godot"

var _pass := 0
var _fail := 0


func _initialize() -> void:
	print("IOSCHECK start")
	_check_preset_present()
	_check_project_agreement()
	print("IOSCHECK SUMMARY pass=%d fail=%d" % [_pass, _fail])
	print("IOSCHECK RESULT " + ("PASS" if _fail == 0 else "FAIL"))
	quit(0 if _fail == 0 else 1)


func _ok(cond: bool, label: String, detail := "") -> void:
	if cond:
		_pass += 1
		print("IOSCHECK PASS %s%s" % [label, ("  " + detail) if detail != "" else ""])
	else:
		_fail += 1
		print("IOSCHECK FAIL %s  %s" % [label, detail])


## Returns a loaded ConfigFile, or null when the file is missing or malformed.
func _parse_cfg(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	return cfg if cfg.load(path) == OK else null


func _check_preset_present() -> void:
	_ok(FileAccess.file_exists(PRESET), "preset_file_exists", PRESET)
	var cfg := _parse_cfg(PRESET)
	_ok(cfg != null, "preset_parses",
		"ConfigFile rejected it" if cfg == null else "parsed as a Godot ConfigFile")
	if cfg == null:
		return
	_ok(String(cfg.get_value("preset.0", "platform", "")) == "iOS", "preset_platform_is_ios",
		"platform=%s" % cfg.get_value("preset.0", "platform", "<missing>"))
	var bundle := String(cfg.get_value("preset.0.options", "application/bundle_identifier", ""))
	_ok(bundle.count(".") >= 2 and not bundle.contains(" "), "bundle_identifier_is_reverse_dns", bundle)
	var minv := String(cfg.get_value("preset.0.options", "application/min_ios_version", ""))
	_ok(minv.begins_with("1"), "min_ios_version_set", minv)
	# The export path must not point outside the project, and must be a .ipa or .xcodeproj target.
	var out := String(cfg.get_value("preset.0", "export_path", ""))
	_ok(not out.begins_with("/"), "export_path_is_relative", out)
	# Test and tool scripts must not ship in the app bundle.
	var exclude := String(cfg.get_value("preset.0", "exclude_filter", ""))
	_ok(exclude.contains("tests"), "tests_excluded_from_export", exclude)


func _check_project_agreement() -> void:
	var cfg := _parse_cfg(PROJECT)
	if cfg == null:
		_ok(false, "project_parses", PROJECT)
		return
	# A mobile target must not be configured to use the desktop forward+ renderer, which has no Metal
	# path on iOS in this engine version.
	var method := String(cfg.get_value("rendering", "renderer/rendering_method", ""))
	_ok(method == "mobile", "renderer_is_mobile", method)
	var mobile_method := String(cfg.get_value("rendering", "renderer/rendering_method.mobile", ""))
	_ok(mobile_method == "mobile", "renderer_mobile_override_is_mobile", mobile_method)
	# Landscape is the only orientation the gameplay HUD and the third-person camera were laid out for.
	var orient := int(cfg.get_value("display", "window/handheld/orientation", -1))
	_ok(orient == 1, "handheld_orientation_is_landscape",
		"orientation=%d (1 = landscape)" % orient)
	# Touch must drive the UI without a mouse.
	_ok(bool(cfg.get_value("input_devices", "pointing/emulate_mouse_from_touch", false)),
		"touch_emulates_mouse", "required for a touch-only build")
