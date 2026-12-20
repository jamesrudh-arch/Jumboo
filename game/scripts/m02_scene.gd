extends Node3D
## Assembles the next mission from the real Ashfield district, mobile player, HUD and campaign runtime.
## The M01 scene is the shared environment source; its M01-only objectives/actors are removed before entry.

const BASE_SCENE := "res://scenes/ashfield.tscn"
const MISSION_SCRIPT := "res://scripts/m02_mission.gd"
const INTERACTABLE_SCRIPT := "res://scripts/interactable.gd"
const COURIER_MODEL := "res://assets/models/kenney_delivery.glb"
const COLLECTION_PARCEL := "res://assets/models/kenney_box.glb"

var campaign_checkpoint_override := ""
var world: Node3D


func _ready() -> void:
	var packed: PackedScene = load(BASE_SCENE)
	if packed == null:
		push_error("M02 could not load the Ashfield district scene")
		return
	world = packed.instantiate()
	world.name = "World"
	if not campaign_checkpoint_override.is_empty():
		var campaign = get_node_or_null("/root/CampaignState")
		if campaign:
			campaign.save_path = campaign_checkpoint_override
			campaign.temp_path = campaign_checkpoint_override + ".tmp"
			campaign.backup_path = campaign_checkpoint_override + ".bak"
	_prune_m01_content()
	_build_m02_content()
	add_child(world)


func _prune_m01_content() -> void:
	for node_name in [
		"NPC_Mags",
		"Enforcer_1",
		"Enforcer_2",
		"Interact_Latch",
		"Interact_Drawers",
		"Interact_Phone",
		"Interact_Receipt",
		"Trace_Print_0",
		"Trace_Print_1",
		"Trace_Print_2",
		"FlatDoor",
	]:
		var child: Node = world.get_node_or_null(NodePath(node_name))
		if child:
			world.remove_child(child)
			child.free()
	var mission_node: Node = world.get_node_or_null("Mission")
	if mission_node:
		mission_node.set_script(load(MISSION_SCRIPT))
	var player: Node3D = world.get_node_or_null("Player")
	if player:
		player.position = Vector3(0.0, 0.6, 46.0)


func _build_m02_content() -> void:
	# Three real route observations lie along the authored Ashfield road; their persistent evidence
	# gates the moving-vehicle tail rather than simply decorating the level.
	_add_target(
		"RoutePhoto_A",
		Vector3(-2.7, 0.15, 39.0),
		"Photograph the marked collection route",
		"m02_route_a",
		"m02_route_photo",
		"photograph_route"
	)
	_add_target(
		"RoutePhoto_B",
		Vector3(2.7, 0.15, 32.0),
		"Record the second route marker",
		"m02_route_b",
		"m02_route_photo",
		"photograph_route"
	)
	_add_target(
		"RoutePhoto_C",
		Vector3(-2.7, 0.15, 25.0),
		"Record the route as it leaves the market",
		"m02_route_c",
		"m02_route_photo",
		"photograph_route"
	)
	_add_target(
		"CollectionStop_A",
		Vector3(2.1, 0.15, 16.0),
		"Identify the first collection stop",
		"m02_stop_a",
		"m02_collection_stop",
		"identify_stops"
	)
	_add_target(
		"CollectionStop_B",
		Vector3(-2.1, 0.15, -10.0),
		"Identify the second collection stop",
		"m02_stop_b",
		"m02_collection_stop",
		"identify_stops"
	)
	var courier := AnimatableBody3D.new()
	courier.name = "Courier"
	courier.add_to_group("courier_vehicle")
	courier.position = Vector3(0.0, 0.1, 48.0)
	courier.set_script(load("res://scripts/courier_route.gd"))
	var model_scene: PackedScene = load(COURIER_MODEL)
	if model_scene:
		var model: Node3D = model_scene.instantiate()
		model.name = "KenneyDeliveryVehicle"
		model.position.y = 0.9
		model.scale = Vector3.ONE * 1.35
		courier.add_child(model)
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(2.6, 2.2, 4.6)
	var collision := CollisionShape3D.new()
	collision.name = "VehicleCollision"
	collision.shape = body_shape
	courier.add_child(collision)
	_add_interactable_to(
		courier,
		"LedgerAccess",
		Vector3(1.7, 0.35, 2.7),
		"Recover the paper ledger",
		"m02_paper_ledger",
		"m02_ledger",
		"intercept_ledger",
	)
	world.add_child(courier)


func _add_target(
	target_name: String,
	position: Vector3,
	prompt: String,
	evidence_id: String,
	event: String,
	phase_gate: String,
) -> void:
	var target := Node3D.new()
	target.name = target_name
	target.position = position
	_add_interactable_to(
		target, "Interaction", Vector3.ZERO, prompt, evidence_id, event, phase_gate
	)
	var parcel_scene: PackedScene = load(COLLECTION_PARCEL)
	if parcel_scene:
		var parcel: Node3D = parcel_scene.instantiate()
		parcel.name = "CollectionParcel"
		parcel.position.y = 0.45
		parcel.scale = Vector3.ONE * 0.7
		target.add_child(parcel)
	var marker := MeshInstance3D.new()
	marker.name = "RouteMarker"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.16
	mesh.bottom_radius = 0.16
	mesh.height = 0.06
	marker.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.07, 0.65, 0.84, 0.95)
	material.emission_enabled = true
	material.emission = Color(0.03, 0.5, 0.75)
	material.emission_energy_multiplier = 0.7
	marker.material_override = material
	target.add_child(marker)
	var label := Label3D.new()
	label.name = "StreetEvidenceLabel"
	label.text = evidence_id.to_upper().replace("M02_", "")
	label.position.y = 0.65
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 28
	label.modulate = Color(0.72, 0.92, 1.0)
	target.add_child(label)
	world.add_child(target)


func _add_interactable_to(
	parent: Node,
	target_name: String,
	position: Vector3,
	prompt: String,
	evidence_id: String,
	event: String,
	phase_gate: String,
) -> void:
	var target := Node3D.new()
	target.name = target_name
	target.position = position
	target.set_script(load(INTERACTABLE_SCRIPT))
	target.set("prompt_text", prompt)
	target.set("mission_number", 2)
	target.set("campaign_mission_id", "M02_THE_COLLECTION_ROUTE")
	target.set("objective_index", 0)
	target.set("evidence_id", evidence_id)
	target.set("world_event", event)
	target.set("required_phase", phase_gate)
	parent.add_child(target)
