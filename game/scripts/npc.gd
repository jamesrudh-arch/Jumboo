extends CharacterBody3D
## A named story NPC: stands, idles, turns to face the player, and can be talked to.
##
## M01 requires Mags and Calloway specifically, and later districts need inhabitants who are not enemies.
## This is the same actor for both: `npc_name` and `dialogue_key` are data, and `hostile` switches it to
## the combat path used by enemy.gd.

@export var npc_name: String = "NPC"
@export var dialogue_key: String = ""
@export var interact_range := 2.6
@export var faces_player := true

const AnimResolver = preload("res://scripts/anim_resolver.gd")

var _model: Node3D = null
var _anim: AnimationPlayer = null
var _talked := false
var _player: Node3D = null
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

signal spoken_to(npc: Node, key: String)


func _ready() -> void:
	add_to_group("interactable")
	add_to_group("npc")
	_model = get_node_or_null("Model")
	_anim = _find_anim(self)
	for n in get_tree().get_nodes_in_group("player"):
		_player = n
		break
	# UAL clip names; "Idle" alone never matched, so NPCs stood in a crouched guard stance.
	AnimResolver.play(_anim, "idle")


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_anim(c)
		if r:
			return r
	return null


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	velocity.x = 0.0
	velocity.z = 0.0
	move_and_slide()
	if faces_player and _player and _model:
		var d := _player.global_position - global_position
		d.y = 0.0
		if d.length() < interact_range * 2.5 and d.length() > 0.05:
			var want := atan2(d.x, d.z)
			_model.rotation.y = lerp_angle(_model.rotation.y, want, 4.0 * delta)


func can_interact() -> bool:
	if _talked:
		return false
	# Mission-critical conversations are one-shot interactions. Keep Mags unavailable after her
	# decision is recorded even after a scene reload, so a restored checkpoint cannot reopen/replay it.
	for mission in get_tree().get_nodes_in_group("mission_controller"):
		if dialogue_key == "talk_mags":
			var rt = mission.get("runtime")
			if rt != null and rt.decisions.has(1):
				return false
		if dialogue_key == "talk_calloway" and bool(mission.state.get("calloway_witness", false)):
			return false
	return true


func interact(by: Node) -> Dictionary:
	if not can_interact():
		return {"ok": false, "why": "already_talked"}
	_talked = true
	emit_signal("spoken_to", self, dialogue_key)
	return {"ok": true, "npc": npc_name, "key": dialogue_key}


func has_talked() -> bool:
	return _talked


## The HUD asks for `prompt_text` as a property; NPCs answer through a getter instead, so expose the
## same name as a computed value the controller can read.
var prompt_text: String:
	get:
		return "Talk to " + npc_name
