extends Node
## Diagnostic: does the facade material actually respond to lit_ratio, and does the night
## environment keep emissive windows visible?

const CityBuilder = preload("res://world/city_builder.gd")

var _f := 0

func _ready() -> void:
	var m := CityBuilder.facade_material("ashfall", 0)
	print("DIAG material type=%s" % m.get_class())
	print("DIAG lit_ratio before=%s" % str(m.get_shader_parameter("lit_ratio")))
	print("DIAG meta=%s" % str(m.get_meta("lit_ratio", "NONE")))
	CityBuilder.set_window_light(1.0)
	print("DIAG lit_ratio after=%s" % str(m.get_shader_parameter("lit_ratio")))
	var sh: Shader = m.shader
	print("DIAG shader=%s" % (sh.resource_path if sh != null else "NULL"))
	var code := sh.code if sh != null else ""
	print("DIAG shader has EMISSION: %s" % str(code.contains("EMISSION")))
	print("DIAG shader lit branch: %s" % str(code.contains("lit_ratio > 0.0")))
	var idx := code.find("lit_ratio > 0.0")
	if idx >= 0:
		print("DIAG snippet: %s" % code.substr(idx, 260).replace("\n", " | "))
	get_tree().quit()
