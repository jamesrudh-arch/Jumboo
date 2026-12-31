extends SceneTree

var SavePaths: Node
## District surface acceptance: samples every surface's albedo AT THE UVs THE PLAYER'S GEOMETRY USES.
##
## Why the previous gate was worthless: `district_texture_check.gd` asserted `albedo_texture != null`, a
## resolution and a "no mirror" metallic. All of that was TRUE for the broken blocks, because the defect was
## never a missing texture - it was a texture whose content was 92% empty atlas background with blown-white
## islands. Every surface rendered white while the gate printed PASS.
##
## A texture only counts if the texels under the geometry carry the material's colour. This walks real
## triangles, reads the texel at each UV centroid, and requires:
##
##   * an albedo texture on every surface,
##   * a median sampled luminance in a plausible range (0.02 .. 0.55 for night-time urban surfaces - not
##     black, not blown out). The band is expressed in LINEAR light, because that is the space surface albedo
##     is authored and lit in. `get_pixel` returns sRGB-encoded bytes, so each sample is decoded first - see
##     `_srgb_to_linear`. Without that decode, correct mid-tone brick (0.33 linear) reads as 0.61 and the gate
##     failed identical, visibly-correct districts on both paths.
##   * actual tonal VARIATION across the surface (a flat single-colour map is not a texture),
##   * minimum resolution,
##   * no chrome.
##
## It ALSO runs the same check through `load()` - the game's own import path - because the GLTFDocument path
## and the editor import path are different code and the previous gate only covered one of them.
var _f := 0
var _fails := 0
var _checks := 0

const BLOCKS := [
	"ashfield_buildings", "ashfield_street", "ashfield_interiors", "ashfield_props",
	"harbor_buildings", "harbor_street", "harbor_interiors", "harbor_props",
	"neon_buildings", "neon_street", "neon_interiors", "neon_props",
	"hollows_buildings", "hollows_street", "hollows_interiors", "hollows_props",
	"foundry_buildings", "foundry_street", "foundry_interiors", "foundry_props",
	"crown_buildings", "crown_street", "crown_interiors", "crown_props",
]

# Night-time urban albedo, in LINEAR light. Below the floor a surface reads as a void; above the ceiling it
# reads as blown out. The defect this guards against measured 0.97 linear, so it still fails cleanly at 0.66 sRGB.
const LUM_FLOOR := 0.02
const LUM_CEIL := 0.55


## Decode an sRGB-encoded channel to linear. Imported albedo textures are stored sRGB, and a renderer treats
## their values as linear after the sampler decodes them, so all authoring/acceptance thresholds are linear.
static func _srgb_to_linear(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)
const MIN_RES := 256


func _ok(name: String, cond: bool, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("DSURF OK   %s %s" % [name, detail])
	else:
		_fails += 1
		print("DSURF FAIL %s %s" % [name, detail])


func _process(_d: float) -> bool:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return false
	_f += 1
	if _f < 2:
		return false
	_audit_import_path()
	_audit_gltf_path()
	if _fails == 0:
		print("DISTRICT SURFACE RESULT PASS checks=%d blocks=%d" % [_checks, BLOCKS.size()])
	else:
		print("DISTRICT SURFACE RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)
	return true


## Samples a mesh's albedo under its own UVs. Returns a dictionary of measured statistics.
func _sample(mi: MeshInstance3D) -> Dictionary:
	var surf := 0
	var textured := 0
	var weird := 0
	var lum_total := 0.0
	var samples := 0
	var lo := 9.0
	var hi := -1.0
	var min_res := 99999
	var flat := 0
	var flat_names := []

	for s in mi.mesh.get_surface_count():
		surf += 1
		var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
		if m == null or m.albedo_texture == null:
			continue
		textured += 1
		if m.metallic >= 0.95:
			weird += 1
		# Read the raw pixels. `Image.get_pixel` on an imported texture returns the base mip, but if the
		# texture is filtered the engine may hand back a blended level, which flattens local variance and
		# makes every surface look like a flat fill.
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		var img: Image = m.albedo_texture.get_image()
		if img == null:
			continue
		min_res = mini(min_res, mini(img.get_width(), img.get_height()))
		var arr := mi.mesh.surface_get_arrays(s)
		if arr.size() <= Mesh.ARRAY_TEX_UV or arr[Mesh.ARRAY_TEX_UV] == null:
			continue
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var tri_total := (idx.size() if idx.size() > 0 else uvs.size()) / 3
		if tri_total <= 0:
			continue
		var step := maxi(1, tri_total / 96)
		var w := img.get_width()
		var h := img.get_height()
		var slo := 9.0
		var shi := -1.0
		var ssum := 0.0
		var sn := 0
		# Barycentric sub-samples inside each triangle.
		#
		# Sampling only the centroid was wrong: a district surface can be ONE 6-triangle slab spanning 15 m,
		# so three centroids say almost nothing about whether the texture varies across what the player looks
		# at. Reading several points INSIDE each triangle measures the painted surface, which is the thing
		# being judged. The set of sub-sample positions is fixed and identical for every surface, so the
		# comparison stays fair.
		var bary := [Vector3(0.34, 0.33, 0.33), Vector3(0.60, 0.20, 0.20), Vector3(0.20, 0.60, 0.20),
			Vector3(0.20, 0.20, 0.60), Vector3(0.50, 0.45, 0.05), Vector3(0.05, 0.50, 0.45)]
		var tri := 0
		while tri < tri_total:
			var b := tri * 3
			var u0 := uvs[idx[b] if idx.size() > 0 else b]
			var u1 := uvs[idx[b + 1] if idx.size() > 0 else b + 1]
			var u2 := uvs[idx[b + 2] if idx.size() > 0 else b + 2]
			for bw in bary:
				var cu := fposmod(u0.x * bw.x + u1.x * bw.y + u2.x * bw.z, 1.0)
				var cv := fposmod(u0.y * bw.x + u1.y * bw.y + u2.y * bw.z, 1.0)
				var c := img.get_pixel(clampi(int(cu * float(w)), 0, w - 1),
					clampi(int((1.0 - cv) * float(h)), 0, h - 1))
				var l := 0.2126 * _srgb_to_linear(c.r) + 0.7152 * _srgb_to_linear(c.g) \
					+ 0.0722 * _srgb_to_linear(c.b)
				lum_total += l
				samples += 1
				slo = minf(slo, l)
				shi = maxf(shi, l)
				lo = minf(lo, l)
				hi = maxf(hi, l)
				ssum += l
				sn += 1
			tri += step
		# A surface is a flat fill when the painted texels show no tonal range across the geometry.
		#
		# The threshold must be RELATIVE to the material's own tone, not an absolute number. Asphalt at night
		# is authored (0.05, 0.05, 0.07) linear, so its whole-tile dynamic range is ~0.027 and a six-sample
		# span within one road triangle is ~0.009. An absolute 0.01 threshold called that "a single colour",
		# which is wrong: the tile carries 25 distinct values and a 9% coefficient of variation. Dark
		# materials legitimately have small absolute ranges; a genuinely flat fill has a range that is
		# negligible compared with its own mean.
		# Per-SURFACE mean, not the block mean: a road inside `crown_props` sits at 0.036 while the block
		# averages 0.436, so a block-wide mean set the epsilon twelve times too high and failed correct asphalt.
		var surface_mean := ssum / maxf(1.0, float(sn))
		var flat_eps := maxf(0.002, 0.10 * surface_mean)
		if shi - slo < flat_eps:
			flat += 1
			flat_names.append("%s(range=%.5f eps=%.5f mean=%.5f)" % [m.resource_name, shi - slo,
				flat_eps, surface_mean])

	var lum := lum_total / maxf(1.0, float(samples))
	return {"surfaces": surf, "textured": textured, "chrome": weird, "lum": lum,
		"lo": lo, "hi": hi, "res": min_res, "flat": flat, "samples": samples,
		"flat_names": flat_names}


func _judge(block: String, stats: Dictionary) -> void:
	var surf: int = stats["surfaces"]
	var tex: int = stats["textured"]
	var lum: float = stats["lum"]
	var res: int = stats["res"]
	var detail := "surfaces=%d textured=%d res=%d lum=%.3f range=%.2f..%.2f flat=%d chrome=%d" % [
		surf, tex, res, lum, stats["lo"], stats["hi"], stats["flat"], stats["chrome"]]
	_ok(block + "_all_textured", surf > 0 and tex == surf, detail)
	# The regression that shipped white boxes: content bright enough to wash out under any light.
	_ok(block + "_lum_in_range", lum >= LUM_FLOOR and lum <= LUM_CEIL, "lum=%.3f allowed=%.2f..%.2f" %
		[lum, LUM_FLOOR, LUM_CEIL])
	_ok(block + "_not_flat_fill", stats["flat"] == 0,
		"flat_surfaces=%d %s" % [stats["flat"], str(stats.get("flat_names", []))])
	_ok(block + "_min_resolution", res >= MIN_RES, "res=%d" % res)
	_ok(block + "_no_chrome", stats["chrome"] == 0, "chrome=%d" % stats["chrome"])


## The game's real path: ResourceLoader -> imported PackedScene.
func _audit_import_path() -> void:
	for block in BLOCKS:
		var path := "res://assets/models/%s.glb" % block
		if not ResourceLoader.exists(path):
			_ok("import_" + block, false, "missing " + path)
			continue
		var ps: PackedScene = load(path)
		if ps == null:
			_ok("import_" + block, false, "load failed")
			continue
		var inst := ps.instantiate()
		var meshes := inst.find_children("*", "MeshInstance3D", true, false)
		var agg := {"surfaces": 0, "textured": 0, "chrome": 0, "lum": 0.0, "lo": 9.0, "hi": -1.0,
			"res": 99999, "flat": 0, "samples": 0, "flat_names": []}
		for n in meshes:
			var st := _sample(n)
			if st["surfaces"] == 0:
				continue
			agg["surfaces"] = int(agg["surfaces"]) + int(st["surfaces"])
			agg["textured"] = int(agg["textured"]) + int(st["textured"])
			agg["chrome"] = int(agg["chrome"]) + int(st["chrome"])
			agg["flat"] = int(agg["flat"]) + int(st["flat"])
			agg["flat_names"] = (agg["flat_names"] as Array) + (st["flat_names"] as Array)
			agg["samples"] = int(agg["samples"]) + int(st["samples"])
			agg["lum"] = float(agg["lum"]) + float(st["lum"]) * float(st["samples"])
			agg["lo"] = minf(float(agg["lo"]), float(st["lo"]))
			agg["hi"] = maxf(float(agg["hi"]), float(st["hi"]))
			agg["res"] = mini(int(agg["res"]), int(st["res"]))
		if int(agg["samples"]) > 0:
			agg["lum"] = float(agg["lum"]) / float(agg["samples"])
		_judge("import_" + block, agg)
		inst.free()


## The other path: GLTFDocument, used by tooling and by the cinematic set loader.
func _audit_gltf_path() -> void:
	for block in [BLOCKS[0], BLOCKS[8], BLOCKS[16], BLOCKS[20]]:
		var abs_path := ProjectSettings.globalize_path("res://assets/models/%s.glb" % block)
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_path, st) != OK:
			_ok("gltf_" + block, false, "parse")
			continue
		var scene := doc.generate_scene(st)
		if scene == null:
			_ok("gltf_" + block, false, "scene")
			continue
		var agg := {"surfaces": 0, "textured": 0, "chrome": 0, "lum": 0.0, "lo": 9.0, "hi": -1.0,
			"res": 99999, "flat": 0, "samples": 0, "flat_names": []}
		for n in scene.find_children("*", "MeshInstance3D", true, false):
			var stats := _sample(n)
			if stats["surfaces"] == 0:
				continue
			agg["surfaces"] = int(agg["surfaces"]) + int(stats["surfaces"])
			agg["textured"] = int(agg["textured"]) + int(stats["textured"])
			agg["chrome"] = int(agg["chrome"]) + int(stats["chrome"])
			agg["flat"] = int(agg["flat"]) + int(stats["flat"])
			agg["flat_names"] = (agg["flat_names"] as Array) + (stats["flat_names"] as Array)
			agg["samples"] = int(agg["samples"]) + int(stats["samples"])
			agg["lum"] = float(agg["lum"]) + float(stats["lum"]) * float(stats["samples"])
			agg["lo"] = minf(float(agg["lo"]), float(stats["lo"]))
			agg["hi"] = maxf(float(agg["hi"]), float(stats["hi"]))
			agg["res"] = mini(int(agg["res"]), int(stats["res"]))
		if int(agg["samples"]) > 0:
			agg["lum"] = float(agg["lum"]) / float(agg["samples"])
		_judge("gltf_" + block, agg)
		scene.free()
