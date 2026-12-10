extends Node
## Runs any of the 48 V10 missions as a playable sequence of world beats.
##
## M01 has a bespoke controller because it is the tutorial and its four investigation items feed one
## objective in a way nothing else does. Every other mission is played through this node, which takes the
## compiled plan from mission_plan.gd and turns each beat into something in the world:
##
##   investigate -> a searchable object you must walk to and examine
##   traverse    -> a location marker you must physically reach
##   acquire     -> an evidence object; taking it appends to the evidence chain
##   combat      -> a hostile squad (or the act boss) that must be dealt with
##   work        -> a site you must spend sustained effort at, with the evidence you already hold
##   decision    -> the mission's authored branching choice
##
## Everything comes from the plan, so a mission cannot have a beat the specification does not contain,
## and no mission can be missing one. The controller never hardcodes a mission number other than to look
## up which one it was told to run.

signal mission_started(number: int, title: String)
signal beat_changed(index: int, text: String, kind: String)
signal objective_done(index: int)
signal squad_spawned(beat_index: int, count: int)
signal squad_cleared(beat_index: int)
signal evidence_taken(id: String, total: int)
signal decision_requested(prompt: String)
signal decision_recorded(option: String)
signal mission_finished(number: int, result: Dictionary)
signal dialogue_requested(speaker: String, line: String)

const Plan = preload("res://scripts/mission_plan.gd")
const InteractableScript = preload("res://scripts/interactable.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const NPCScript = preload("res://scripts/npc.gd")

## How long a `work` beat takes at the site. Not a timer the player waits out blind: progress is only
## credited while the player is standing at the site, so leaving pauses it.
const WORK_SECONDS := 4.0
const WORK_RADIUS := 3.5
const ARRIVE_RADIUS := 2.6

@export var mission_number: int = 2
## Building the world is skipped when a test wants the state machine alone.
@export var build_world: bool = true

var plan: Dictionary = {}
var runtime = null
var world: Node3D = null

var current_beat: int = -1
var beats_done: Dictionary = {}          # beat index -> true
var work_progress: float = 0.0
var evidence: Array = []
var hostiles_alive: Dictionary = {}      # beat index -> Array[Node]
var phase: String = "idle"
var player: Node3D = null
var _beat_nodes: Dictionary = {}         # beat index -> Node3D


func _ready() -> void:
	add_to_group("mission_controller")
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		runtime = n
		break
	for n in get_tree().get_nodes_in_group("player"):
		player = n
		break


func start(number: int, district_root: Node3D = null) -> Dictionary:
	mission_number = number
	world = district_root
	var p := Plan.new()
	plan = p.compile(number)
	if plan.is_empty():
		push_error("MissionRunner: no plan for mission %d" % number)
		return {}
	phase = "running"
	current_beat = 0
	beats_done.clear()
	work_progress = 0.0
	evidence.clear()
	hostiles_alive.clear()
	_beat_nodes.clear()
	if runtime:
		runtime.begin(number)
	if build_world:
		_build_beats()
	emit_signal("mission_started", number, String(plan.get("title", "")))
	_announce(0)
	return plan


func plan_summary() -> Dictionary:
	var p := Plan.new()
	return {
		"number": mission_number,
		"title": String(plan.get("title", "")),
		"act": int(plan.get("act", 0)),
		"district": String(plan.get("district", "")),
		"beats": p.beat_count(plan),
		"hostiles": p.hostile_count(plan),
		"kinds": p.kind_counts(plan),
		"evidence": evidence.size(),
	}


# ------------------------------------------------------------------ world construction

func _build_beats() -> void:
	var root := world
	if root == null:
		root = get_parent() as Node3D
	if root == null:
		return
	for beat in plan.get("objectives", []):
		var node := _make_beat_node(beat)
		if node:
			_beat_nodes[int(beat["index"])] = node
			root.add_child(node)
	# The decision point is a person you go and find, not a menu that appears.
	var d: Dictionary = plan.get("decision", {})
	if not d.is_empty():
		var npc := _make_decision_npc(d)
		_beat_nodes[int(d["index"])] = npc
		root.add_child(npc)


func _make_beat_node(beat: Dictionary) -> Node3D:
	var kind := String(beat["kind"])
	var pos: Vector3 = beat["position"]
	match kind:
		"combat":
			var squad := Node3D.new()
			squad.name = "Squad_%02d" % int(beat["index"])
			squad.position = pos
			squad.set_meta("beat_index", int(beat["index"]))
			# Building the squad now would mean hostiles exist before the player is anywhere near; they are
			# spawned when the beat opens, which is also when a test can count them.
			return squad
		"traverse":
			return _make_marker(beat, pos)
		_:
			return _make_searchable(beat, pos)


## A reachable location. It has no collision so it cannot be a wall, and it is interactable so the HUD
## prompts it, but arriving is what completes it - which is the difference between "go there" and
## "press a button there".
func _make_marker(beat: Dictionary, pos: Vector3) -> Node3D:
	var n := InteractableScript.new()
	n.name = "Beat_%02d" % int(beat["index"])
	n.position = pos
	n.prompt_text = String(beat["text"])
	n.mission_number = mission_number
	n.objective_index = int(beat["index"])
	n.world_event = "beat_arrive"
	n.once_only = true
	n.set_meta("beat_index", int(beat["index"]))
	n.set_meta("beat_kind", "traverse")
	n.investigated.connect(_on_beat_node_used.bind(int(beat["index"]), "beat_arrive"))
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.5
	cyl.height = 2.4
	beam.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.62, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.55, 0.85)
	mat.emission_energy_multiplier = 0.6
	beam.material_override = mat
	beam.position = Vector3(0.0, 1.2, 0.0)
	n.add_child(beam)
	return n


## Searchable object / evidence item / work site. One node type with different metadata, because the
## player-facing verb is the same "go and deal with this thing"; the beat kind decides what completing it
## means.
func _make_searchable(beat: Dictionary, pos: Vector3) -> Node3D:
	var n := InteractableScript.new()
	n.name = "Beat_%02d" % int(beat["index"])
	n.position = pos
	n.prompt_text = String(beat["text"])
	n.mission_number = mission_number
	n.objective_index = int(beat["index"])
	n.world_event = "beat_investigate"
	n.evidence_id = String(beat.get("evidence", ""))
	n.once_only = String(beat["kind"]) != "work"
	n.set_meta("beat_index", int(beat["index"]))
	n.set_meta("beat_kind", String(beat["kind"]))
	n.investigated.connect(_on_beat_node_used.bind(int(beat["index"]), "beat_investigate"))
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	var is_evidence := String(beat["kind"]) == "acquire"
	box.size = Vector3(0.9, 0.7, 0.9) if is_evidence else Vector3(1.4, 1.1, 1.4)
	body.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.62, 0.30) if is_evidence else Color(0.42, 0.45, 0.50)
	if is_evidence:
		mat.emission_enabled = true
		mat.emission = Color(0.65, 0.50, 0.15)
		mat.emission_energy_multiplier = 0.5
	body.material_override = mat
	body.position = Vector3(0.0, 0.55, 0.0)
	n.add_child(body)
	return n


## The person who asks the mission's question. A real NPC with a body, so the decision is a conversation
## you walk to rather than a window that opens wherever you happen to be standing.
func _make_decision_npc(d: Dictionary) -> Node3D:
	var n := NPCScript.new()
	n.name = "Decision"
	n.position = d.get("position", Vector3.ZERO)
	n.npc_name = "Decision"
	n.dialogue_key = "m%02d_decision" % mission_number
	n.interact_range = 3.2
	n.set_meta("beat_index", int(d.get("index", 0)))
	n.set_meta("beat_kind", "decision")
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	shape.shape = cap
	n.add_child(shape)
	n.collision_layer = 2
	n.collision_mask = 1
	var body := MeshInstance3D.new()
	var cylm := CylinderMesh.new()
	cylm.top_radius = 0.26
	cylm.bottom_radius = 0.34
	cylm.height = 1.75
	body.mesh = cylm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.40, 0.62)
	mat.emission_enabled = true
	mat.emission = Color(0.42, 0.28, 0.55)
	mat.emission_energy_multiplier = 0.35
	body.material_override = mat
	body.position = Vector3(0.0, 0.88, 0.0)
	n.add_child(body)
	if n.has_signal("spoken_to"):
		n.spoken_to.connect(_on_decision_npc_spoken)
	return n


func _on_decision_npc_spoken(_npc: Node, _key: String) -> void:
	if phase == "decision":
		_open_decision()


# ------------------------------------------------------------------ beat progression

## Called by the world when a beat's condition is met: an object investigated, a marker reached, a squad
## wiped out.
func on_world_event(key: String, payload: Dictionary = {}) -> void:
	# The decision is answered while the runner is parked in its `decision` phase, so that one event is
	# accepted there; everything else only lands while beats are running.
	if phase != "running" and not (key == "decision_made" and phase == "decision"):
		return
	match key:
		"beat_investigate":
			_handle_investigate(int(payload.get("beat_index", -1)), payload)
		"beat_arrive":
			_complete_beat(int(payload.get("beat_index", -1)))
		"squad_cleared":
			_complete_beat(int(payload.get("beat_index", -1)))
		"decision_made":
			_handle_decision(String(payload.get("option", "")))


## Receives the `investigated` signal from a beat node the runner created. The signal carries the node,
## the bound arguments carry the beat index and the world event name, so routing never has to guess
## which beat a node belongs to.
func _on_beat_node_used(_by: Node, beat_index: int, event: String) -> void:
	var ev: Dictionary = {"beat_index": beat_index}
	if _beat_nodes.has(beat_index) and _beat_nodes[beat_index] is Node:
		ev["evidence"] = String(_beat_nodes[beat_index].get("evidence_id"))
	on_world_event(event, ev)


func _handle_investigate(idx: int, payload: Dictionary) -> void:
	if idx < 0 or not _beat_nodes.has(idx):
		return
	var beat := _beat_at(idx)
	if beat.is_empty():
		return
	var kind := String(beat["kind"])
	match kind:
		"acquire":
			var id := String(payload.get("evidence", beat.get("evidence", "")))
			if id != "" and not evidence.has(id):
				evidence.append(id)
				emit_signal("evidence_taken", id, evidence.size())
			_complete_beat(idx)
		"work":
			# Work needs sustained presence. `_process` accrues it while the player stands at the site.
			pass
		_:
			_complete_beat(idx)


func _process(delta: float) -> void:
	if phase != "running" or current_beat < 0:
		return
	var beat := _beat_at(current_beat)
	if beat.is_empty():
		return
	var kind := String(beat["kind"])
	if kind != "work" and kind != "traverse":
		return
	if player == null:
		# Without a player there is nothing to be near; a headless test drives beats through
		# `on_world_event` directly, which is the same path the world uses.
		return
	var site: Vector3 = beat["position"]
	var d := player.global_position - site
	d.y = 0.0
	var dist := d.length()
	if kind == "traverse":
		# Reaching the place is the objective. This is what makes traversal beats mean something.
		if dist <= ARRIVE_RADIUS:
			_complete_beat(current_beat)
		return
	if dist <= WORK_RADIUS:
		work_progress += delta
		if work_progress >= WORK_SECONDS:
			_complete_beat(current_beat)


func _complete_beat(idx: int) -> void:
	if idx < 0 or beats_done.has(idx):
		return
	beats_done[idx] = true
	if runtime:
		runtime.complete_objective(mission_number, idx)
	emit_signal("objective_done", idx)
	work_progress = 0.0
	# Advance to the next unresolved beat. Beats are ordered, but nothing requires the player to resolve
	# them in order: a beat resolved early is already marked, so this simply finds the first outstanding.
	var next := -1
	var total := int(plan.get("objectives", []).size())
	for i in range(total):
		if not beats_done.has(i):
			next = i
			break
	current_beat = next if next >= 0 else total
	if current_beat >= total:
		_open_decision()
	else:
		_announce(current_beat)


func _announce(idx: int) -> void:
	var beat := _beat_at(idx)
	if beat.is_empty():
		return
	emit_signal("beat_changed", idx, String(beat["text"]), String(beat["kind"]))
	_say("Objective", String(beat["text"]))
	if String(beat["kind"]) == "combat":
		_spawn_squad(idx, int(beat.get("hostiles", 0)))


# ------------------------------------------------------------------ hostile beats

## Hostiles are created when their beat opens, from the placed squad node. Count comes from the plan, which
## derives it from the act, so no mission carries a hardcoded squad size.
func _spawn_squad(beat_index: int, count: int) -> void:
	if not _beat_nodes.has(beat_index):
		return
	var squad := _beat_nodes[beat_index] as Node3D
	if squad == null:
		return
	var list: Array = []
	for i in count:
		var e := EnemyScript.new()
		e.name = "Enforcer_%02d_%d" % [beat_index, i]
		var ang: float = TAU * float(i) / maxf(1.0, float(count))
		e.position = Vector3(cos(ang) * 2.6, 0.0, sin(ang) * 2.6)
		e.aggression = clampf(0.20 + 0.10 * float(int(plan.get("act", 1))), 0.0, 1.0)
		e.max_health = 60 + 20 * int(plan.get("act", 1))
		e.damage = 8 + 2 * int(plan.get("act", 1))
		var shape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.34
		cap.height = 1.8
		shape.shape = cap
		e.add_child(shape)
		e.collision_layer = 4
		e.collision_mask = 1
		squad.add_child(e)
		list.append(e)
		e.enemy_defeated.connect(_on_enemy_defeated.bind(beat_index))
	hostiles_alive[beat_index] = list
	emit_signal("squad_spawned", beat_index, list.size())


func _on_enemy_defeated(enemy: Node, beat_index: int) -> void:
	if not hostiles_alive.has(beat_index):
		return
	var list: Array = hostiles_alive[beat_index]
	list.erase(enemy)
	if list.is_empty():
		hostiles_alive.erase(beat_index)
		emit_signal("squad_cleared", beat_index)
		on_world_event("squad_cleared", {"beat_index": beat_index})


## Test and HUD helper: how many hostiles are still standing for a beat.
func hostiles_remaining(beat_index: int) -> int:
	return (hostiles_alive.get(beat_index, []) as Array).size()


# ------------------------------------------------------------------ the decision

func _open_decision() -> void:
	var d: Dictionary = plan.get("decision", {})
	if d.is_empty():
		_finish()
		return
	phase = "decision"
	emit_signal("decision_requested", String(d.get("prompt", "")))
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		if ui.has_method("ask"):
			ui.ask("Decision", _short_decision(String(d.get("prompt", ""))), decision_options())
			return
	_say("Decision", _short_decision(String(d.get("prompt", ""))))


## V10 writes each decision as a sentence contrasting two courses, usually with " or ". The two options the
## player is offered are lifted from that sentence so the choice in the game is the choice in the spec.
func decision_options() -> Array:
	var d: Dictionary = plan.get("decision", {})
	var text := String(d.get("prompt", "")).strip_edges()
	var opts: Array = []
	for clause in text.split(" or ", false):
		var c := clause.strip_edges().trim_suffix(".")
		# Trim the leading subject so options read as actions: "Marcus may seize the ledger quietly" ->
		# "seize the ledger quietly".
		var low := c.to_lower()
		var cut := -1
		for marker in [" may ", " can ", " must ", " should "]:
			var at := low.find(marker)
			if at >= 0 and (cut < 0 or at < cut):
				cut = at + marker.length()
		if cut > 0:
			c = c.substr(cut)
		c = c.substr(0, 1).to_upper() + c.substr(1) if c.length() > 1 else c
		if c != "":
			opts.append(c)
	if opts.size() < 2:
		opts = ["A: " + text.substr(0, 60), "B: " + String(d.get("consequence", "")).substr(0, 60)]
	return [
		{"id": "opt_0", "text": String(opts[0])},
		{"id": "opt_1", "text": String(opts[1])},
	]


func _short_decision(text: String) -> String:
	return text if text.length() <= 150 else text.substr(0, 147) + "..."


func _handle_decision(option: String) -> void:
	if String(option) == "":
		return
	# The option is stored with both its key and its authored text, so the campaign can read a decision
	# later without re-parsing the mission's prose.
	var d: Dictionary = plan.get("decision", {})
	beats_done[int(d.get("index", -1))] = true
	if runtime:
		runtime.record_decision(mission_number, option)
		runtime.flags["m%02d_decision" % mission_number] = option
		runtime.flags["m%02d_consequence" % mission_number] = String(d.get("consequence", ""))
	emit_signal("decision_recorded", option)
	_finish()


func choose(option: String) -> void:
	## Public entry point for the dialogue UI and for a test driving the campaign headless.
	on_world_event("decision_made", {"option": option})


func _finish() -> void:
	phase = "complete"
	var res: Dictionary = {}
	if runtime:
		res = runtime.finish(mission_number)
		if bool(res.get("ok", false)):
			runtime.flags["m%02d_closed" % mission_number] = true
	if not res.is_empty() and not bool(res.get("ok", false)):
		push_warning("MissionRunner M%02d: finish refused: %s" % [mission_number, str(res.get("why", "?"))])
	emit_signal("mission_finished", mission_number, res)


# ------------------------------------------------------------------ helpers

func _beat_at(idx: int) -> Dictionary:
	for b in plan.get("objectives", []):
		if int(b["index"]) == idx:
			return b
	return {}


func _say(speaker: String, line: String) -> void:
	print("[M%02d] %s: %s" % [mission_number, speaker, line])
	emit_signal("dialogue_requested", speaker, line)
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		if ui.has_method("say"):
			ui.say(speaker, line)


func objective_texts() -> Array:
	var out: Array = []
	for b in plan.get("objectives", []):
		out.append(String(b["text"]))
	return out


func beats_completed() -> int:
	return beats_done.size()
