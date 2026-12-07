extends Node3D
## The warehouse — Marcus's private base and the opening location.
##
## This is the real thing, not a grey box: the room is dressed with geometry rebuilt at runtime
## from converted CC0 assets (beds, shelving, cabinets, workbench, pallets, drums, doors, plants),
## plus the four props that exist in no reachable pack (punching bag, training dummy, mirror,
## roller shutter) authored in world/gym_props.gd.
##
## Why runtime construction instead of .tscn: the export template has the glTF modules compiled out,
## so Godot cannot import a .glb on device. tools/pipeline/convert_mesh.py converts to LEVM offline
## and core/levm.gd rebuilds ArrayMesh + materials + textures at boot. See docs/IMPORT_SOLUTION.md.
##
## Layout, from the canon's opening (D'Youngs, LEVERAGE, call, warehouse, city):
##
##   +-------------------------------------+  z = -9   back: rack, training bay
##   |  BEDROOM        |      TRAINING      |
##   |  bed, locker,   |  bag, dummy, rack  |
##   |  mirror         |                    |
##   +------- door -------+---- opening ----+  z = -1
##   |                                    |
##   |            MAIN FLOOR              |
##   |  workbench (west)   phone (east)   |
##   |                                    |
##   +=========== ROLLER SHUTTER =========+  z = +7
##                     |
##               YARD (walled, private)
##                     |
##               GATE to the street
##
## The street is deliberately NOT in this scene. Mission 01 ends at the gate.

const Kit = preload("res://core/kit.gd")
const Levm = preload("res://core/levm.gd")
const Gym = preload("res://world/gym_props.gd")

const W := 22.0
const D := 16.0
const H := 3.4
const YARD := 12.0
const ASSET_ROOT := "res://assets_converted/"

var mat: Dictionary
var interactables: Array[Node3D] = []
var roller_door: Node3D
var curtain: Node3D
var assets_loaded := 0
var assets_failed: Array[String] = []
var triangles := 0
var _shadow_lights: Array[OmniLight3D] = []


func _ready() -> void:
	mat = Kit.palette()
	_build_shell()
	_build_bedroom()
	_build_training()
	_build_storage()
	_build_workbench()
	_build_phone_table()
	_build_roller_door()
	_build_lighting()
	_build_yard()
	print("LEVEL warehouse assets=%d failed=%d triangles=%d interactables=%d"
		% [assets_loaded, assets_failed.size(), triangles, interactables.size()])


# ---------------------------------------------------------------- asset helper

## Places a converted asset. Returns the node, or null (and records it) if the file is missing.
## Never silently substitutes something else.
func place(cat: String, name_text: String, pos: Vector3, rot_y := 0.0,
		scale_uniform := 1.0) -> Node3D:
	var path := ASSET_ROOT + cat + "/" + name_text + ".levm"
	if not FileAccess.file_exists(path):
		assets_failed.append(path)
		push_warning("asset missing: " + path)
		return null
	var node := Levm.load_file(path)
	if node == null:
		assets_failed.append(path)
		return null
	node.position = pos
	node.rotation_degrees.y = rot_y
	node.scale = Vector3.ONE * scale_uniform
	add_child(node)
	assets_loaded += 1
	triangles += int(node.get_meta("levm_triangles", 0))
	return node


## Same, but parented to an existing node instead of the level root.
func place_in(parent: Node3D, cat: String, name_text: String, pos: Vector3, rot_y := 0.0,
		scale_uniform := 1.0) -> Node3D:
	var path := ASSET_ROOT + cat + "/" + name_text + ".levm"
	if not FileAccess.file_exists(path):
		assets_failed.append(path)
		return null
	var node := Levm.load_file(path)
	if node == null:
		assets_failed.append(path)
		return null
	node.position = pos
	node.rotation_degrees.y = rot_y
	node.scale = Vector3.ONE * scale_uniform
	parent.add_child(node)
	assets_loaded += 1
	triangles += int(node.get_meta("levm_triangles", 0))
	return node


# ---------------------------------------------------------------- shell

func _build_shell() -> void:
	var half_w := W * 0.5
	var half_d := D * 0.5

	var floor_body := Kit.ground(Vector3(W, 0.4, D), mat.floor, "Floor")
	floor_body.position = Vector3(0, -0.2, 0)
	add_child(floor_body)

	var ceil_mesh := Kit.box(Vector3(W, 0.2, D), mat.concrete_dark, "Ceiling")
	ceil_mesh.position = Vector3(0, H + 0.1, 0)
	add_child(ceil_mesh)

	var back := Kit.wall(Vector3(W + 2.0, H, 0.6), mat.concrete, "WallBack")
	back.position = Vector3(0, H * 0.5, -half_d - 0.3)
	add_child(back)

	for s in [-1.0, 1.0]:
		var side := Kit.wall(Vector3(0.6, H, D), mat.concrete, "WallSide")
		side.position = Vector3(s * (half_w + 0.3), H * 0.5, 0)
		add_child(side)

	# Front wall split around the shutter opening
	var door_w := 6.0
	var side_w := (W - door_w) * 0.5
	var front_z := half_d + 0.3
	for s in [-1.0, 1.0]:
		var seg := Kit.wall(Vector3(side_w, H, 0.6), mat.concrete, "WallFront")
		seg.position = Vector3(s * (half_w - side_w * 0.5), H * 0.5, front_z)
		add_child(seg)
	var lintel := Kit.wall(Vector3(door_w, H - 2.8, 0.6), mat.concrete, "WallFrontTop")
	lintel.position = Vector3(0, 2.8 + (H - 2.8) * 0.5, front_z)
	add_child(lintel)

	# Interior partition between bedroom and training bay, with a doorway gap
	# Half-height zone dividers, not full walls. Full-height partitions sealed the bedroom and the
	# gym off into separate boxes and cut the hall into invisible rooms; this keeps the zones
	# legible while letting you see the length of the building from anywhere in it.
	var seg_a := Kit.wall(Vector3(9.0, 1.5, 0.3), mat.concrete_dark, "PartitionA")
	seg_a.position = Vector3(-half_w + 4.5, 0.75, -1.0)
	add_child(seg_a)
	var seg_b := Kit.wall(Vector3(5.0, 1.5, 0.3), mat.concrete_dark, "PartitionB")
	seg_b.position = Vector3(half_w - 3.5, 0.75, -1.0)
	add_child(seg_b)
	# Capping rail so the cut edge reads as a built divider rather than a wall sheared in half
	for item in [[seg_a, 9.0], [seg_b, 5.0]]:
		var rail := Kit.box(Vector3(item[1], 0.09, 0.38), mat.steel_dark, "PartitionRail")
		rail.position = (item[0] as Node3D).position + Vector3(0, 0.79, 0)
		add_child(rail)

	# Roof trusses and posts — the detail that stops a box reading as a box
	for i in range(5):
		var z := -half_d + 1.6 + i * 3.2
		var truss := Kit.box(Vector3(W, 0.18, 0.18), mat.steel_dark, "Truss")
		truss.position = Vector3(0, H - 0.25, z)
		add_child(truss)
		for s in [-1.0, 1.0]:
			var post := Kit.box(Vector3(0.16, H, 0.16), mat.steel_dark, "TrussPost")
			post.position = Vector3(s * (half_w - 0.4), H * 0.5, z)
			add_child(post)

	# Structural pillars from the converted kit, against the side walls
	for i in range(3):
		place("structure", "Pillar_A", Vector3(-half_w + 0.5, 0, -4.0 + i * 5.0))


# ---------------------------------------------------------------- bedroom

func _build_bedroom() -> void:
	# Bed against the west wall, head to the back
	place("furniture", "bed_single_A", Vector3(-8.4, 0, -6.0), 90.0)
	place("furniture", "pillow_A", Vector3(-8.4, 0.62, -6.9), 90.0)

	# Shelving along the back wall
	place("furniture", "shelf_A_big", Vector3(-5.0, 0, -8.4))
	place("furniture", "cabinet_medium", Vector3(-2.4, 0, -8.5))
	place("furniture", "book_set", Vector3(-4.6, 1.35, -8.4))
	place("furniture", "pictureframe_large_A", Vector3(-3.6, 1.9, -8.62), 0.0)

	# Full-length mirror — one of the four authored props
	var mirror := Gym.full_length_mirror(
		Kit.mat(Color(0.86, 0.89, 0.92), 0.03, 0.95),
		Kit.mat(Color(0.26, 0.20, 0.15), 0.85),
		mat.steel_dark)
	mirror.position = Vector3(-6.4, 0, -8.6)
	add_child(mirror)
	_add_interactable("mirror", "Mirror", Vector3(-6.4, 1.5, -8.2),
		"You look like the week did.")

	# Seating corner so the bedroom reads as lived-in rather than a bed in a hall.
	place("furniture", "armchair", Vector3(-9.8, 0, -6.4), 65.0)
	place("furniture", "table_low", Vector3(-8.2, 0, -4.6), 0.0)
	place("furniture", "cabinet_small_decorated", Vector3(-4.2, 0, -4.4), 180.0)
	place("furniture", "pictureframe_medium", Vector3(-9.95, 1.75, -5.2), 90.0)
	place("furniture", "shelf_A_small", Vector3(-2.6, 0, -4.0), 180.0)
	place("industrial", "ap_table_lamp", Vector3(-8.2, 0.42, -4.6))

	# Rug, table lamp, stool
	place("furniture", "rug_oval_A", Vector3(-8.6, 0.012, -5.6))
	place("furniture", "lamp_standing", Vector3(-10.2, 0, -3.2))
	place("furniture", "chair_stool", Vector3(-9.4, 0, -5.0), 20.0)

	var bed_poi := Vector3(-8.4, 0.6, -6.0)
	_add_interactable("bed", "Bed", bed_poi, "Your bed. You did not sleep much.")
	_add_interactable("locker", "Locker", Vector3(-2.4, 1.3, -8.2),
		"Clothes, a spare jacket, and nothing worth stealing.")

	Kit.lamp(self, Vector3(-7.0, H - 0.5, -5.0), Color(1.0, 0.86, 0.68), 2.4, 9.0)


# ---------------------------------------------------------------- training

func _build_training() -> void:
	# Punching bag — authored prop
	var bag := Gym.punching_bag(
		Kit.mat(Color(0.32, 0.16, 0.12), 0.72),
		mat.steel,
		mat.rubber)
	bag.position = Vector3(7.6, 0, -6.2)
	add_child(bag)
	_add_interactable("bag", "Punching bag", Vector3(7.6, 1.2, -5.6),
		"Still smells of the last place. Hit it and the room answers.")

	# Training dummy — authored prop
	var dummy := Gym.training_dummy(
		Kit.mat(Color(0.22, 0.22, 0.24), 0.94),
		mat.steel_dark,
		Kit.mat(Color(0.30, 0.18, 0.14), 0.75))
	dummy.position = Vector3(9.6, 0, -3.6)
	add_child(dummy)
	_add_interactable("dummy", "Training dummy", Vector3(9.6, 1.3, -3.0),
		"Padded, taped, and hit far more often than it deserved.")

	# Weapon rack: shelving unit from the kit against the back wall
	place("furniture", "shelf_B_large", Vector3(4.2, 0, -8.4))
	place("structure", "Wall_Target", Vector3(4.6, 1.2, -8.72))
	for i in range(3):
		var peg := Kit.box(Vector3(0.07, 0.07, 0.30), mat.steel_dark, "RackPeg")
		peg.position = Vector3(3.3 + i * 0.9, 1.15, -8.62)
		add_child(peg)
	_add_interactable("rack", "Weapon rack", Vector3(4.2, 1.3, -8.1),
		"Three of them. None yours for much longer.")

	# Training mat
	var training_mat := Kit.plane(Vector2(5.4, 4.2), mat.rubber, "TrainingMat")
	training_mat.position = Vector3(8.2, 0.012, -4.6)
	add_child(training_mat)

	# A pallet and barrel against the wall so the bay is not bare
	place("structure", "Pallet_Large", Vector3(10.2, 0, -7.4), 12.0)
	place("structure", "Barrel_A", Vector3(10.4, 0, -6.2))

	# Weight bench corner: the free floor in front of the training bay is what makes the hall
	# look empty, so it gets the gear that belongs there.
	place("props", "caixa_papelao_grande", Vector3(6.4, 0, -2.6), 18.0)
	place("props", "caixa_pecas", Vector3(5.3, 0.52, -2.6), -12.0)
	place("props", "paletes_pilha", Vector3(9.8, 0, -1.2), 76.0)
	place("props", "extintor", Vector3(-0.9, 0, -8.6))

	Kit.lamp(self, Vector3(8.0, H - 0.5, -5.0), Color(0.92, 0.95, 1.0), 2.0, 10.0)


# ---------------------------------------------------------------- workbench

## Storage in the middle of the hall. Without this the room is a 22 x 16 m empty box with furniture
## pinned to the walls, which is exactly what the first visual pass looked like.
func _build_storage() -> void:
	# Tall racking goes against the east wall, not across the middle of the hall: a 1.2 x 2.0 m
	# unit standing in the open blocks the sightline down the room and reads as a plank.
	# Proper shelving, not the retail signage kit: sk_shelf_wall_120's second material is a product
	# advertising atlas, so the rack ends render as unreadable black panels.
	place("furniture", "shelf_B_large", Vector3(10.4, 0, 0.2), 90.0)
	place("furniture", "shelf_B_large", Vector3(10.4, 0, 2.6), 90.0)
	place("props", "caixa_pecas", Vector3(10.4, 1.10, 0.2), 6.0)
	place("props", "caixa_pecas", Vector3(10.4, 1.10, 2.6), -8.0)
	place("props", "caixa_papelao", Vector3(10.4, 0.02, 1.4), 12.0)

	# Low storage island in the middle of the open half: waist height, so it fills the floor
	# without cutting the room in half.
	place("props", "paletes_pilha", Vector3(-0.6, 0, 2.4), 0.0)
	place("props", "caixa_papelao_grande", Vector3(-0.6, 0.66, 2.4), 8.0)
	place("props", "caixa_pecas", Vector3(-0.6, 1.06, 2.4), -14.0)
	place("props", "paletes_pilha", Vector3(-0.6, 0, 4.0), 0.0)
	place("props", "tambor_metal", Vector3(1.0, 0, 4.0))
	place("props", "tambor_listrado", Vector3(1.8, 0, 4.3))
	place("props", "caixa_papelao_grande", Vector3(1.4, 0, 2.2), -18.0)
	place("props", "caixa_pecas", Vector3(1.4, 0.40, 2.2), 10.0)

	# A partition of its own: glass against the west partition, so the workbench bay has a wall
	place("props", "divisoria_vidro", Vector3(-10.6, 0, 6.4), 90.0)

	# Loose seating in the middle of the open half
	place("furniture", "couch_pillows", Vector3(5.6, 0, 8.6), 200.0)
	place("furniture", "table_low", Vector3(5.6, 0, 7.4), 0.0)
	place("furniture", "rug_oval_A", Vector3(5.6, 0.012, 8.0))

	Kit.lamp(self, Vector3(-0.2, H - 0.5, 3.2), Color(0.95, 0.97, 1.0), 1.9, 10.0)
	Kit.lamp(self, Vector3(7.4, H - 0.5, 8.4), Color(1.0, 0.88, 0.70), 2.0, 9.0)
	Kit.lamp(self, Vector3(9.6, H - 0.5, 2.0), Color(0.92, 0.95, 1.0), 1.7, 8.0)


func _build_workbench() -> void:
	# The workbench itself is a real converted asset
	place("props", "bancada_trabalho", Vector3(-9.5, 0, 2.6), 90.0)

	# Tools on and around it
	place("props", "caixa_ferramentas", Vector3(-9.5, 1.02, 1.6), 24.0)
	place("props", "carrinho_ferramentas", Vector3(-7.6, 0, 0.8), -30.0)
	place("props", "estante_pecas", Vector3(-10.2, 0, 5.6))

	# Wall-mounted tool board: pegboard-ish structure from the kit
	var board := Kit.box(Vector3(0.06, 1.1, 2.8), mat.wood_dark, "ToolBoard")
	board.position = Vector3(-10.6, 1.9, 2.6)
	add_child(board)
	for i in range(7):
		var tool := Kit.cylinder(0.032, 0.38, mat.steel, 8, "Tool")
		tool.rotation_degrees = Vector3(90, 0, 0)
		tool.position = Vector3(-10.55, 2.25 - (i % 2) * 0.30, 1.4 + i * 0.38)
		add_child(tool)

	# Drum and pallet stack in the working corner
	place("props", "tambor_metal", Vector3(-10.4, 0, 8.2))
	place("props", "palete", Vector3(-8.6, 0, 9.4), 8.0)

	_add_interactable("workbench", "Workbench", Vector3(-9.0, 1.0, 2.6),
		"Someone's been keeping this tidy. Not you.")

	Kit.lamp(self, Vector3(-9.2, 2.55, 2.6), Color(1.0, 0.95, 0.85), 2.8, 8.0)


# ---------------------------------------------------------------- phone table

func _build_phone_table() -> void:
	# Real table from the kit
	var table := place("furniture", "table_small", Vector3(8.6, 0, 1.4))

	# The phone: the story object the game opens with. Detail matters — slab, screen, light.
	var phone_root := Node3D.new()
	phone_root.name = "Phone"
	phone_root.position = Vector3(8.6, 0.79, 1.4)
	phone_root.rotation_degrees = Vector3(0, 22, 0)
	add_child(phone_root)

	var body := Kit.box(Vector3(0.085, 0.014, 0.175), mat.rubber, "PhoneBody")
	phone_root.add_child(body)
	var screen := Kit.box(Vector3(0.072, 0.003, 0.150), mat.lamp_cool, "PhoneScreen")
	screen.position = Vector3(0, 0.009, 0)
	phone_root.add_child(screen)

	# Two chairs — one pushed back
	place("furniture", "chair_A", Vector3(8.6, 0, 2.7), 195.0)
	place("furniture", "chair_stool", Vector3(7.2, 0, 0.9), 40.0)
	place("furniture", "lamp_table", Vector3(9.7, 0, 0.8))

	# Fridge-sized cabinet and a plant to make the corner read as lived-in
	place("furniture", "cabinet_medium", Vector3(10.3, 0, 3.6), 90.0)
	place("props", "vaso_planta", Vector3(10.4, 0, -0.2))

	_add_interactable("phone", "Phone", Vector3(8.6, 0.95, 1.4),
		"The screen is dark. It will not stay dark.")


# ---------------------------------------------------------------- roller shutter

func _build_roller_door() -> void:
	roller_door = Gym.roller_shutter(6.0, 2.8,
		Kit.mat(Color(0.50, 0.52, 0.55), 0.42, 0.65),
		Kit.mat(Color(0.40, 0.42, 0.45), 0.48, 0.60),
		mat.steel_dark,
		mat.rubber)
	roller_door.position = Vector3(0, 0, D * 0.5)
	roller_door.name = "RollerShutter"
	add_child(roller_door)
	curtain = roller_door.get_meta("curtain", null)

	_add_interactable("door", "Roller shutter", Vector3(0, 1.2, D * 0.5 - 0.7),
		"The door to the yard. It is the only way out that is yours.")

	# Side pedestrian door in the front wall
	place("structure", "Door_A", Vector3(-6.4, 0, D * 0.5 - 0.1), 0.0)


## Raises the curtain. Returns immediately; the tween runs over ~1.1 s.
func open_roller_door() -> void:
	if curtain == null:
		push_warning("roller shutter curtain missing")
		return
	var travel := float(roller_door.get_meta("travel", 3.15))
	var tween := create_tween()
	tween.tween_property(curtain, "position:y", travel, 1.1) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func is_door_open() -> bool:
	return curtain != null and curtain.position.y > 1.0


# ---------------------------------------------------------------- lighting

func _build_lighting() -> void:
	var key := DirectionalLight3D.new()
	key.name = "KeyLight"
	key.rotation_degrees = Vector3(-48, 128, 0)
	key.light_energy = 0.30
	key.light_color = Color(1.0, 0.95, 0.88)
	key.shadow_enabled = false
	add_child(key)

	# One shadow-casting light. Without it every object sits in the same flat pool of ambient and
	# the room reads as furniture floating in a box — the first visual pass did exactly that. Two
	# shadowed omnis over the spine, 512 px maps, are the mobile budget.
	_shadow_lights = []
	for i in range(2):
		var z := -5.0 + i * 10.0
		var sl := OmniLight3D.new()
		sl.name = "ShadowLamp%d" % i
		sl.position = Vector3(0.0, H - 0.55, z)
		sl.light_color = Color(0.98, 0.97, 0.94)
		sl.light_energy = 1.5
		sl.omni_range = 13.0
		sl.omni_attenuation = 1.2
		sl.shadow_enabled = true
		sl.shadow_bias = 0.06
		sl.shadow_normal_bias = 1.2
		add_child(sl)
		_shadow_lights.append(sl)

	# Industrial strip lights down the spine
	for i in range(4):
		var z := -6.0 + i * 4.0
		Kit.lamp(self, Vector3(0, H - 0.35, z), Color(0.95, 0.97, 1.0), 1.8, 11.0, false)
		var housing := Kit.box(Vector3(1.7, 0.08, 0.26), mat.steel_dark, "LampHousing")
		housing.position = Vector3(0, H - 0.28, z)
		add_child(housing)

	# Floor-level practicals from the converted kit
	place("props", "luminaria_chao", Vector3(-3.4, 0, 6.6))
	place("props", "torre_iluminacao", Vector3(10.0, 0, 6.4), 180.0)


# ---------------------------------------------------------------- yard

func _build_yard() -> void:
	var yard_z0 := D * 0.5 + 0.6
	var yard_cz := yard_z0 + YARD * 0.5

	var yg := Kit.ground(Vector3(W, 0.3, YARD), mat.concrete_dark, "YardGround")
	yg.position = Vector3(0, -0.15, yard_cz)
	add_child(yg)

	# The back wall is split around the yard gate. Mission 01 ends with "Step out into Cinder City",
	# and with a solid back wall that step was impossible: the yard was a sealed box, which is why the
	# integration walk test wedged at the wall's south face every time. A 6 m gate opening now exists,
	# matching the shutter opening on the front.
	var wall_h := 2.4
	var gate_w := 6.0
	var gate_z := yard_z0 + YARD
	var back_w := (W - gate_w) * 0.5
	for s in [-1.0, 1.0]:
		var back_wall := Kit.wall(Vector3(back_w, wall_h, 0.4), mat.brick, "YardWallBack")
		back_wall.position = Vector3(s * (W * 0.5 - back_w * 0.5), wall_h * 0.5, gate_z)
		add_child(back_wall)
	# Gate posts frame the opening so it reads as a gate rather than a missing wall.
	for s in [-1.0, 1.0]:
		var post := Kit.wall(Vector3(0.35, wall_h + 0.5, 0.6), mat.steel_dark, "GatePost")
		post.position = Vector3(s * (gate_w * 0.5), (wall_h + 0.5) * 0.5, gate_z)
		add_child(post)
	for s in [-1.0, 1.0]:
		var side_wall := Kit.wall(Vector3(0.4, wall_h, YARD), mat.brick, "YardWallSide")
		side_wall.position = Vector3(s * (W * 0.5), wall_h * 0.5, yard_cz)
		add_child(side_wall)

	# Fencing and gate from the converted kit
	place("props", "cerca_madeira", Vector3(-6.0, 0, yard_cz + 3.4), 0.0)
	place("props", "cerca_tela", Vector3(6.4, 0, yard_cz + 3.4), 0.0)
	place("nature", "porteira", Vector3(0, 0, yard_z0 + YARD - 0.6), 0.0)

	# Yard dressing
	place("props", "tambor_enferrujado", Vector3(-8.6, 0, yard_cz + 1.2))
	place("props", "caixa_madeira", Vector3(8.8, 0, yard_cz - 1.4), 18.0)
	place("props", "palete", Vector3(8.8, 0, yard_cz + 0.4), -14.0)
	place("props", "lixeira_container", Vector3(-9.4, 0, yard_cz - 2.6), 90.0)
	place("props", "poste_luz", Vector3(9.6, 0, yard_z0 + 1.2))

	# Vegetation against the walls
	place("nature", "arvore_folhosa", Vector3(-9.6, 0, yard_z0 + YARD - 1.6))
	place("nature", "arbusto_verde", Vector3(-7.8, 0, yard_z0 + YARD - 2.2))
	place("props", "pedra_media", Vector3(7.6, 0, yard_z0 + YARD - 1.8))

	# Wall floodlight over the shutter
	var flood := Kit.box(Vector3(0.36, 0.22, 0.2), mat.steel_dark, "Floodlight")
	flood.position = Vector3(3.4, 3.0, D * 0.5 + 0.2)
	flood.rotation_degrees = Vector3(28, 0, 0)
	add_child(flood)
	Kit.lamp(self, Vector3(3.4, 2.85, D * 0.5 + 0.9), Color(1.0, 0.86, 0.62), 3.4, 16.0)

	# The yard was one weak flood over an enclosed concrete yard, which rendered as a black hole.
	# A working yard at night is lit: the lamp post, a second flood on the opposite eaves, and a
	# cool bounce so the walls are readable.
	Kit.lamp(self, Vector3(-9.6, 3.1, yard_z0 + 1.4), Color(1.0, 0.90, 0.74), 3.0, 15.0)
	Kit.lamp(self, Vector3(-5.0, 3.0, yard_cz), Color(0.86, 0.91, 1.0), 2.2, 14.0)
	Kit.lamp(self, Vector3(6.0, 3.0, yard_cz + 2.0), Color(0.86, 0.91, 1.0), 2.2, 14.0)
	var flood_b := Kit.box(Vector3(0.36, 0.22, 0.2), mat.steel_dark, "FloodlightB")
	flood_b.position = Vector3(-3.4, 3.0, D * 0.5 + 0.2)
	flood_b.rotation_degrees = Vector3(28, 0, 0)
	add_child(flood_b)

	_add_interactable("gate", "Yard gate", Vector3(0, 1.1, yard_z0 + YARD - 1.2),
		"Beyond this gate the street starts.")


# ---------------------------------------------------------------- interactables

func _add_interactable(id: String, label: String, pos: Vector3, line: String) -> void:
	var n := Node3D.new()
	n.name = "POI_" + id
	n.position = pos
	n.set_meta("interactable", true)
	n.set_meta("poi_id", id)
	n.set_meta("label", label)
	n.set_meta("line", line)
	add_child(n)
	interactables.append(n)
