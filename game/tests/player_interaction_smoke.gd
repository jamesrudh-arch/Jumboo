extends SceneTree

const CampaignStateScript = preload("res://campaign/campaign_state.gd")
const MissionRuntimeScript = preload("res://campaign/mission_runtime.gd")
const MissionDefinitionScript = preload("res://campaign/mission_definition.gd")
const InteractionTargetScript = preload("res://campaign/interaction_target.gd")
const InteractionAgentScript = preload("res://campaign/player_interaction_agent.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("run_test")


func check(condition: bool, label: String) -> void:
	if condition:
		print("PLAYER_INTERACTION PASS: " + label)
	else:
		failures += 1
		push_error("PLAYER_INTERACTION FAIL: " + label)


func run_test() -> void:
	var suffix := str(Time.get_ticks_usec())
	var state = CampaignStateScript.new()
	state.save_path = "user://interaction_smoke_%s.json" % suffix
	state.temp_path = state.save_path + ".tmp"
	state.backup_path = state.save_path + ".bak"
	root.add_child(state)
	var runtime = MissionRuntimeScript.new()
	runtime.campaign_state = state
	root.add_child(runtime)
	var mission = MissionDefinitionScript.new()
	mission.mission_id = "TEST_CONTEXTUAL_INTERACTION"
	mission.objectives.assign([{"id": "talk", "event": "talk", "target": "npc_01", "required": true}])
	check(runtime.start_definition(mission), "interaction test mission starts")

	var actor := Node3D.new()
	actor.name = "InteractionActor"
	root.add_child(actor)
	var sensor := Area3D.new()
	sensor.collision_layer = 0
	sensor.collision_mask = 2
	actor.add_child(sensor)
	var sensor_shape := CollisionShape3D.new()
	var reach := SphereShape3D.new()
	reach.radius = 3.0
	sensor_shape.shape = reach
	sensor.add_child(sensor_shape)
	var prompt := Label.new()
	root.add_child(prompt)
	var touch_button := Button.new()
	root.add_child(touch_button)
	var agent := Node.new()
	agent.set_script(InteractionAgentScript)
	agent.actor = actor
	agent.sensor = sensor
	agent.prompt_label = prompt
	agent.touch_interaction_button = touch_button
	agent.mission_runtime = runtime
	actor.add_child(agent)

	var npc_target = InteractionTargetScript.new()
	npc_target.interaction_id = "npc_conversation"
	npc_target.prompt = "Speak"
	npc_target.event_type = "talk"
	npc_target.event_target = "npc_01"
	npc_target.one_shot = true
	npc_target.collision_layer = 2
	npc_target.collision_mask = 0
	var target_shape := CollisionShape3D.new()
	var target_radius := SphereShape3D.new()
	target_radius.radius = 0.45
	target_shape.shape = target_radius
	npc_target.add_child(target_shape)
	root.add_child(npc_target)
	npc_target.position = Vector3(0.0, 0.0, -1.0)

	await physics_frame
	await physics_frame
	agent._refresh_focus()
	check(agent._focused == npc_target, "nearest in-range NPC becomes contextual focus")
	check(
		prompt.visible and prompt.text.contains("Speak"),
		"on-screen prompt reflects the focused object"
	)
	touch_button.pressed.emit()
	check(
		runtime.is_objective_complete("talk"),
		"touch interaction routes the NPC event into mission objectives"
	)
	check(not npc_target.can_interact(actor), "one-shot NPC interaction cannot be farmed")
	agent._refresh_focus()
	check(agent._focused == null and not prompt.visible, "consumed target clears focus and prompt")

	print("PLAYER_INTERACTION RESULT failures=%d" % failures)
	quit(1 if failures else 0)
