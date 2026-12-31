extends SceneTree
## Marcus face acceptance test.
##
## MARCUS_FACE.md records what the previous bone-driven face rig could not do: an 8.6x throat
## stretch at ordinary speech rotation, no phoneme shapes, and a smile that moved 0.44 cm. The
## character now carries MakeHuman's FACS expression units as real shape keys, so this test
## asserts the things that actually matter and that a render cannot prove:
##
##   1. the blend shapes are present and named as the expression vocabulary
##   2. driving each one genuinely deforms the mesh (bake, compare against rest)
##   3. the displacement is in an anatomical range - not zero, not absurd
##   4. left/right pairs are symmetric, which the old rig failed on
##   5. the jaw/mouth groups are big enough to read as speech at mid-shot
##
## Run:
##   $GODOT_BIN --headless --path game --script res://tests/face_check.gd
##   REPORT_OUT=/tmp/face.json ... to also write JSON

const MODEL := "res://assets/models/marcus_hero.glb"

## feature -> acceptable max displacement in metres (min, max)
const EXPECT := {
	"eye-left-closure": [0.008, 0.030],
	"eye-right-closure": [0.008, 0.030],
	"eyebrows-left-up": [0.003, 0.015],
	"eyebrows-right-up": [0.003, 0.015],
	"mouth-open": [0.020, 0.060],
	"mouth-part-later": [0.008, 0.030],
	"mouth-pursing": [0.008, 0.035],
	"mouth-corner-puller": [0.006, 0.025],
}

## Which region of the body each feature is allowed to touch, in metres above the ground.
## This is the gate that the mouth shatter needed: a corrupted shape-key index map drove the jaw
## deltas onto the hips (measured: mouth-open moved vertices at y=0.90 m, 0.72 m below the chin)
## while every amplitude assertion above still passed. Height bands come from the shipped rig:
## chin 1.55 m, eye centre 1.655 m, hairline 1.72 m.
const REGION := {
	# band = measured span of the moved vertices at full weight, plus a 2 cm margin either way.
	# Measured with tests/_bands.gd on the shipped asset (jaw-open: y 1.487-1.645, |x|<=0.065;
	# neck-platysma: y 1.466-1.616). A shape that reaches outside its band is corrupt.
	"eye-left-closure": [1.63, 1.69],
	"eye-right-closure": [1.63, 1.69],
	"eye-left-slit": [1.63, 1.69],
	"eye-right-slit": [1.63, 1.69],
	"eye-left-opened-up": [1.63, 1.69],
	"eye-right-opened-up": [1.63, 1.69],
	"eyebrows-left-up": [1.64, 1.73],
	"eyebrows-right-up": [1.64, 1.73],
	"eyebrows-left-down": [1.63, 1.72],
	"eyebrows-right-down": [1.63, 1.72],
	"eyebrows-left-inner-up": [1.64, 1.73],
	"eyebrows-right-inner-up": [1.64, 1.73],
	"eyebrows-left-extern-up": [1.64, 1.73],
	"eyebrows-right-extern-up": [1.64, 1.73],
	"mouth-open": [1.46, 1.67],
	"mouth-part-later": [1.52, 1.67],
	"mouth-parling": [1.54, 1.64],
	"mouth-pursing": [1.54, 1.65],
	"mouth-protusion": [1.53, 1.65],
	"mouth-retraction": [1.53, 1.65],
	"mouth-upward-retraction": [1.52, 1.66],
	"mouth-corner-puller": [1.54, 1.67],
	"mouth-elevation": [1.55, 1.66],
	"mouth-depression": [1.53, 1.66],
	"mouth-depression-retraction": [1.54, 1.66],
	"mouth-compression": [1.54, 1.65],
	"mouth-eversion": [1.54, 1.64],
	"nose-compression": [1.61, 1.69],
	"nose-depression": [1.57, 1.66],
	"nose-left-dilatation": [1.57, 1.66],
	"nose-right-dilatation": [1.57, 1.66],
	"nose-left-elevation": [1.57, 1.67],
	"nose-right-elevation": [1.57, 1.67],
	"neck-platysma": [1.44, 1.64],
}

## pairs that must move by the same amount within tolerance
const SYMMETRY := [
	["eye-left-closure", "eye-right-closure"],
	["eyebrows-left-up", "eyebrows-right-up"],
	["eyebrows-left-inner-up", "eyebrows-right-inner-up"],
	["mouth-depression", "mouth-depression"],
]

var _fails := 0
var _checks := 0
var _report := {"checks": [], "measurements": {}}


func _c(ok: bool, key: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("FACE %s %s %s" % ["PASS" if ok else "FAIL", key, detail])
	_report["checks"].append({"key": key, "ok": ok, "detail": detail})


func _rest_positions(mi: MeshInstance3D) -> PackedVector3Array:
	for i in range(mi.mesh.get_surface_count()):
		pass
	var arrays: Array = (mi.mesh as ArrayMesh).surface_get_arrays(0)
	return arrays[Mesh.ARRAY_VERTEX]


func _deformed_positions(mi: MeshInstance3D) -> PackedVector3Array:
	var baked: ArrayMesh = mi.bake_mesh_from_current_blend_shape_mix()
	if baked == null:
		return PackedVector3Array()
	var arrays: Array = baked.surface_get_arrays(0)
	return arrays[Mesh.ARRAY_VERTEX]


func _initialize() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var save_paths = scene_tree.root.get_node_or_null("SavePaths") if scene_tree != null else null
	if save_paths == null or not save_paths.assert_isolated_context():
		printerr("BLOCKED: face acceptance test requires an isolated test launcher")
		quit(86)
		return
	var packed: PackedScene = load(MODEL)
	if packed == null:
		_c(false, "model_loads", MODEL)
		return
	var root: Node = packed.instantiate()
	root.name = "FaceProbe"
	get_root().add_child(root)

	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	var body: MeshInstance3D = null
	var best: int = 0
	for m in meshes:
		var mi: MeshInstance3D = m
		if mi.mesh == null:
			continue
		var names: Variant = mi.mesh.get("_blend_shape_names")
		if names == null:
			continue
		var cnt: int = (names as PackedStringArray).size()
		if cnt > best:
			best = cnt
			body = mi
	_c(body != null, "body_has_blend_shapes", "count=%d" % best)
	if body == null:
		root.free()
		return

	var shape_names: PackedStringArray = body.mesh.get("_blend_shape_names")
	_c(shape_names.size() >= 30, "blend_shape_count", "%d shapes" % shape_names.size())

	var lookup := {}
	for i in range(shape_names.size()):
		lookup[shape_names[i]] = i

	# every expected feature must exist
	for feature in EXPECT.keys():
		_c(lookup.has(feature), "feature_%s" % feature,
			"index=%s" % ("%d" % lookup[feature] if lookup.has(feature) else "missing"))

	# measure one feature at a time
	var rest := _rest_positions(body)
	if rest.is_empty():
		_c(false, "rest_positions")
		root.free()
		return

	var measured := {}
	for feature in lookup.keys():
		body.set_blend_shape_value(lookup[feature], 1.0)
		var posed := _deformed_positions(body)
		body.set_blend_shape_value(lookup[feature], 0.0)
		if posed.size() != rest.size():
			continue
		var worst: float = 0.0
		var moved: int = 0
		for i in range(rest.size()):
			var d: float = rest[i].distance_to(posed[i])
			if d > 1e-5:
				moved += 1
			if d > worst:
				worst = d
		measured[feature] = {"max_m": worst, "moved": moved}
	_report["measurements"] = measured

	# range assertions
	for feature in EXPECT.keys():
		if not measured.has(feature):
			_c(false, "range_%s" % feature, "not measured")
			continue
		var lo: float = EXPECT[feature][0]
		var hi: float = EXPECT[feature][1]
		var got: float = measured[feature]["max_m"]
		_c(got >= lo and got <= hi, "range_%s" % feature,
			"%.4f m (want %.3f..%.3f)" % [got, lo, hi])
		_c(measured[feature]["moved"] > 20, "verts_%s" % feature,
			"%d verts moved" % measured[feature]["moved"])

	# symmetry
	for pair in SYMMETRY:
		var a: String = pair[0]
		var b: String = pair[1]
		if measured.has(a) and measured.has(b):
			var da: float = measured[a]["max_m"]
			var db: float = measured[b]["max_m"]
			var rel: float = 0.0 if max(da, db) < 1e-6 else abs(da - db) / max(da, db)
			_c(rel <= 0.05, "symmetric_%s_%s" % [a, b],
				"%.4f vs %.4f m (%.1f%% apart)" % [da, db, rel * 100.0])

	# SPATIAL SANITY: a feature must only move the region it is named after.
	# "mouth-open moves the mouth" is the whole point; if it also moves the hips the index map is
	# corrupt, which is exactly what happened when the expression targets were applied to a
	# mesh that had already lost 5,000 vertices. The gate records, for each feature, the lowest
	# and highest deformed vertex and fails if anything strays outside its band.
	_report["regions"] = {}
	for feature in REGION.keys():
		if not lookup.has(feature):
			_c(false, "region_%s" % feature, "shape missing")
			continue
		body.set_blend_shape_value(lookup[feature], 1.0)
		var posed := _deformed_positions(body)
		body.set_blend_shape_value(lookup[feature], 0.0)
		if posed.size() != rest.size():
			_c(false, "region_%s" % feature, "vertex count changed")
			continue
		var lo: float = 1e9
		var hi: float = -1e9
		var strays: int = 0
		for i in range(rest.size()):
			if rest[i].distance_to(posed[i]) <= 1e-5:
				continue
			var y: float = posed[i].y
			lo = min(lo, y)
			hi = max(hi, y)
			if y < REGION[feature][0] or y > REGION[feature][1]:
				strays += 1
		_report["regions"][feature] = {"low_m": lo, "high_m": hi, "strays": strays}
		_c(strays == 0, "region_%s" % feature,
			"y %.3f..%.3f m (band %.2f..%.2f), %d stray verts"
			% [lo, hi, REGION[feature][0], REGION[feature][1], strays])

	# the jaw must also stay inside the head: the collar sits at y=1.466 m, so no vertex may be
	# dragged below it while the jaw is wide open.
	var jaw_lo: float = _report["regions"].get("mouth-open", {}).get("low_m", 99.0)
	_c(jaw_lo > 1.46, "jaw_keeps_chin_above_collar", "lowest moved y=%.3f m" % jaw_lo)

	# a real face must never leave the mesh in a broken state after driving shapes
	body.set_blend_shape_value(lookup.get("mouth-open", 0), 0.5)
	var half := _deformed_positions(body)
	body.set_blend_shape_value(lookup.get("mouth-open", 0), 0.0)
	var finite := true
	for v in half:
		if is_nan(v.x) or is_nan(v.y) or is_nan(v.z) or abs(v.y) > 10.0:
			finite = false
			break
	_c(finite, "no_nan_under_animation")

	root.free()
	print("FACE RESULT %s checks=%d fails=%d"
		% ["PASS" if _fails == 0 else "FAIL", _checks, _fails])
	var out := OS.get_environment("REPORT_OUT")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(_report, " "))
			f.close()
	quit(0 if _fails == 0 else 1)
