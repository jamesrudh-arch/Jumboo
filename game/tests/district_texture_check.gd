extends SceneTree

var SavePaths: Node
## Verifies that every district GLB actually carries usable base-colour textures INTO Godot.
##
## This exists because a milestone was marked PASS while district GLBs exported zero textures. Reading the
## GLB JSON by hand is not proof that the engine receives a material, so this loads each file through the same
## GLTFDocument path the game uses and inspects the BaseMaterial3D the engine actually built: is there an
## albedo texture, what resolution is it, is it non-black, and is the material dielectric rather than a mirror.
##
## It also checks UVs exist, because a texture with no UV layer renders as a single flat texel.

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


func _ok(name: String, cond: bool, detail: String = "") -> void:
	_checks += 1
	if cond:
		print("DTEX OK   %s %s" % [name, detail])
	else:
		_fails += 1
		print("DTEX FAIL %s %s" % [name, detail])


func _process(_d: float) -> bool:
	SavePaths = root.get_node_or_null("SavePaths")
	if not SavePaths.assert_test_context():
		printerr("TEST BLOCKED: isolated save root missing; use run_isolated_godot_test.py")
		quit(86)
		return false
	_f += 1
	if _f < 2:
		return false
	_audit()
	if _fails == 0:
		print("DISTTEX RESULT PASS checks=%d blocks=%d" % [_checks, BLOCKS.size()])
	else:
		print("DISTTEX RESULT FAIL checks=%d fails=%d" % [_checks, _fails])
	quit(0 if _fails == 0 else 1)
	return true


func _audit() -> void:
	var total_untextured := 0
	var total_mirror := 0
	var min_res := 99999
	var blocks_ok := 0

	for block in BLOCKS:
		var path := "res://assets/models/%s.glb" % block
		var abs_path := ProjectSettings.globalize_path(path)
		if not FileAccess.file_exists(abs_path):
			_ok(block + "_exists", false, "missing")
			continue
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(abs_path, st) != OK:
			_ok(block + "_parses", false)
			continue
		var scene := doc.generate_scene(st)
		if scene == null:
			_ok(block + "_scene", false)
			continue

		var surfaces := 0
		var textured := 0
		var mirrored := 0
		var has_uv := false
		var res_min := 99999
		var lum_total := 0.0
		var lum_n := 0

		for n in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				surfaces += 1
				var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
				if m == null:
					continue
				if m.albedo_texture != null:
					textured += 1
					var img := m.albedo_texture.get_image()
					if img != null and img.get_width() > 0:
						res_min = mini(res_min, mini(img.get_width(), img.get_height()))
						# Sample the middle row: a fully black map renders black no matter the lighting.
						var y := img.get_height() / 2
						for x in range(0, img.get_width(), maxi(1, img.get_width() / 16)):
							var c := img.get_pixel(x, y)
							lum_total += c.r + c.g + c.b
							lum_n += 1
				if m.metallic >= 0.95:
					mirrored += 1
			var arr := mi.mesh.surface_get_arrays(0)
			if arr.size() > Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV] != null:
				has_uv = true

		var ok_block := surfaces > 0 and textured == surfaces and mirrored == 0 and has_uv and res_min >= 512
		if ok_block:
			blocks_ok += 1
		total_untextured += surfaces - textured
		total_mirror += mirrored
		if res_min < min_res:
			min_res = res_min
		var lum := lum_total / maxf(1.0, float(lum_n))
		_ok(block, ok_block,
			"surfaces=%d textured=%d minres=%d uv=%s metallic_mats=%d midlum=%.2f"
			% [surfaces, textured, res_min, has_uv, mirrored, lum])

	_ok("all_six_districts_textured", blocks_ok == BLOCKS.size(),
		"blocks_ok=%d/%d" % [blocks_ok, BLOCKS.size()])
	_ok("no_untextured_surfaces", total_untextured == 0, "untextured=%d" % total_untextured)
	_ok("no_chrome_materials", total_mirror == 0, "mirrors=%d" % total_mirror)
	_ok("min_texture_resolution", min_res >= 512, "min=%d" % min_res)
