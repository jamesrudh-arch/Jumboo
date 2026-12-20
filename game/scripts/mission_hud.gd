extends CanvasLayer
## Player-facing HUD for any mission, built from the mission controller's own data.
##
## ashfield.tscn has a hand-built HUD because M01 is the tutorial and its four objectives are known at
## authoring time. Every other mission's objectives come from the plan, so this HUD asks the controller
## what the objectives are instead of carrying a copy of them: if the plan changes, the HUD follows, and
## the player is always reading the same clauses the mission is running.
##
## It also owns the dialogue box, because a decision the player cannot see is not a decision. Nothing here
## is decorative: each panel is wired to a signal the runner emits.

signal choice_made(option: String)

const DISPLAY_FONT: Font = preload("res://assets/fonts/BebasNeue-Regular.ttf")

var runner = null
var runtime = null
var player = null

var _objective_box: VBoxContainer
var _objective_panel: PanelContainer
var _title: Label
var _evidence: Label
var _health: Label
var _prompt: Label
var _speaker: Label
var _line: Label
var _choices: VBoxContainer
var _dialogue_panel: PanelContainer
var _done: Array = []


func _ready() -> void:
	add_to_group("hud")
	add_to_group("dialogue_ui")
	# Both mission_runner.gd and mission_controller.gd join the "mission_controller" group, but they do not
	# share an interface: the M01 controller owns its own objective labels and has no mission_number, plan
	# or evidence. Taking the first node in the group therefore bound the HUD to a controller that could
	# not answer it, and _refresh() threw "Invalid access to property or key 'mission_number'". Select on
	# the actual contract instead, preferring the generic runner when both are present.
	var fallback = null
	for n in get_tree().get_nodes_in_group("mission_controller"):
		if "mission_number" in n and "plan" in n:
			runner = n
			break
		elif fallback == null:
			fallback = n
	if runner == null and fallback != null and fallback.has_method("objective_label"):
		# The M01 controller supplies labels and a mission id of its own.
		runner = fallback
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		runtime = n
		break
	for n in get_tree().get_nodes_in_group("player"):
		player = n
		break
	_build()
	get_viewport().size_changed.connect(_apply_typography)
	_apply_typography()
	if runner:
		if runner.has_signal("beat_changed"):
			runner.beat_changed.connect(_on_beat_changed)
		if runner.has_signal("objective_done"):
			runner.objective_done.connect(_on_objective_done)
		if runner.has_signal("decision_requested"):
			runner.decision_requested.connect(_on_decision_requested)
		if runner.has_signal("evidence_taken"):
			runner.evidence_taken.connect(_on_evidence_taken)
		if runner.has_signal("dialogue_requested"):
			runner.dialogue_requested.connect(say)
	if player:
		if player.has_signal("interact_available"):
			player.interact_available.connect(_on_focus)
			player.interact_cleared.connect(_on_blur)
			player.interact_pressed.connect(_on_press)
		if player.has_signal("damaged"):
			player.damaged.connect(func(_a, _r): _update_health())
	_refresh()


# ------------------------------------------------------------------ construction

func _ui_scale() -> float:
	var logical_size := get_viewport().get_visible_rect().size
	var window_size := get_window().size
	var scale := minf(window_size.x / logical_size.x, window_size.y / logical_size.y)
	# A Web export may keep a fixed logical canvas or expand it with CSS. Normalize against
	# the actual viewport to apply the font floor in screen pixels in either configuration.
	if OS.has_feature("web"):
		var browser_width = JavaScriptBridge.eval("window.innerWidth")
		var browser_height = JavaScriptBridge.eval("window.innerHeight")
		if (typeof(browser_width) == TYPE_FLOAT or typeof(browser_width) == TYPE_INT) and (typeof(browser_height) == TYPE_FLOAT or typeof(browser_height) == TYPE_INT):
			scale = minf(float(browser_width) / logical_size.x, float(browser_height) / logical_size.y)
	return maxf(0.01, scale)


func _responsive_font_size(base_size: int, minimum_screen_size: int) -> int:
	return maxi(base_size, roundi(float(minimum_screen_size) / _ui_scale()))


func _apply_typography() -> void:
	if not is_instance_valid(_title):
		return
	_title.add_theme_font_size_override("font_size", _responsive_font_size(34, 19))
	_evidence.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
	_health.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
	_prompt.add_theme_font_size_override("font_size", _responsive_font_size(22, 18))
	_speaker.add_theme_font_size_override("font_size", _responsive_font_size(24, 18))
	_line.add_theme_font_size_override("font_size", _responsive_font_size(22, 18))
	for label in _objective_box.get_children():
		if label is Label:
			label.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
	var viewport_size := get_viewport().get_visible_rect().size
	_objective_panel.custom_minimum_size.x = minf(600.0, viewport_size.x - 48.0)
	_line.custom_minimum_size.x = minf(900.0, viewport_size.x - 80.0)
	for label in _objective_box.get_children():
		if label is Label:
			label.custom_minimum_size.x = _objective_panel.custom_minimum_size.x - 24.0
			label.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
	for choice in _choices.get_children():
		if choice is Button:
			choice.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
			choice.custom_minimum_size.x = minf(880.0, viewport_size.x - 96.0)


func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Objectives, top-left.
	_objective_panel = PanelContainer.new()
	_objective_panel.position = Vector2(24, 24)
	_objective_panel.custom_minimum_size = Vector2(
		minf(600.0, get_viewport().get_visible_rect().size.x - 48.0), 0.0
	)
	root.add_child(_objective_panel)
	var v := VBoxContainer.new()
	_objective_panel.add_child(v)
	_title = Label.new()
	_title.text = "MISSION"
	_title.add_theme_font_override("font", DISPLAY_FONT)
	_title.add_theme_font_size_override("font_size", 34)
	v.add_child(_title)
	_objective_box = VBoxContainer.new()
	v.add_child(_objective_box)

	# Evidence, top-right.
	_evidence = Label.new()
	_evidence.add_theme_font_size_override("font_size", 18)
	_evidence.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_evidence.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_evidence.position = Vector2(-280, 30)
	_evidence.custom_minimum_size = Vector2(250, 0)
	root.add_child(_evidence)

	# Health, bottom-left.
	_health = Label.new()
	_health.add_theme_font_size_override("font_size", 18)
	_health.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_health.position = Vector2(24, -54)
	root.add_child(_health)

	# Interaction prompt, centre.
	_prompt = Label.new()
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.position = Vector2(0, 120)
	_prompt.custom_minimum_size = Vector2(420, 0)
	root.add_child(_prompt)

	# Dialogue, bottom. Hidden until something is said.
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue_panel.position = Vector2(0, -290)
	_dialogue_panel.custom_minimum_size = Vector2(0, 220)
	_dialogue_panel.visible = false
	root.add_child(_dialogue_panel)
	var dv := VBoxContainer.new()
	_dialogue_panel.add_child(dv)
	_speaker = Label.new()
	_speaker.add_theme_font_override("font", DISPLAY_FONT)
	_speaker.add_theme_font_size_override("font_size", 24)
	dv.add_child(_speaker)
	_line = Label.new()
	_line.add_theme_font_size_override("font_size", 22)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2(900, 0)
	dv.add_child(_line)
	_choices = VBoxContainer.new()
	dv.add_child(_choices)


# ------------------------------------------------------------------ refresh

func _refresh() -> void:
	if runner == null:
		return
	var num: int = int(runner.get("mission_number")) if "mission_number" in runner else 1
	var title := ""
	if "plan" in runner and runner.plan is Dictionary:
		title = String(runner.plan.get("title", ""))
	_title.text = "MISSION %02d  ·  %s" % [num, title.to_upper()]
	for c in _objective_box.get_children():
		c.queue_free()
	var texts: Array = runner.objective_texts() if runner.has_method("objective_texts") else []
	for i in texts.size():
		var l := Label.new()
		var done: bool = _done.has(i)
		l.text = ("[x] " if done else "[ ] ") + String(texts[i])
		l.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
		l.modulate = Color(0.55, 0.72, 0.55) if done else Color(0.85, 0.83, 0.78)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(_objective_panel.custom_minimum_size.x - 24.0, 0)
		_objective_box.add_child(l)
	_update_health()
	_update_evidence()


func _update_evidence() -> void:
	var held: int = 0
	if runner and "evidence" in runner and runner.evidence is Array:
		held = runner.evidence.size()
	var total: int = 0
	if runner and "plan" in runner and runner.plan is Dictionary:
		var Plan = load("res://scripts/mission_plan.gd")
		total = Plan.new().evidence_ids(runner.plan).size()
	_evidence.text = "EVIDENCE  %d / %d" % [held, total]


func _update_health() -> void:
	if player and player.has_method("health"):
		var h: int = player.health()
		_health.text = "HEALTH  %d" % h
		_health.modulate = Color(1.0, 0.45, 0.42) if h < 35 else Color(1, 1, 1)


func _on_beat_changed(_index: int, text: String, _kind: String) -> void:
	# The current objective is highlighted by putting it in the prompt line as well as the list, so the
	# player can always see what they are meant to be doing without reading the whole plan.
	_prompt.text = "▸ " + text
	_refresh()


func _on_objective_done(index: int) -> void:
	if index not in _done:
		_done.append(index)
	_refresh()


func _on_evidence_taken(_id: String, _total: int) -> void:
	_update_evidence()


func _on_focus(target: Node3D) -> void:
	var txt := "Inspect"
	var p = target.get("prompt_text")
	if p != null and String(p) != "":
		txt = String(p)
	_prompt.text = "[E]  " + txt


func _on_blur() -> void:
	_prompt.text = ""


func _on_press(target: Node3D) -> void:
	if target and target.has_method("interact"):
		_route_interaction(target.interact(player))
	_refresh()


# ------------------------------------------------------------------ dialogue

## Called by the runner for narration, and by its own `decision_requested` for the authored choice.
func say(speaker: String, line: String) -> void:
	_speaker.text = speaker
	_line.text = line
	_dialogue_panel.visible = true
	# Narration clears itself; a decision stays until answered.
	if _choices.get_child_count() == 0:
		var tw := create_tween()
		tw.tween_interval(4.0)
		tw.tween_callback(func(): _dialogue_panel.visible = false)


func ask(speaker: String, line: String, choices: Array) -> void:
	say(speaker, line)
	for c in _choices.get_children():
		c.queue_free()
	for opt in choices:
		var b := Button.new()
		b.text = String(opt.get("text", ""))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(
			minf(880.0, get_viewport().get_visible_rect().size.x - 96.0), 56.0
		)
		b.add_theme_font_size_override("font_size", _responsive_font_size(18, 16))
		var id := String(opt.get("id", ""))
		b.pressed.connect(func(): _pick(id))
		_choices.add_child(b)


func _on_decision_requested(prompt: String) -> void:
	ask("Decision", prompt, runner.decision_options() if runner else [])


func _pick(option: String) -> void:
	for c in _choices.get_children():
		c.queue_free()
	_dialogue_panel.visible = false
	emit_signal("choice_made", option)
	if runner and runner.has_method("choose"):
		runner.choose(option)


func is_active() -> bool:
	return _dialogue_panel != null and _dialogue_panel.visible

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
