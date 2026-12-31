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

@onready var objective_panel: Control = $Root/ObjectivePanel
@onready var objective_label: RichTextLabel = scroll_label()
@onready var prompt_label: Label = $Root/PromptPanel/Prompt
@onready var title_label: Label = title_label_node()
@onready var evidence_label: Label = $Root/EvidencePanel/Evidence
@onready var health_panel: Control = $Root/HealthPanel
@onready var health_label: Label = $Root/HealthPanel/Health


func scroll_label() -> RichTextLabel:
	return $Root/ObjectivePanel/VBox/ObjectiveList


func title_label_node() -> Label:
	return $Root/ObjectivePanel/VBox/MissionTitle


func _ready() -> void:
	add_to_group("mission_hud")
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
	if OS.has_feature("web"):
		call_deferred("_log_hud_layout_deferred")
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


func _log_hud_layout_deferred() -> void:
	await get_tree().process_frame
	var viewport_size := get_viewport().get_visible_rect().size
	for control in [objective_panel, $Root/EvidencePanel, health_panel, $Root/PromptPanel]:
		print("[M01_HUD_TARGET] name=%s visible=%s rect=%s viewport=%s" % [
			control.name, str(control.visible), str(control.get_global_rect()), str(viewport_size)])
	print("[M01_HUD_TEXT] objective_font=%d evidence_font=%d health_font=%d title=%s objectives=%s" % [
		objective_label.get_theme_font_size("normal_font_size"), evidence_label.get_theme_font_size("font_size"),
		health_label.get_theme_font_size("font_size"), title_label.text, objective_label.text.replace("\\n", " | ")])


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


func _interaction_prompt(text: String) -> String:
	# Mirror the visible virtual-button label on touch-capable devices; desktop retains its keyboard hint.
	var action_hint := "USE" if DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") else "[E]"
	return action_hint + "  " + text


func _set_prompt(text: String) -> void:
	if prompt_label.text == text:
		return
	prompt_label.text = text
	if OS.has_feature("web"):
		print("[M01_HUD_PROMPT] monotonic_us=%d text=%s" % [Time.get_ticks_usec(), text])


func _on_focus(target: Node3D) -> void:
	var txt := "Inspect"
	var p = target.get("prompt_text")
	if p != null and String(p) != "":
		txt = String(p)
	_set_prompt(_interaction_prompt(txt))


func _ui_scale() -> float:
	var logical_size := get_viewport().get_visible_rect().size
	var window_size := get_window().size
	var scale := minf(window_size.x / logical_size.x, window_size.y / logical_size.y)
	# Some Web projects preserve a 1280x720 logical canvas and CSS-scale it; others expand
	# the logical viewport with the browser. Divide browser pixels by the actual viewport so
	# the font floor is applied in screen pixels without double-enlarging expanded canvases.
	if OS.has_feature("web"):
		var browser_width = JavaScriptBridge.eval("window.innerWidth")
		var browser_height = JavaScriptBridge.eval("window.innerHeight")
		if (typeof(browser_width) == TYPE_FLOAT or typeof(browser_width) == TYPE_INT) and (typeof(browser_height) == TYPE_FLOAT or typeof(browser_height) == TYPE_INT):
			scale = minf(float(browser_width) / logical_size.x, float(browser_height) / logical_size.y)
	return maxf(0.01, scale)


func _responsive_font_size(base_size: int, minimum_screen_size: int) -> int:
	return maxi(base_size, roundi(float(minimum_screen_size) / _ui_scale()))


func _apply_typography() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var pixel_scale := _ui_scale()
	var screen_unit := 1.0 / pixel_scale
	var compact := viewport_size.x < 900.0 or pixel_scale < 0.85
	var prompt_panel: Control = $Root/PromptPanel
	if compact:
		# CSS-pixel panel sizes are mapped to logical units so fixed-canvas Web exports retain readable margins.
		var margin := 12.0 * screen_unit
		var landscape_compact := viewport_size.x >= 600.0 and viewport_size.y < 600.0
		objective_panel.anchor_left = 0.0
		objective_panel.anchor_right = 0.0
		objective_panel.anchor_top = 0.0
		objective_panel.anchor_bottom = 0.0
		objective_panel.offset_top = 8.0 * screen_unit
		objective_panel.offset_bottom = minf(142.0 * screen_unit, maxf(118.0 * screen_unit, viewport_size.y * (0.40 if landscape_compact else 0.36)))
		evidence_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if landscape_compact:
			# Keep mission tasks in the left column and status/prompt in a clear right column above action controls.
			objective_panel.offset_left = margin
			objective_panel.offset_right = viewport_size.x * 0.58
			var column_left := viewport_size.x * 0.61
			var column_right := viewport_size.x - margin
			var evidence_panel: Control = $Root/EvidencePanel
			evidence_panel.anchor_left = 0.0
			evidence_panel.anchor_right = 0.0
			evidence_panel.anchor_top = 0.0
			evidence_panel.anchor_bottom = 0.0
			evidence_panel.offset_left = column_left
			evidence_panel.offset_right = column_right
			evidence_panel.offset_top = 8.0 * screen_unit
			evidence_panel.offset_bottom = 50.0 * screen_unit
			health_panel.anchor_left = 0.0
			health_panel.anchor_right = 0.0
			health_panel.anchor_top = 0.0
			health_panel.anchor_bottom = 0.0
			health_panel.offset_left = column_left
			health_panel.offset_right = column_right
			health_panel.offset_top = 54.0 * screen_unit
			health_panel.offset_bottom = 96.0 * screen_unit
			prompt_panel.anchor_left = 0.0
			prompt_panel.anchor_right = 0.0
			prompt_panel.anchor_top = 0.0
			prompt_panel.anchor_bottom = 0.0
			prompt_panel.offset_left = column_left
			prompt_panel.offset_right = column_right
			prompt_panel.offset_top = 102.0 * screen_unit
			prompt_panel.offset_bottom = 154.0 * screen_unit
			prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			# Portrait keeps the ordered objectives/status row full-width; contextual focus sits below it and above controls.
			objective_panel.offset_left = margin
			objective_panel.offset_right = maxf(margin + 300.0 * screen_unit, viewport_size.x - margin)
			var status_top := objective_panel.offset_bottom + 4.0 * screen_unit
			var status_mid := viewport_size.x * 0.5
			var evidence_panel: Control = $Root/EvidencePanel
			evidence_panel.anchor_left = 0.0
			evidence_panel.anchor_right = 0.0
			evidence_panel.anchor_top = 0.0
			evidence_panel.anchor_bottom = 0.0
			evidence_panel.offset_left = margin
			evidence_panel.offset_right = status_mid - 4.0 * screen_unit
			evidence_panel.offset_top = status_top
			evidence_panel.offset_bottom = status_top + 42.0 * screen_unit
			health_panel.anchor_left = 0.0
			health_panel.anchor_right = 0.0
			health_panel.anchor_top = 0.0
			health_panel.anchor_bottom = 0.0
			health_panel.offset_left = status_mid + 4.0 * screen_unit
			health_panel.offset_right = viewport_size.x - margin
			health_panel.offset_top = status_top
			health_panel.offset_bottom = status_top + 42.0 * screen_unit
			var prompt_top := maxf(status_top + 50.0 * screen_unit, viewport_size.y * 0.30)
			prompt_panel.anchor_left = 0.0
			prompt_panel.anchor_right = 0.0
			prompt_panel.anchor_top = 0.0
			prompt_panel.anchor_bottom = 0.0
			prompt_panel.offset_left = margin
			prompt_panel.offset_right = viewport_size.x - margin
			prompt_panel.offset_top = prompt_top
			prompt_panel.offset_bottom = prompt_top + 50.0 * screen_unit
			prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		objective_panel.anchor_left = 0.0
		objective_panel.anchor_right = 0.0
		objective_panel.anchor_top = 0.0
		objective_panel.anchor_bottom = 0.0
		objective_panel.offset_left = 24.0
		objective_panel.offset_top = 24.0
		objective_panel.offset_right = 590.0
		objective_panel.offset_bottom = 216.0
		var evidence_panel: Control = $Root/EvidencePanel
		evidence_panel.anchor_left = 1.0
		evidence_panel.anchor_right = 1.0
		evidence_panel.anchor_top = 0.0
		evidence_panel.anchor_bottom = 0.0
		evidence_panel.offset_left = -264.0
		evidence_panel.offset_right = -24.0
		evidence_panel.offset_top = 24.0
		evidence_panel.offset_bottom = 70.0
		health_panel.anchor_left = 1.0
		health_panel.anchor_right = 1.0
		health_panel.anchor_top = 0.0
		health_panel.anchor_bottom = 0.0
		health_panel.offset_left = -220.0
		health_panel.offset_right = -16.0
		health_panel.offset_top = 78.0
		health_panel.offset_bottom = 134.0
		prompt_panel.anchor_left = 0.5
		prompt_panel.anchor_right = 0.5
		prompt_panel.anchor_top = 0.5
		prompt_panel.anchor_bottom = 0.5
		prompt_panel.offset_left = -210.0
		prompt_panel.offset_top = 130.0
		prompt_panel.offset_right = 210.0
		prompt_panel.offset_bottom = 180.0
		prompt_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	title_label.add_theme_font_override("font", DISPLAY_FONT)
	title_label.add_theme_font_size_override("font_size", _responsive_font_size(28 if compact else 36, 19))
	objective_label.add_theme_font_size_override("normal_font_size", _responsive_font_size(16 if compact else 20, 16))
	objective_label.custom_minimum_size = Vector2(
		maxf(300.0 * screen_unit, objective_panel.offset_right - objective_panel.offset_left - 24.0 * screen_unit),
		0.0 if compact else 150.0
	)
	prompt_label.add_theme_font_size_override("font_size", _responsive_font_size(18 if compact else 22, 18))
	evidence_label.add_theme_font_size_override("font_size", _responsive_font_size(16 if compact else 18, 16))
	health_label.add_theme_font_size_override("font_size", _responsive_font_size(16 if compact else 18, 16))
	if OS.has_feature("web"):
		print("[M01_HUD_REFLOW] monotonic_us=%d viewport=%s compact=%s" % [
			Time.get_ticks_usec(), str(viewport_size), str(compact)])
		call_deferred("_log_hud_layout_deferred")


func _on_blur() -> void:
	_apply_typography()
	_set_prompt("")


func _on_press(target: Node3D) -> void:
	if target and target.has_method("interact"):
		_route_interaction(target.interact(player))
	_refresh()


func _process(_delta: float) -> void:
	_update_health()
	var modal := _dialogue_is_active()
	# Let the dialogue panel own the screen while it is modal; returning the task/status cards on
	# dismissal keeps the portrait composition readable instead of stacking HUD through dialogue.
	objective_panel.visible = not modal
	$Root/EvidencePanel.visible = not modal
	health_panel.visible = not modal
	$Root/PromptPanel.visible = not modal
	# Do not stack an unrelated world prompt under the modal dialogue choice box. Focus continues
	# updating while the conversation is open (for example it may move from Mags to a nearby receipt),
	# so derive the visible prompt from live focus and modal state every frame.
	var next_prompt := ""
	if player and not modal:
		var target: Node3D = player.current_focus()
		if target:
			var text := String(target.get("prompt_text"))
			next_prompt = _interaction_prompt(text if text != "" else "Inspect")
	_set_prompt(next_prompt)


func _dialogue_is_active() -> bool:
	for ui in get_tree().get_nodes_in_group("dialogue_ui"):
		if ui.has_method("is_active") and bool(ui.is_active()):
			return true
	return false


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
	# Story NPCs emit a typed `spoken_to` signal that the mission controller consumes. Do not also
	# dispatch their response key here or a single interact input will queue the same dialogue twice.
	if result.has("npc"):
		return
	var key := String(result.get("key", ""))
	if key.is_empty():
		return
	for n in get_tree().get_nodes_in_group("mission_controller"):
		if n.has_method("on_world_event"):
			n.on_world_event(key, result)
