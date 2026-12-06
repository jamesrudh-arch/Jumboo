extends Node
## Mission 01 — "The Call".
##
## The opening beat, in the canon's approved order: Marcus wakes in the warehouse, the phone rings,
## he gets up, explores, takes what he needs from the rack, opens the roller door, crosses the yard,
## and steps into the neighbourhood.
##
## This is ONE mission. The remaining 47 are not built here (explicit scope instruction).

signal objective_changed(text: String)
signal mission_complete

enum Step {
	WAKE,
	ANSWER_PHONE,
	EXPLORE,
	TAKE_FROM_RACK,
	OPEN_DOOR,
	CROSS_YARD,
	REACH_STREET,
	DONE,
}

## Each step: the objective line, and what satisfies it.
const OBJECTIVES := {
	Step.WAKE: "Wake up.",
	Step.ANSWER_PHONE: "Answer the phone.",
	Step.EXPLORE: "Get your bearings.",
	Step.TAKE_FROM_RACK: "Take something from the rack.",
	Step.OPEN_DOOR: "Open the roller door.",
	Step.CROSS_YARD: "Cross the yard.",
	Step.REACH_STREET: "Step out into Cinder City.",
	Step.DONE: "Mission complete.",
}

const EXPLORE_TARGET := 3   # distinct objects to look at before the rack matters

var step: int = Step.WAKE
var player: Node3D
var level: Node3D
var hud: CanvasLayer

var _explored: Dictionary = {}
var _seen: Array[String] = []
var _t := 0.0
var _door_open := false


func _ready() -> void:
	print("MISSION 01 armed")
	set_process(true)


func begin() -> void:
	_announce()
	if hud and hud.has_method("set_objective"):
		hud.set_objective(OBJECTIVES[step])


func _process(delta: float) -> void:
	_t += delta

	# WAKE: after the character has been on his feet a moment, the phone rings.
	if step == Step.WAKE and _t > 1.5:
		_advance(Step.ANSWER_PHONE)

	# Interaction requests arriving from the player
	if player and player.has_method("update_nearest_interactable") and level:
		player.update_nearest_interactable(level.interactables)
		if hud and hud.has_method("set_prompt"):
			var n = player.nearest()
			if n:
				hud.set_prompt("[E] " + String(n.get_meta("label", "")))
			else:
				hud.set_prompt("")


func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if event.is_action_pressed("interact"):
		_on_interact()
	elif event.is_action_pressed("punch"):
		player.punch()
	elif event.is_action_pressed("heavy"):
		player.heavy()
	elif event.is_action_pressed("kick"):
		player.kick()
	elif event.is_action_pressed("dodge"):
		player.dodge()


func _on_interact() -> void:
	var id: String = player.try_interact()
	if id == "":
		return

	match id:
		"phone":
			if step == Step.ANSWER_PHONE:
				_say("Unknown number. \"You're awake. That's the first thing that had to be true.\"")
				_advance(Step.EXPLORE)
			else:
				_say("The screen is dark now. Call ended.")
		"bed":
			_say("Your bed. You did not sleep much.")
			_note_explored(id)
		"locker":
			_say("Clothes, a spare jacket, nothing worth stealing.")
			_note_explored(id)
		"mirror":
			_say("You look like the week did.")
			_note_explored(id)
		"workbench":
			_say("Someone has kept this tidy. Not you.")
			_note_explored(id)
		"bag":
			_say("The bag takes the hit and the room answers.")
			player.punch()
			_note_explored(id)
		"dummy":
			_say("Taped and padded. Hit far more than it deserved.")
			player.punch()
			_note_explored(id)
		"rack":
			if step == Step.EXPLORE or step == Step.TAKE_FROM_RACK:
				_say("Three of them. You take the one that fits your hand.")
				_advance(Step.TAKE_FROM_RACK)
				_advance(Step.OPEN_DOOR)
			else:
				_say("The rack. One gap in it now.")
		"door":
			if step == Step.OPEN_DOOR:
				if level and level.has_method("open_roller_door"):
					level.open_roller_door()
				_door_open = true
				_say("The door comes up and the yard light gets in.")
				_advance(Step.CROSS_YARD)
			elif _door_open:
				_say("The yard is open.")
			else:
				_say("The door is down. Deal with the rack first.")
		"gate":
			if step == Step.CROSS_YARD:
				_say("Past the gate the street starts, and the street knows your name.")
				_advance(Step.REACH_STREET)
				_advance(Step.DONE)
			else:
				_say("Stay in the yard. Not yet.")
		_:
			_say("Nothing here.")


func _note_explored(id: String) -> void:
	if _explored.has(id):
		return
	_explored[id] = true
	if step == Step.EXPLORE:
		_seen.append(id)
		if _seen.size() >= EXPLORE_TARGET:
			_advance(Step.TAKE_FROM_RACK)


func _advance(to: int) -> void:
	if to <= step:
		return
	step = to
	_announce()
	if hud and hud.has_method("set_objective"):
		hud.set_objective(OBJECTIVES[step])
	if step == Step.DONE:
		mission_complete.emit()
		print("MISSION 01 complete")


func _announce() -> void:
	print("OBJECTIVE %d %s" % [step, OBJECTIVES[step]])


func _say(line: String) -> void:
	print("SAY " + line)
	if hud and hud.has_method("show_line"):
		hud.show_line(line)
