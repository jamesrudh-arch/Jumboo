extends Node3D
## The warehouse: Marcus's private base, and the opening location of the game.
##
## Layout, from the canon's opening (approved order: D'Youngs, LEVERAGE, call, warehouse, city):
##
##   +-------------------------------------+  z = -9  (back: weapon rack, training)
##   |  BEDROOM        |      TRAINING          |
##   |  bed, locker,   |  punching bag, dummy,  |
##   |  mirror, phone   |  weapon rack           |
##   +------- door -------+-------- opening --------+  z = -1
##   |                                             |
##   |            MAIN FLOOR                      |
##   |  workbench (west)     phone table (east)   |
##   |                                             |
##   +=========== ROLLER DOOR ====================+  z = +7
##                       |
##                 YARD (private, walled)
##                       |
##                 GATE, to the neighbourhood
##
## Measurements are in metres and deliberate: a 22 x 16 m shed with a 3.4 m ceiling reads as a real
## private industrial unit, not a single empty room. Every wall has collision.
##
## Geometry is procedural (see core/kit.gd). No purchased asset is represented here.

const Kit = preload("res://core/kit.gd")

const W := 22.0   # interior width  (x)
const D := 16.0   # interior depth  (z)
const H := 3.4    # ceiling height  (y)
const YARD := 12.0

var mat: Dictionary
var interactables: Array[Node3D] = []
var roller_door: Node3D


func _ready() -> void:
	mat = Kit.palette()
	_build_shell()
	_build_bedroom()
	_build_training()
	_build_workbench()
	_build_phone_table()
	_build_roller_door()
	_build_lighting()
	_build_yard()
	print("LEVEL warehouse built interactables=%d" % interactables.size())


# ---------------------------------------------------------------- shell

func _build_shell() -> void:
	var half_w := W * 0.5
	var half_d := D * 0.5

	# Floor and ceiling
	var floor_body := Kit.ground(Vector3(W, 0.4, D), mat.floor, "Floor")
	floor_body.position = Vector3(0, -0.2, 0)
	add_child(floor_body)

	var ceil := Kit.box(Vector3(W, 0.2, D), mat.concrete_dark, "Ceiling")
	ceil.position = Vector3(0, H + 0.1, 0)
	add_child(ceil)

	# Perimeter walls (1 m thick slabs, so interior faces sit exactly on the bounds)
	var back := Kit.wall(Vector3(W + 2.0, H, 0.6), mat.concrete, "WallBack")
	back.position = Vector3(0, H * 0.5, -half_d - 0.3)
	add_child(back)

	var west := Kit.wall(Vector3(0.6, H, D), mat.concrete, "WallWest")
	west.position = Vector3(-half_w - 0.3, H * 0.5, 0)
	add_child(west)

	var east := Kit.wall(Vector3(0.6, H, D), mat.concrete, "WallEast")
	east.position = Vector3(half_w + 0.3, H * 0.5, 0)
	add_child(east)

	# Front wall is split around the roller door opening (6 m wide, centred)
	var front_z := half_d + 0.3
	var door_w := 6.0
	var side_w := (W - door_w) * 0.5
	var fl := Kit.wall(Vector3(side_w, H, 0.6), mat.concrete, "WallFrontL")
	fl.position = Vector3(-half_w + side_w * 0.5, H * 0.5, front_z)
	add_child(fl)
	var fr := Kit.wall(Vector3(side_w, H, 0.6), mat.concrete, "WallFrontR")
	fr.position = Vector3(half_w - side_w * 0.5, H * 0.5, front_z)
	add_child(fr)
	var lintel := Kit.wall(Vector3(door_w, H - 2.8, 0.6), mat.concrete, "WallFrontTop")
	lintel.position = Vector3(0, 2.8 + (H - 2.8) * 0.5, front_z)
	add_child(lintel)

	# Interior partition: bedroom and training bay at the back
	var part_z := -1.0
	var seg_a := Kit.wall(Vector3(9.0, H, 0.3), mat.concrete_dark, "PartitionA")
	seg_a.position = Vector3(-half_w + 4.5, H * 0.5, part_z)
	add_child(seg_a)
	var seg_b := Kit.wall(Vector3(6.0, H, 0.3), mat.concrete_dark, "PartitionB")
	seg_b.position = Vector3(half_w - 3.0, H * 0.5, part_z)
	add_child(seg_b)
	# doorway between the two partition segments is 2.5 m, centred on the bedroom wall

	# Steel roof trusses — the detail that stops a box reading as a box
	for i in range(5):
		var z := -half_d + 1.6 + i * 3.2
		var truss := Kit.box(Vector3(W, 0.18, 0.18), mat.steel_dark, "Truss")
		truss.position = Vector3(0, H - 0.25, z)
		add_child(truss)
		for s in [-1.0, 1.0]:
			var post := Kit.box(Vector3(0.16, H, 0.16), mat.steel_dark, "TrussPost")
			post.position = Vector3(s * (half_w - 0.4), H * 0.5, z)
			add_child(post)


# ---------------------------------------------------------------- bedroom

func _build_bedroom() -> void:
	# Bed frame + mattress + pillow + folded sheet
	var bed := Node3D.new()
	bed.name = "Bed"
	bed.position = Vector3(-8.2, 0, -5.6)
	add_child(bed)

	var frame := Kit.box(Vector3(2.0, 0.32, 3.0), mat.wood_dark, "BedFrame")
	frame.position = Vector3(0, 0.16, 0)
	bed.add_child(frame)

	var mattress := Kit.box(Vector3(1.86, 0.26, 2.84), mat.fabric, "Mattress")
	mattress.position = Vector3(0, 0.45, 0)
	bed.add_child(mattress)

	var pillow := Kit.box(Vector3(1.1, 0.16, 0.42), mat.sheet, "Pillow")
	pillow.position = Vector3(0, 0.63, -1.05)
	bed.add_child(pillow)

	var blanket := Kit.box(Vector3(1.9, 0.1, 1.5), mat.fabric_red, "Blanket")
	blanket.position = Vector3(0, 0.61, 0.55)
	bed.add_child(blanket)

	# Headboard
	var head := Kit.box(Vector3(2.0, 0.9, 0.12), mat.wood_dark, "Headboard")
	head.position = Vector3(0, 0.6, -1.5)
	bed.add_child(head)

	_add_interactable("bed", "Bed", bed.position + Vector3(0, 0.6, 0),
		"Your bed. You did not sleep much.")

	# Locker
	var locker := Kit.box(Vector3(0.8, 1.9, 0.55), mat.steel_dark, "Locker")
	locker.position = Vector3(-10.0, 0.95, -8.2)
	add_child(locker)
	_add_interactable("locker", "Locker", Vector3(-10.0, 1.3, -8.2),
		"Clothes, a spare jacket, and nothing worth stealing.")

	# Mirror above a small shelf
	var mirror := Kit.box(Vector3(0.9, 1.2, 0.05), mat.glass, "Mirror")
	mirror.position = Vector3(-6.2, 1.75, -8.9)
	add_child(mirror)
	var shelf := Kit.box(Vector3(1.2, 0.06, 0.3), mat.wood, "Shelf")
	shelf.position = Vector3(-6.2, 1.05, -8.8)
	add_child(shelf)
	_add_interactable("mirror", "Mirror", Vector3(-6.2, 1.5, -8.6),
		"You look like the week did.")

	# Bare bulb over the bed area
	Kit.lamp(self, Vector3(-7.5, H - 0.5, -5.0), Color(1.0, 0.86, 0.68), 2.2, 8.0)


# ---------------------------------------------------------------- training

func _build_training() -> void:
	# Punching bag: mounted, hangs from a bracket
	var bracket := Kit.box(Vector3(0.5, 0.14, 0.5), mat.steel_dark, "BagBracket")
	bracket.position = Vector3(7.4, H - 0.45, -6.4)
	add_child(bracket)

	var chain := Kit.cylinder(0.03, 0.5, mat.steel, 6, "BagChain")
	chain.position = Vector3(7.4, H - 0.75, -6.4)
	add_child(chain)

	var bag := Kit.cylinder(0.30, 1.35, mat.rust, 14, "PunchingBag")
	bag.position = Vector3(7.4, H - 1.6, -6.4)
	add_child(bag)
	_add_interactable("bag", "Punching bag", Vector3(7.4, 1.5, -6.4 + 0.55),
		"Still smells of the last place. Hit it and the room answers.")

	# Training dummy: post + torso + head
	var post := Kit.cylinder(0.09, 1.1, mat.steel_dark, 10, "DummyPost")
	post.position = Vector3(9.4, 0.55, -4.2)
	add_child(post)
	var torso := Kit.cylinder(0.30, 0.85, mat.rubber, 12, "DummyTorso")
	torso.position = Vector3(9.4, 1.5, -4.2)
	add_child(torso)
	var head := Kit.sphere(0.19, mat.rubber, "DummyHead")
	head.position = Vector3(9.4, 2.08, -4.2)
	add_child(head)
	_add_interactable("dummy", "Training dummy", Vector3(9.4, 1.4, -4.2 + 0.55),
		"Padded, taped, and hit far more often than it deserved.")

	# Weapon rack: backboard + three long arms resting on pegs
	var board := Kit.box(Vector3(3.2, 1.6, 0.12), mat.wood_dark, "RackBoard")
	board.position = Vector3(3.4, 1.5, -8.85)
	add_child(board)
	for i in range(3):
		var peg := Kit.box(Vector3(0.08, 0.08, 0.34), mat.wood, "Peg")
		peg.position = Vector3(2.4 + i * 1.0, 1.05, -8.7)
		add_child(peg)
		# A rest is a rest: these are silhouettes on a rack, not weapon models.
		var rest := Kit.box(Vector3(0.07, 0.07, 1.5), mat.steel_dark, "Rest")
		rest.position = Vector3(2.4 + i * 1.0, 1.06, -8.0)
		add_child(rest)
	_add_interactable("rack", "Weapon rack", Vector3(3.4, 1.4, -8.3),
		"Three of them. None yours for much longer.")

	# Floor mat
	var mat_floor := Kit.plane(Vector2(5.0, 4.0), mat.rubber, "TrainingMat")
	mat_floor.position = Vector3(7.6, 0.012, -5.4)
	add_child(mat_floor)

	Kit.lamp(self, Vector3(7.6, H - 0.5, -5.4), Color(0.92, 0.95, 1.0), 1.8, 9.0)


# ---------------------------------------------------------------- workbench

func _build_workbench() -> void:
	var bench := Node3D.new()
	bench.name = "Workbench"
	bench.position = Vector3(-9.6, 0, 2.4)
	add_child(bench)

	var top := Kit.box(Vector3(1.1, 0.09, 3.6), mat.wood, "BenchTop")
	top.position = Vector3(0, 0.92, 0)
	bench.add_child(top)

	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := Kit.box(Vector3(0.09, 0.9, 0.09), mat.steel_dark, "Leg")
			leg.position = Vector3(sx * 0.48, 0.45, sz * 1.68)
			bench.add_child(leg)

	# Vice on the end
	var vice := Kit.box(Vector3(0.34, 0.2, 0.26), mat.steel, "Vice")
	vice.position = Vector3(0, 1.07, -1.5)
	bench.add_child(vice)

	# Pegboard with hand tools — cylinders read as handles at this distance
	var pegboard := Kit.box(Vector3(0.05, 1.0, 2.6), mat.wood_dark, "Pegboard")
	pegboard.position = Vector3(-0.55, 1.8, 0)
	bench.add_child(pegboard)
	for i in range(6):
		var tool := Kit.cylinder(0.035, 0.42, mat.steel, 8, "Tool")
		tool.rotation_degrees = Vector3(90, 0, 0)
		tool.position = Vector3(-0.5, 2.15 - (i % 2) * 0.28, -1.0 + i * 0.4)
		bench.add_child(tool)

	# Parts tray
	var tray := Kit.box(Vector3(0.5, 0.1, 0.7), mat.steel_dark, "Tray")
	tray.position = Vector3(0.1, 0.99, 0.9)
	bench.add_child(tray)

	_add_interactable("workbench", "Workbench", Vector3(-9.0, 1.0, 2.4),
		"Someone's been keeping this tidy. Not you.")

	# Task lamp over the bench
	var lamp := Kit.lamp(self, Vector3(-9.4, 2.5, 2.4), Color(1.0, 0.95, 0.85), 2.6, 7.0)


# ---------------------------------------------------------------- phone table

func _build_phone_table() -> void:
	# The phone table is the story object: the call that opens the game arrives here.
	var table := Node3D.new()
	table.name = "PhoneTable"
	table.position = Vector3(8.4, 0, 1.2)
	add_child(table)

	var top := Kit.box(Vector3(1.0, 0.06, 1.0), mat.wood_dark, "TableTop")
	top.position = Vector3(0, 0.78, 0)
	table.add_child(top)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := Kit.box(Vector3(0.07, 0.78, 0.07), mat.steel_dark, "TableLeg")
			leg.position = Vector3(sx * 0.4, 0.39, sz * 0.4)
			table.add_child(leg)

	# The phone: a slab, a screen, and an indicator light. It is the object the game opens with.
	var phone := Kit.box(Vector3(0.09, 0.015, 0.18), mat.rubber, "Phone")
	phone.position = Vector3(0, 0.82, 0)
	phone.rotation_degrees = Vector3(0, 18, 0)
	table.add_child(phone)

	var screen := Kit.box(Vector3(0.075, 0.004, 0.155), mat.lamp_cool, "PhoneScreen")
	screen.position = Vector3(0, 0.832, 0)
	screen.rotation_degrees = Vector3(0, 18, 0)
	table.add_child(screen)

	# Chair pushed back
	var chair := Kit.box(Vector3(0.5, 0.06, 0.5), mat.fabric, "ChairSeat")
	chair.position = Vector3(8.4, 0.46, 2.3)
	add_child(chair)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var leg := Kit.box(Vector3(0.05, 0.44, 0.05), mat.steel_dark, "ChairLeg")
			leg.position = Vector3(8.4 + sx * 0.2, 0.22, 2.3 + sz * 0.2)
			add_child(leg)

	_add_interactable("phone", "Phone", Vector3(8.4, 0.95, 1.2),
		"The screen is dark. It will not stay dark.")


# ---------------------------------------------------------------- roller door

func _build_roller_door() -> void:
	roller_door = Node3D.new()
	roller_door.name = "RollerDoor"
	roller_door.position = Vector3(0, 0, D * 0.5)
	add_child(roller_door)

	# Curtain: horizontal slats so it reads as a roller, not a plank
	for i in range(14):
		var slat := Kit.box(Vector3(6.0, 0.196, 0.07), mat.steel if i % 2 == 0 else mat.steel_dark,
			"Slat%d" % i)
		slat.position = Vector3(0, 0.1 + i * 0.2, 0)
		roller_door.add_child(slat)

	# Guide rails
	for s in [-1.0, 1.0]:
		var rail := Kit.box(Vector3(0.12, 2.9, 0.16), mat.steel_dark, "Rail")
		rail.position = Vector3(s * 3.05, 1.45, 0)
		roller_door.add_child(rail)

	# Roller drum at the top
	var drum := Kit.cylinder(0.22, 6.2, mat.steel_dark, 12, "Drum")
	drum.rotation_degrees = Vector3(0, 0, 90)
	drum.position = Vector3(0, 2.85, 0)
	roller_door.add_child(drum)

	_add_interactable("door", "Roller door", Vector3(0, 1.2, D * 0.5 - 0.6),
		"The door to the yard. It is the only way out that is yours.")


## Called by the door interactable. Animated so opening it is visible in logic terms (position
## changes over time) even though no frame is rendered here.
func open_roller_door() -> void:
	var tween := create_tween()
	tween.tween_property(roller_door, "position:y", 2.6, 1.1).set_trans(Tween.TRANS_SINE)
	var col := roller_door.get_node_or_null("DoorCollision")
	if col:
		col.disabled = true


# ---------------------------------------------------------------- lighting

func _build_lighting() -> void:
	# Key light through the open door side, plus a cool fill from the roof lights.
	var key := DirectionalLight3D.new()
	key.name = "KeyLight"
	key.rotation_degrees = Vector3(-48, 128, 0)
	key.light_energy = 0.35
	key.light_color = Color(1.0, 0.95, 0.88)
	key.shadow_enabled = false
	add_child(key)

	# Industrial strip lights down the spine of the shed
	for i in range(4):
		var z := -6.0 + i * 4.0
		Kit.lamp(self, Vector3(0, H - 0.35, z), Color(0.95, 0.97, 1.0), 1.5, 10.0, false)
		var housing := Kit.box(Vector3(1.6, 0.08, 0.24), mat.steel_dark, "LampHousing")
		housing.position = Vector3(0, H - 0.28, z)
		add_child(housing)


# ---------------------------------------------------------------- yard

func _build_yard() -> void:
	var yard_z0 := D * 0.5 + 0.6
	var yard_cz := yard_z0 + YARD * 0.5

	# Yard ground: cracked concrete, distinct material from the interior floor
	var yg := Kit.ground(Vector3(W, 0.3, YARD), mat.concrete_dark, "YardGround")
	yg.position = Vector3(0, -0.15, yard_cz)
	add_child(yg)

	# Perimeter wall with a gate gap on the far side
	var yard_wall_h := 2.4
	var back := Kit.wall(Vector3(W, yard_wall_h, 0.4), mat.brick, "YardWallBack")
	back.position = Vector3(0, yard_wall_h * 0.5, yard_z0 + YARD)
	add_child(back)

	for s in [-1.0, 1.0]:
		var sw := Kit.wall(Vector3(0.4, yard_wall_h, YARD), mat.brick, "YardWallSide")
		sw.position = Vector3(s * (W * 0.5), yard_wall_h * 0.5, yard_cz)
		add_child(sw)

	# Gate opening 3 m wide, centred in the back wall
	var gate_l := Kit.box(Vector3(1.0, 2.2, 0.1), mat.rust, "GateLeaf")
	gate_l.position = Vector3(-2.0, 1.1, yard_z0 + YARD - 0.3)
	gate_l.rotation_degrees = Vector3(0, 24, 0)
	add_child(gate_l)

	# Yard dressing: drum, pallet, crates, floodlight on the wall
	var drum := Kit.cylinder(0.29, 0.88, mat.rust, 12, "Drum")
	drum.position = Vector3(-8.6, 0.44, yard_cz + 2.2)
	add_child(drum)

	var pallet := Kit.box(Vector3(1.2, 0.14, 1.0), mat.wood, "Pallet")
	pallet.position = Vector3(8.8, 0.07, yard_cz - 1.6)
	add_child(pallet)
	for i in range(3):
		var crate := Kit.box(Vector3(0.6, 0.6, 0.6), mat.wood_dark, "Crate")
		crate.position = Vector3(8.8, 0.44 + i * 0.62, yard_cz - 1.6)
		crate.rotation_degrees = Vector3(0, i * 7.0, 0)
		add_child(crate)

	# Wall-mounted floodlight over the door
	var flood := Kit.box(Vector3(0.36, 0.22, 0.2), mat.steel_dark, "Floodlight")
	flood.position = Vector3(3.4, 3.0, D * 0.5 + 0.2)
	flood.rotation_degrees = Vector3(28, 0, 0)
	add_child(flood)
	Kit.lamp(self, Vector3(3.4, 2.85, D * 0.5 + 0.9), Color(1.0, 0.86, 0.62), 2.4, 12.0)

	# Puddle of light on the yard so the exit reads as somewhere to go
	_add_interactable("gate", "Yard gate", Vector3(0, 1.1, yard_z0 + YARD - 1.2),
		"Beyond this gate the street starts.")


# ---------------------------------------------------------------- interactables

## Registers a point of interest. Interaction itself lives in player.gd; this only publishes
## position and text so the two systems never need to know each other's internals.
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
