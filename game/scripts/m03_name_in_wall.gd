extends Node
## Bespoke M03 controller: authored evidence chain, service-stair traversal, cavity discovery,
## tenant choice and timed roof escape. The controller rejects stale/out-of-order source events.

signal phase_changed(phase: String)
signal objective_done(index: int)
signal checkpoint_saved(label: String)
signal consequence(key: String)

const MISSION := 3
const TARGET_SCRIPT := preload("res://scripts/m03_target.gd")
const TENEMENT_SCENE := "res://assets/models/m03_ashfield_tenement.glb"
const CAMPAIGN_SAVE := "user://campaign_save.json"
const MISSION_SAVE := "user://m03_checkpoint.json"
const OBJECTIVES := [
	"Inspect the mark",
	"Compare it with Theo's old messages",
	"Enter the tenement through a service stair",
	"Locate the cavity",
	"Escape before the landlord's watchers return",
]
const EVENT_CONTRACT := {
	"ScratchedMark": {"source":"M03_SOURCE_MARK", "event":"M03_EVT_01_MARK"},
	"TheoMessages": {"source":"M03_SOURCE_MESSAGES", "event":"M03_EVT_02_MESSAGES"},
	"ServiceDoor": {"source":"M03_SOURCE_SERVICE_DOOR", "event":"M03_EVT_03_DOOR"},
	"WallCavity": {"source":"M03_SOURCE_CAVITY", "event":"M03_EVT_04_CAVITY"},
	"RoofExit": {"source":"M03_SOURCE_ROOF_EXIT", "event":"M03_EVT_05_ESCAPE"},
}
const WATCHER_RETURN_SECONDS := 110.0
const RETRY_SECONDS := 110.0

var runtime: Node
var world: Node3D
var player: CharacterBody3D
var dialogue: Node
var tenement: Node3D
var entry_hinge: Node3D
var tenant: Node
var mags: Node
var hud_status: Label
var exit_button: Button

var _blocked := true
var _objective := 0
var _done := [false, false, false, false, false]
var _events_seen: Dictionary = {}
var _evidence: Dictionary = {}
var _decision := ""
var _door_open := false
var _mags_spoken := false
var _cavity_found := false
var _alert_remaining := 0.0
var _alert_elapsed := 0.0
var _retry_count := 0
var _completed := false
var _phase := "locked"
var _watcher_light: SpotLight3D
var _watcher_light_phase := 0.0


func _ready() -> void:
	add_to_group("mission_controller")
	add_to_group("m03_mission")
	world = get_parent() as Node3D
	player = world.get_node_or_null("Player") as CharacterBody3D
	dialogue = world.get_node_or_null("Dialogue")
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		runtime = n
		break
	if not player or not runtime:
		push_error("M03: inherited Ashfield player/runtime missing")
		return
	if dialogue and dialogue.has_signal("choice_made") and not dialogue.choice_made.is_connected(_on_choice_made):
		dialogue.choice_made.connect(_on_choice_made)
	_load_campaign()
	if not runtime.completed.has(2) or not bool(runtime.completed.get(2, false)):
		call_deferred("_show_locked_state")
		return
	runtime.begin(MISSION)
	call_deferred("_finish_m03_setup")


func _finish_m03_setup() -> void:
	_configure_ashfield()
	_spawn_tenement()
	_spawn_cast_and_targets()
	_create_status()
	set_process(true)
	if not _load_checkpoint():
		_begin_mission()
	else:
		_restore_world_from_checkpoint()
	print("M03 READY A Name in the Wall; five authored objectives; Ashfield tenement cells loaded")


func _load_campaign() -> void:
	if not FileAccess.file_exists(CAMPAIGN_SAVE):
		return
	var raw := FileAccess.get_file_as_string(CAMPAIGN_SAVE)
	var parsed = JSON.parse_string(raw)
	if parsed is Dictionary:
		if parsed.has("mission_state") and parsed["mission_state"] is Dictionary:
			runtime.load_from_state(parsed["mission_state"])
		else:
			runtime.load_from(CAMPAIGN_SAVE)


func _show_locked_state() -> void:
	_blocked = true
	_phase = "locked"
	player.can_move = false
	var layer := CanvasLayer.new()
	layer.name = "M03CampaignGate"
	layer.layer = 20
	var panel := PanelContainer.new()
	panel.anchor_left = .5
	panel.anchor_top = .5
	panel.anchor_right = .5
	panel.anchor_bottom = .5
	panel.offset_left = -330
	panel.offset_top = -86
	panel.offset_right = 330
	panel.offset_bottom = 86
	var box := VBoxContainer.new()
	panel.add_child(box)
	var label := Label.new()
	label.text = "A NAME IN THE WALL\nComplete M02: The Collection Route to unlock this mission."
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var back := Button.new()
	back.text = "RETURN TO THE COLLECTION ROUTE"
	back.custom_minimum_size.y = 54
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/m02_collection_route.tscn"))
	box.add_child(back)
	layer.add_child(panel)
	world.add_child(layer)
	print("M03 LOCKED requires completed mission 2 in campaign save")


func _configure_ashfield() -> void:
	# Reuse the Ashfield district, player rig, camera, touchscreen controls and HUD; remove M01-only clues.
	for node in get_tree().get_nodes_in_group("interactable"):
		if node.name not in ["NPC_Mags"]:
			node.queue_free()
	for npc in ["NPC_Calloway", "Enforcer_1", "Enforcer_2"]:
		var old := world.get_node_or_null(npc)
		if old:
			old.queue_free()
	player.global_position = Vector3(0.0, .96, 6.2)
	player.rotation.y = PI
	player.can_move = true

	var old_mags := world.get_node_or_null("NPC_Mags")
	if old_mags:
		old_mags.queue_free()


func _spawn_tenement() -> void:
	var packed := load(TENEMENT_SCENE) as PackedScene
	if not packed:
		push_error("M03: missing Blender-authored Ashfield tenement " + TENEMENT_SCENE)
		return
	tenement = packed.instantiate() as Node3D
	tenement.name = "M03AshfieldTenement"
	tenement.position = Vector3(-3.0, 0.0, -8.0)
	world.add_child(tenement)
	entry_hinge = tenement.find_child("ServiceDoorHinge", true, false) as Node3D
	_add_tenement_collision()
	_spawn_watcher_return_cue()


func _spawn_cast_and_targets() -> void:
	mags = _spawn_named_npc("Mags", "Mags", "m03_mags", "res://assets/models/mags_hero.glb", Vector3(2.6,0,-.4))
	tenant = _spawn_named_npc("Tenant", "Tenant", "m03_tenant", "res://assets/models/lila_hero.glb", Vector3(-6.2,6.4,-11.4))
	# The tenant currently borrows the existing rigged cast asset pending a separately authored supporting-cast model;
	# do not interpret this as final tenant likeness approval.
	if mags and mags.has_signal("spoken_to"):
		mags.spoken_to.connect(_on_npc_spoken)
	if tenant and tenant.has_signal("spoken_to"):
		tenant.spoken_to.connect(_on_npc_spoken)
	_create_target("ScratchedMark", "Inspect the scratched mark", "SCRATCHED MARK", Vector3(-4.0,1.85,-2.55), 0, "M03_SOURCE_MARK", "M03_EVT_01_MARK")
	_create_target("TheoMessages", "Compare Theo's old messages", "THEO'S SAVED MESSAGE", Vector3(2.2,.7,-1.0), 1, "M03_SOURCE_MESSAGES", "M03_EVT_02_MESSAGES")
	_create_target("ServiceDoor", "Open the service-stair door", "SERVICE STAIR", Vector3(-3.48,1.0,-2.25), 2, "M03_SOURCE_SERVICE_DOOR", "M03_EVT_03_DOOR")
	_create_target("WallCavity", "Inspect the concealed wall cavity", "PLASTER SEAM", Vector3(-6.75,6.95,-10.8), 3, "M03_SOURCE_CAVITY", "M03_EVT_04_CAVITY")
	_create_target("RoofExit", "Leave across the roof", "ROOF ACCESS", Vector3(-4.5,9.9,-11.5), 4, "M03_SOURCE_ROOF_EXIT", "M03_EVT_05_ESCAPE")


func _spawn_named_npc(node_name: String, label: String, key: String, model_path: String, pos: Vector3) -> Node:
	var actor := CharacterBody3D.new()
	actor.name = node_name
	actor.position = pos
	actor.collision_layer = 2
	actor.collision_mask = 1
	actor.set_script(load("res://scripts/npc.gd"))
	actor.set("npc_name", label)
	actor.set("dialogue_key", key)
	actor.set("faces_player", true)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .31
	capsule.height = 1.8
	shape.shape = capsule
	actor.add_child(shape)
	var model := Node3D.new()
	model.name = "Model"
	actor.add_child(model)
	var packed := load(model_path) as PackedScene
	if packed:
		var body := packed.instantiate()
		body.name = "Body"
		model.add_child(body)
	else:
		push_error("M03: cast source missing " + model_path)
	world.add_child(actor)
	return actor


func _create_target(key: String, prompt: String, display: String, pos: Vector3, objective_index: int,
		source: String, event: String) -> Node3D:
	var target := Node3D.new()
	target.name = key
	target.set_script(TARGET_SCRIPT)
	target.set("target_key", key)
	target.set("prompt_text", prompt)
	target.set("source_entity_id", source)
	target.set("event_id", event)
	target.set("mission", self)
	target.position = pos
	var marker := MeshInstance3D.new()
	marker.name = "EvidenceCue"
	var mesh := SphereMesh.new()
	mesh.radius = .11
	mesh.height = .22
	marker.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.73,.48,.23)
	mat.emission_enabled = true
	mat.emission = Color(.35,.16,.045)
	mat.emission_energy_multiplier = .35
	marker.material_override = mat
	target.add_child(marker)
	var caption := Label3D.new()
	caption.name = "ClueCaption"
	caption.text = display
	caption.font_size = 28
	caption.pixel_size = .004
	caption.position = Vector3(0,.42,0)
	caption.modulate = Color(.91,.78,.56,.85)
	target.add_child(caption)
	world.add_child(target)
	return target


func _add_tenement_collision() -> void:
	# Source geometry has three levels and stair treads. Explicit box collision is lower-cost on mobile,
	# preserves the switchback stairwell, and avoids a giant concave shell trapping an interior player.
	for level in range(4):
		var y := 3.2 * level
		_add_box_body("HallFloorLeft_%d" % level, Vector3(-4.4, y-.10, -2.3), Vector3(1.2,.24,11.0))
		_add_box_body("HallFloorMain_%d" % level, Vector3(-1.4, y-.10, -.1), Vector3(7.2,.24,11.0))
		_add_box_body("HallFloorRight_%d" % level, Vector3(4.55, y-.10, -.1), Vector3(.9,.24,11.0))
		# Stair landing bridges connect the switchback flights to the walkable hall floor.
		if level > 0:
			var land_z := -.65 if level % 2 == 1 else 3.35
			_add_box_body("StairLanding_%d" % level, Vector3(3.12,y-.11,land_z), Vector3(1.72,.24,1.45))
	# Ground floor plane across the lobby plus three flights of 15 individual walkable treads.
	_add_box_body("TenementGroundFloor", Vector3(-.45,-.12,-.1), Vector3(9.4,.24,11.0))
	for flight in range(3):
		var low := float(flight)*3.2
		var z_start := 3.65 if flight % 2 == 0 else -.65
		var direction := -1.0 if flight % 2 == 0 else 1.0
		for i in range(15):
			var y := low + float(i+1)*.2 - .075
			var z := z_start + direction*(float(i)+.5)*(4.0/15.0)
			_add_box_body("StairTread_%d_%02d" % [flight,i], Vector3(3.12,y,z), Vector3(1.48,.16,.30))
	# Structural perimeter: deliberate opening at the ground-floor service entrance.
	for level in range(4):
		var y := 1.55 + float(level)*3.2
		_add_box_body("WestMasonry_%d"%level,Vector3(-4.82,y,-.1),Vector3(.36,3.1,11.2))
		_add_box_body("EastMasonry_%d"%level,Vector3(4.82,y,-.1),Vector3(.36,3.1,11.2))
		_add_box_body("RearMasonry_%d"%level,Vector3(0,y,-5.7),Vector3(9.6,3.1,.38))
		if level > 0:
			_add_box_body("FrontMasonryWest_%d"%level,Vector3(-4.3,y,5.72),Vector3(.6,3.1,.42))
			_add_box_body("FrontMasonryEast_%d"%level,Vector3(4.3,y,5.72),Vector3(.6,3.1,.42))
	# The service entry is a real hinged object with collision, not an objective marker that teleports the player.
	if entry_hinge:
		var body := StaticBody3D.new()
		body.name = "ServiceDoorCollision"
		var shape := CollisionShape3D.new()
		var door_box := BoxShape3D.new()
		door_box.size = Vector3(.96,2.18,.18)
		shape.shape = door_box
		body.add_child(shape)
		body.position = Vector3(.48,1.09,0)
		entry_hinge.add_child(body)


func _add_box_body(node_name: String, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	tenement.add_child(body)


func _spawn_watcher_return_cue() -> void:
	# The deadline is driven by actual mission state. A moving warm search beam sweeps the stairwell as
	# the return window closes; it is feedback, not a substitute for a future dedicated watcher cast asset.
	_watcher_light = SpotLight3D.new()
	_watcher_light.name = "ReturningWatchersSearchBeam"
	_watcher_light.light_color = Color(1.0,.57,.25)
	_watcher_light.light_energy = 0.0
	_watcher_light.spot_range = 11.0
	_watcher_light.spot_angle = 34.0
	_watcher_light.shadow_enabled = false
	_watcher_light.position = Vector3(0,1.6,-4.4)
	world.add_child(_watcher_light)


func _create_status() -> void:
	var layer := CanvasLayer.new()
	layer.name = "M03ExposureHUD"
	layer.layer = 6
	var panel := PanelContainer.new()
	panel.anchor_left=1.0;panel.anchor_right=1.0;panel.anchor_top=0.0;panel.anchor_bottom=0.0
	panel.offset_left=-350;panel.offset_right=-20;panel.offset_top=112;panel.offset_bottom=166
	hud_status=Label.new()
	hud_status.name="ReturnWindow"
	hud_status.text="WATCHERS: NOT ALERTED"
	hud_status.add_theme_font_size_override("font_size",18)
	panel.add_child(hud_status)
	layer.add_child(panel)
	var done_panel := PanelContainer.new()
	done_panel.name="M03MissionComplete"
	done_panel.anchor_left=.5;done_panel.anchor_right=.5;done_panel.anchor_top=.78;done_panel.anchor_bottom=.78
	done_panel.offset_left=-310;done_panel.offset_right=310;done_panel.offset_top=-36;done_panel.offset_bottom=36
	done_panel.visible=false
	var done_label:=Label.new();done_label.text="M03 COMPLETE  ·  THE DEBT STUB NAMES A DUNNE ACCOUNT"
	done_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	done_panel.add_child(done_label);layer.add_child(done_panel)
	world.add_child(layer)
	var continue_button:=Button.new()
	continue_button.name="ContinueCampaign"
	continue_button.text="MISSION COMPLETE · CONTINUE CAMPAIGN"
	continue_button.custom_minimum_size=Vector2(440,56)
	continue_button.anchor_left=.5;continue_button.anchor_right=.5;continue_button.anchor_top=.88;continue_button.anchor_bottom=.88
	continue_button.offset_left=-220;continue_button.offset_right=220;continue_button.offset_top=-28;continue_button.offset_bottom=28
	continue_button.visible=false
	continue_button.pressed.connect(func(): print("M03 COMPLETE: M04 is next in production; no unbuilt mission is launched."))
	layer.add_child(continue_button)
	exit_button=continue_button
	set_meta("complete_panel",done_panel)
	set_meta("complete_label",done_label)


func _begin_mission() -> void:
	_blocked=false
	_phase="investigate_mark"
	_objective=_first_incomplete()
	if _objective == 0:
		_say("MARCUS","A mark from a collection stop. Theo used that shape when we were kids.")
	else:
		_restore_world_from_checkpoint()
	emit_signal("phase_changed",_phase)
	_update_hud()


func mission_title() -> String:
	return "MISSION 03  ·  A NAME IN THE WALL"


func objective_count() -> int:
	return OBJECTIVES.size()


func objective_label(index: int) -> String:
	return OBJECTIVES[index] if index >= 0 and index < OBJECTIVES.size() else ""


func objective_is_done(index: int) -> bool:
	return index >= 0 and index < _done.size() and bool(_done[index])


func can_interact_target(key: String) -> bool:
	if _blocked or _completed:
		return false
	match key:
		"ScratchedMark": return _objective == 0
		"TheoMessages": return _objective == 1 and _evidence.has("M03_EVT_01_MARK")
		"ServiceDoor": return _objective == 2 and not _door_open
		"WallCavity": return _objective == 3 and _inside_cavity_approach()
		"RoofExit": return _objective == 4 and _decision != "" and _cavity_found and _inside_roof_approach()
	return false


func handle_target_event(key: String, source_entity_id: String, event_id: String, _by: Node) -> Dictionary:
	if event_id.is_empty() or source_entity_id.is_empty():
		return {"ok":false,"why":"missing_provenance"}
	var contract:Dictionary=EVENT_CONTRACT.get(key,{})
	if contract.is_empty() or String(contract.get("event","")) != event_id \
			or String(contract.get("source","")) != source_entity_id:
		return {"ok":false,"why":"source_contract_mismatch"}
	if _events_seen.has(event_id):
		return {"ok":false,"why":"duplicate_event","event_id":event_id}
	if not can_interact_target(key):
		return {"ok":false,"why":"objective_or_location_gate"}
	var source_node := world.get_node_or_null(key) as Node3D
	if not source_node or not is_instance_valid(_by) or not (_by is Node3D):
		return {"ok":false,"why":"source_or_player_missing"}
	var reach := float(source_node.get("interact_range"))
	if (_by as Node3D).global_position.distance_to(source_node.global_position) > reach + .1:
		return {"ok":false,"why":"out_of_reach"}
	_events_seen[event_id]=true
	_evidence[event_id]=source_entity_id
	match key:
		"ScratchedMark":
			_evidence["mark_description"]="scratched childhood symbol at collection stop"
			_complete_objective(0,"inspect_mark")
			_phase="compare_messages"
			_say("MARCUS","Same broken circle. I need Theo's old messages before I go inside.")
		"TheoMessages":
			_evidence["theo_message_match"]="same mark; Theo's childhood messages"
			runtime.flags["m03_mark_matches_theo_messages"]=true
			_complete_objective(1,"compare_theo_messages")
			_phase="open_service_stair"
			_say("MARCUS","The old messages confirm the mark. The service stair is the way up.")
		"ServiceDoor":
			_door_open=true
			_phase="service_stair_open"
			if entry_hinge:
				var tween:=create_tween()
				tween.tween_property(entry_hinge,"rotation:y",-PI*.48,.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_say("MARCUS","The service stair is open. I still have to get inside and climb it.")
		"WallCavity":
			_cavity_found=true
			_evidence["coded_debt_stub"]="recovered"
			_evidence["cut_photograph"]="recovered"
			_evidence["Dunne_account_initials"]="verified on coded debt stub"
			runtime.flags["m03_debt_stub_recovered"]=true
			runtime.flags["m03_blue_ledger_first_reference"]=true
			_complete_objective(3,"locate_cavity")
			_phase="tenant_choice"
			_alert_remaining=WATCHER_RETURN_SECONDS
			_alert_elapsed=0.0
			_say("MARCUS","A coded debt stub and half a photograph. The account points back to Dunne—and the Blue Ledger.")
			_say("MARCUS","The tenant is here. I need to decide whether to pay the overdue rent or take the photograph without consent.")
		"RoofExit":
			if _alert_remaining <= 0.0:
				return {"ok":false,"why":"watchers_returned"}
			_evidence[event_id] = source_entity_id
			_complete_objective(4,"escape_before_watchers")
			_finish_mission()
	return {"ok":true,"event_id":event_id,"source_entity_id":source_entity_id}


func _inside_service_stair() -> bool:
	var p:=player.global_position
	return p.x >= -1.05 and p.x <= 1.25 and p.z >= -5.25 and p.z <= -3.6 and p.y < 1.55


func _inside_cavity_approach() -> bool:
	var p:=player.global_position
	return p.y >= 5.75 and p.y <= 7.65 and p.x >= -7.8 and p.x <= -5.1 and p.z >= -12.6 and p.z <= -9.0


func _inside_roof_approach() -> bool:
	var p:=player.global_position
	return p.y >= 8.9 and p.x >= -6.2 and p.x <= -2.7 and p.z >= -13.2 and p.z <= -9.7


func _process(delta: float) -> void:
	if _blocked or _completed or not is_instance_valid(player):
		return
	if _objective == 2 and _door_open and _inside_service_stair():
		_evidence["service_stair_position"]=[player.global_position.x,player.global_position.y,player.global_position.z]
		_complete_objective(2,"entered_service_stair")
		_phase="climb_to_cavity"
		_say("MARCUS","Inside. The stair turns above the landing. Keep off the front gallery.")
	if _cavity_found and _alert_remaining > 0.0:
		_alert_remaining=maxf(0.0,_alert_remaining-delta)
		_alert_elapsed+=delta
		_watcher_light_phase+=delta
		if _watcher_light:
			_watcher_light.light_energy=1.1+0.5*sin(_watcher_light_phase*1.8)
			_watcher_light.rotation.y=sin(_watcher_light_phase*.6)*.6
		if hud_status:
			hud_status.text="WATCHERS RETURN IN  %02d:%02d" % [int(_alert_remaining)/60,int(_alert_remaining)%60]
		if _alert_remaining <= 0.0:
			_retry_from_watchers()
	elif hud_status:
		hud_status.text="WATCHERS: NOT ALERTED" if not _cavity_found else "ROOF EXIT OPEN"


func _on_npc_spoken(_npc: Node, key: String) -> void:
	if _blocked or _completed:
		return
	if key == "m03_mags" and not _mags_spoken:
		_mags_spoken=true
		_say("MAGS","I saw the same scratched mark at the collection stop. Theo used that mark in the messages you kept.")
	elif key == "m03_tenant" and _cavity_found and _decision.is_empty():
		_open_tenant_choice()


func can_interact_npc(key: String) -> bool:
	if _blocked or _completed:
		return false
	if key == "m03_mags": return not _mags_spoken
	if key == "m03_tenant": return _cavity_found and _decision.is_empty()
	return false


func _open_tenant_choice() -> void:
	if not dialogue or not dialogue.has_method("ask"):
		push_error("M03: dialogue UI missing; cannot present tenant choice")
		return
	dialogue.ask("TENANT", "The rent is overdue. Do you pay it and ask before taking the photograph, or take the photograph without consent?", [
		{"id":"m03_pay_rent","text":"Pay the overdue rent; ask permission and keep the tenant safe as a witness."},
		{"id":"m03_take_photo","text":"Take the photograph without consent; leave the rent unpaid."},
	])


func _on_choice_made(option: String) -> void:
	if _blocked or _completed or not _decision.is_empty():
		return
	if option not in ["m03_pay_rent","m03_take_photo"]:
		return
	if not runtime.record_decision(MISSION,option):
		return
	_decision=option
	if option == "m03_pay_rent":
		# The dossier specifies a rent payment but no numeric amount or starting wallet. Persist the named
		# cash transaction without inventing an amount; this is an explicit economy integration follow-up.
		runtime.flags["m03_rent_paid"]=true
		runtime.flags["m03_cash_transaction"]="overdue_rent"
		runtime.flags["m03_tenant_safe_witness"]=true
		runtime.flags["m03_photo_consent"]=true
		_evidence["photo_consent"]="tenant safe witness"
		_phase="escape_with_witness"
		_say("MARCUS","Rent is covered. They can come back to the tenant, not to the evidence.")
	else:
		runtime.flags["m03_photo_without_consent"]=true
		runtime.flags["m03_tenant_distrust"]=true
		runtime.flags["m03_tenant_safe_witness"]=false
		_evidence["photo_consent"]="not obtained"
		_phase="escape_with_unconsented_photo"
		_say("MARCUS","I have the photograph. The tenant saw me take it.")
	# Only the chosen branch's named consequences are written; the opposite branch remains absent/false.
	_save_checkpoint("tenant_choice")
	_update_hud()


func can_interact_target_for_test(key: String) -> bool:
	return can_interact_target(key)


func _complete_objective(index: int, checkpoint: String) -> void:
	if index != _objective or index < 0 or index >= _done.size() or _done[index]:
		return
	_done[index]=true
	if runtime:
		runtime.complete_objective(MISSION,index)
	objective_done.emit(index)
	print("M03 OBJECTIVE index=%d id=M03_OBJ_%02d text=%s" % [index,index+1,OBJECTIVES[index]])
	_objective=_first_incomplete()
	_save_checkpoint(checkpoint)
	_update_hud()


func _first_incomplete() -> int:
	for i in _done.size():
		if not bool(_done[i]): return i
	return _done.size()


func _finish_mission() -> void:
	if _completed or _decision.is_empty() or not _done.all(func(v): return bool(v)):
		return
	_completed=true
	_phase="complete"
	runtime.flags["m03_cavity_evidence_verified"]=true
	runtime.flags["m03_tenant_branch"]=_decision
	runtime.flags["m03_mission_complete"]=true
	var result:Dictionary=runtime.finish(MISSION)
	if not bool(result.get("ok",false)):
		_completed=false
		push_error("M03: mission runtime refused completion: "+str(result))
		return
	runtime.save_to(CAMPAIGN_SAVE)
	_save_checkpoint("mission_complete")
	if hud_status: hud_status.text="ROUTE CLEAR · EVIDENCE PRESERVED"
	var panel=get_meta("complete_panel",null)
	if is_instance_valid(panel):panel.visible=true
	if exit_button:exit_button.visible=true
	player.can_move=false
	phase_changed.emit(_phase)
	consequence.emit("m03_named_dunne_account_and_blue_ledger_reference")
	_say("MARCUS","The debt stub carries Dunne's account initials. This is the first line back to the Blue Ledger.")
	print("M03 CONSEQUENCE decision=%s safe_witness=%s distrust=%s; campaign saved" % [
		_decision,str(bool(runtime.flags.get("m03_tenant_safe_witness",false))),str(bool(runtime.flags.get("m03_tenant_distrust",false)))])


func _retry_from_watchers() -> void:
	_retry_count+=1
	_alert_remaining=RETRY_SECONDS
	_alert_elapsed=0.0
	_watchers_tell()
	# Restore to the authored upper-floor stair checkpoint. Evidence, decision and earlier objectives persist;
	# the watched route resets and the player gets one new return window rather than a silent softlock.
	player.global_position=Vector3(.12,6.55,-4.65)
	player.velocity=Vector3.ZERO
	if hud_status:hud_status.text="WATCHERS RETURNED · CHECKPOINT RESTORED (%d)"%_retry_count
	runtime.flags["m03_watchers_retry_count"]=_retry_count
	_save_checkpoint("watcher_retry")
	print("M03 RETRY watcher_window_reset count=%d; preserved_evidence=%d decision=%s"%[_retry_count,_evidence.size(),_decision])


func _watchers_tell() -> void:
	_say("MARCUS","Footsteps on the lower landing. The roof route is still open; move.")


func _say(speaker: String, line: String) -> void:
	if dialogue and dialogue.has_method("say"):
		dialogue.say(speaker,line)
	else:
		print("M03 DIALOGUE %s: %s"%[speaker,line])


func _update_hud() -> void:
	if hud_status and not _cavity_found:hud_status.text="WATCHERS: NOT ALERTED"
	phase_changed.emit(_phase)


func _save_checkpoint(label: String) -> void:
	if not runtime:return
	var payload:Dictionary={
		"version":1,"objective":_objective,"done":_done.duplicate(),"phase":_phase,"completed":_completed,
		"events_seen":_events_seen.duplicate(),"evidence":_evidence.duplicate(),"decision":_decision,
		"door_open":_door_open,"mags_spoken":_mags_spoken,"cavity_found":_cavity_found,
		"alert_remaining":_alert_remaining,"alert_elapsed":_alert_elapsed,"retry_count":_retry_count,
		"mission_state":runtime.save_state(),
	}
	var f:=FileAccess.open(MISSION_SAVE,FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(payload));f.close()
	runtime.save_to(CAMPAIGN_SAVE)
	checkpoint_saved.emit(label)


func _load_checkpoint() -> bool:
	if not FileAccess.file_exists(MISSION_SAVE):return false
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(MISSION_SAVE))
	if not parsed is Dictionary or int(parsed.get("version",0))!=1:return false
	if not runtime.load_from_state(parsed.get("mission_state",{})):return false
	var saved_done=parsed.get("done",[])
	if saved_done is Array and saved_done.size()==_done.size():
		_done.clear();_done.assign(saved_done)
	_objective=clampi(int(parsed.get("objective",_first_incomplete())),0,_done.size())
	_phase=String(parsed.get("phase","investigate_mark"))
	_completed=bool(parsed.get("completed",false))
	_events_seen=parsed.get("events_seen",{}).duplicate()
	_evidence=parsed.get("evidence",{}).duplicate()
	_decision=String(parsed.get("decision",""))
	_door_open=bool(parsed.get("door_open",false))
	_mags_spoken=bool(parsed.get("mags_spoken",false))
	_cavity_found=bool(parsed.get("cavity_found",false))
	_alert_remaining=float(parsed.get("alert_remaining",0.0))
	_alert_elapsed=float(parsed.get("alert_elapsed",0.0))
	_retry_count=int(parsed.get("retry_count",0))
	return true


func _restore_world_from_checkpoint() -> void:
	if _door_open and entry_hinge:
		entry_hinge.rotation.y=-PI*.48
	if _completed:
		player.can_move=false
		if exit_button:exit_button.visible=true
		var panel=get_meta("complete_panel",null)
		if is_instance_valid(panel):panel.visible=true
	if _cavity_found and _alert_remaining<=0.0 and not _completed:
		_alert_remaining=RETRY_SECONDS
	_update_hud()


func current_phase() -> String:
	return _phase


func active_objective_index() -> int:
	return _objective


func event_records() -> Dictionary:
	return _events_seen.duplicate(true)


func consequence_state() -> Dictionary:
	return {
		"decision":_decision,
		"safe_witness":bool(runtime.flags.get("m03_tenant_safe_witness",false)) if runtime else false,
		"distrust":bool(runtime.flags.get("m03_tenant_distrust",false)) if runtime else false,
	}
