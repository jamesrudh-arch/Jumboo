extends CanvasLayer
## HUD: mission objectives, evidence count, health, interaction prompt.
##
## Reads from the mission controller and the player rather than holding its own copy of the mission state,
## so there is exactly one authority for progress. The objective wording is taken from V10's four authored
## clauses for M01, via the controller's `objective_label`.

const DISPLAY_FONT: Font = preload("res://assets/fonts/BebasNeue-Regular.ttf")

var runtime = null
var player = null
var mission = null
var _done: Array = []

@onready var objective_label: RichTextLabel = scroll_label()
@onready var prompt_label: Label = $Root/PromptPanel/Prompt
@onready var title_label: Label = title_label_node()
@onready var evidence_label: Label = $Root/EvidencePanel/Evidence
@onready var health_label: Label = $Root/HealthPanel/Health


func scroll_label() -> RichTextLabel:
	return $Root/ObjectivePanel/VBox/ObjectiveList


func title_label_node() -> Label:
	return $Root/ObjectivePanel/VBox/MissionTitle


func _ready() -> void:
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		runtime = n
		break
	for n in get_tree().get_nodes_in_group("player"):
		player = n
		break
	for n in get_tree().get_nodes_in_group("mission_controller"):
		mission = n
		break

	prompt_label.text = ""
	_apply_typography()
	get_viewport().size_changed.connect(_apply_typography)
	if player:
		if player.has_signal("interact_available"):
			player.interact_available.connect(_on_focus)
			player.interact_cleared.connect(_on_blur)
			player.interact_pressed.connect(_on_press)
		if player.has_signal("damaged"):
			player.damaged.connect(_on_damaged)
		if player.has_signal("attack_swung"):
			player.attack_swung.connect(_on_swing)
	if mission:
		if mission.has_signal("objective_done"):
			mission.objective_done.connect(_on_objective)
		if mission.has_signal("phase_changed"):
			mission.phase_changed.connect(func(_p): _refresh())
	_refresh()


func _on_objective(index: int) -> void:
	if index not in _done:
		_done.append(index)
	_refresh()


func _refresh() -> void:
	var mission_title := "MISSION 01  ·  THE EMPTY ROOM"
	if mission and mission.has_method("mission_title"):
		mission_title = String(mission.mission_title())
	title_label.text = mission_title
	var objs := 4
	if mission and mission.has_method("objective_count"):
		objs = int(mission.objective_count())
	var lines: Array[String] = []
	for i in objs:
		var label := ""
		if mission and mission.has_method("objective_label"):
			label = String(mission.objective_label(i))
		var done := _done.has(i)
		if mission and mission.has_method("objective_is_done"):
			done = bool(mission.objective_is_done(i))
		var tick := "[x]" if done else "[ ]"
		var col := "#7fa87f" if done else "#d8d2c4"
		lines.append("[color=%s]%s %s[/color]" % [col, tick, _escape(label)])
	objective_label.text = "\n".join(lines)
	evidence_label.text = "EVIDENCE  %d / %d" % [_evidence_count(), objs]
	_update_health()


func _update_health() -> void:
	if player and player.has_method("health"):
		var h: int = player.health()
		health_label.text = "HEALTH  %d" % h
		if h < 35:
			health_label.modulate = Color(1.0, 0.45, 0.42)
		else:
			health_label.modulate = Color(1, 1, 1)


func _on_damaged(_amount: int, _remaining: int) -> void:
	_update_health()


func _on_swing() -> void:
	# A short prompt flash makes the swing legible even without an animation viewer.
	if prompt_label.text == "":
		prompt_label.text = "·"


func _evidence_count() -> int:
	var n := 0
	for c in get_tree().get_nodes_in_group("interactable"):
		if c.get("_used") == true and not str(c.get("evidence_id")).is_empty():
			n += 1
	return n


func _on_focus(target: Node3D) -> void:
	var txt := "Inspect"
	var p = target.get("prompt_text")
	if p != null and String(p) != "":
		txt = String(p)
	prompt_label.text = "[E]  " + txt


func _ui_scale() -> float:
	var size := get_window().size
	var scale := minf(size.x / 1280.0, size.y / 720.0)
	# Web exports resize the canvas in CSS while keeping Godot's logical window at 1280x720.
	# Read the browser viewport there, otherwise the UI scales down with the canvas and the
	# responsive minimums never activate on a phone-sized browser.
	if OS.has_feature("web"):
		var browser_scale = JavaScriptBridge.eval("Math.min(window.innerWidth / 1280.0, window.innerHeight / 720.0)")
		if typeof(browser_scale) == TYPE_FLOAT or typeof(browser_scale) == TYPE_INT:
			if float(browser_scale) > 0.0:
				scale = float(browser_scale)
	return maxf(0.01, scale)


func _responsive_font_size(base_size: int, minimum_screen_size: int) -> int:
	return maxi(base_size, roundi(float(minimum_screen_size) / _ui_scale()))


func _apply_typography() -> void:
	title_label.add_theme_font_override("font", DISPLAY_FONT)
	title_label.add_theme_font_size_override("font_size", _responsive_font_size(36, 19))
	objective_label.add_theme_font_size_override("normal_font_size", _responsive_font_size(20, 16))
	prompt_label.add_theme_font_size_override("font_size", _responsive_font_size(22, 18))
	evidence_label.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
	health_label.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))


func _on_blur() -> void:
	_apply_typography()
	prompt_label.text = ""


func _on_press(target: Node3D) -> void:
	if target and target.has_method("interact"):
		_route_interaction(target.interact(player))
	_refresh()


func _process(_delta: float) -> void:
	_update_health()


func _escape(s: String) -> String:
	return s.replace("[", "(").replace("]", ")")

## A conversation result carries a mission event key. Discarding it, as the previous version did, made every
## NPC inert: walking up to Mags and pressing interact returned {"ok": true, "key": "talk_mags"} and nothing
## consumed it, so the mission's second objective could never be reached by a player even though the
## controller supported it. Found 2026-11-27 by driving the player interaction route rather than calling
## mission functions directly.
func _route_interaction(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	var key := String(result.get("key", ""))
	if key.is_empty():
		return
	for n in get_tree().get_nodes_in_group("mission_controller"):
		if n.has_method("on_world_event"):
			n.on_world_event(key, result)
