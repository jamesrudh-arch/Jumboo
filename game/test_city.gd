extends Node3D
## City layout verification: builds every district, then photographs it from a fixed set of
## vantage points. The point is to see the whole city in one pass and check that ground heights,
## district extents and density actually differ.

const CityLayout = preload("res://core/city_layout.gd")
const CityBuilder = preload("res://world/city_builder.gd")
const StreetProps = preload("res://world/street_props.gd")
const Atmosphere = preload("res://world/atmosphere.gd")
const Lighting = preload("res://world/lighting.gd")
const CitySet = preload("res://world/city_set.gd")

var _cam: Camera3D
var _views: Array[Dictionary] = []
var _vi := 0
var _frame := 0
var _settle := 0

var _atm: Dictionary = {}

func _ready() -> void:
	_atm = Atmosphere.build(self, "day")
	var t0 := Time.get_ticks_msec()
	var total_lots := 0
	for d in CityLayout.DISTRICTS:
		var id: String = d["id"]
		if id == "water":
			continue
		var rep := CityBuilder.build_district(self, id)
		var prep := StreetProps.build_district(self, id)
		var lrep := Lighting.build_district(self, id)
		var srep := CitySet.build_facades(self, id)
		var models: Array = []
		for f in DirAccess.get_files_at("res://art/cooked/parked"):
			if f.ends_with(".obj"):
				models.append("res://art/cooked/parked/" + f)
		var prep2 := CitySet.build_parked(self, id, models, 22)
		total_lots += int(rep.get("lots", 0))
		print("BUILD %s lots=%d shapes=%d calls=%d poles=%d tanks=%d props=%d ms=%d" % [id, rep.get("lots", 0),
			rep.get("collision_shapes", 0), rep.get("draw_calls", 0), prep.get("poles", 0),
			prep.get("tanks", 0), prep.get("props", 0), rep.get("build_ms", 0)])
		print("LIGHT %s lamps=%d dynamic=%d doors=%d awnings=%d stalls=%d" % [id, lrep.get("lamps", 0),
			lrep.get("lights", 0), srep.get("doors", 0), srep.get("awnings", 0), srep.get("stalls", 0)])
		print("PARKED %s vehicles=%d" % [id, prep2.get("vehicles", 0)])
	print("CITY total_lots=%d build_ms=%d" % [total_lots, Time.get_ticks_msec() - t0])

	var views: Array[Dictionary] = []
	# Every street-level shot is derived from the road grid, so the camera is always in the open
	# and always looking down a real street rather than into a wall.
	var shots := [
		["ashfall", true, "day"],
		["ashfall", true, "dusk"],
		["ashfall", false, "night"],
		["central", true, "dusk"],
		["rust_harbor", true, "dawn"],
		["velvet_mile", true, "night"],
		["gilded_heights", true, "day"],
		["foundry", true, "dusk"],
	]
	for sh in shots:
		var sv := CityLayout.street_view(sh[0], sh[1])
		views.append({"name": "%s_%s" % [sh[0], sh[2]], "pos": sv["pos"], "look": sv["look"], "period": sh[2]})
	views.append({"name": "overview_day", "pos": Vector3(300, 165, 420), "look": Vector3(-200, 0, -300), "period": "day"})
	_views = views
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.far = 4000.0
	add_child(_cam)
	_apply_view(0)

func _apply_view(i: int) -> void:
	var v: Dictionary = _views[i]
	var pos: Vector3 = v["pos"]
	_cam.look_at_from_position(pos, v["look"], Vector3.UP)
	_set_period(v["period"])
	print("VIEW %s period=%s" % [v["name"], v["period"]])

func _set_period(p: String) -> void:
	if _atm.is_empty():
		_atm = Atmosphere.build(self, p)
		return
	Atmosphere.apply(_atm, p)


func _process(_d: float) -> void:
	_frame += 1
	# Give the renderer a few frames to reach a stable image before photographing: the first
	# frames arrive before the sky and shadows have resolved.
	if _frame > 3:
		_settle += 1
		if _settle == 2:
			var img := get_viewport().get_texture().get_image()
			if img != null and not img.is_empty():
				print("VIEWSHOT %s %dx%d" % [_views[_vi]["name"], img.get_width(), img.get_height()])
				print("SHOT_B64 " + Marshalls.raw_to_base64(img.save_png_to_buffer()))
			_settle = 0
			_vi += 1
			if _vi >= _views.size():
				print("CITYDONE")
				get_tree().quit()
				return
			_apply_view(_vi)
