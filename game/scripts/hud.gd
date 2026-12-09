extends CanvasLayer
## HUD for the M01 vertical slice: objective list, interaction prompt and a passive evidence count.
##
## The objective list is not hardcoded - it is read from the mission runtime, which derives it from the
## V10 dossier. If the specification changes, the HUD follows without an edit here.

@onready var objective_label: RichTextLabel = $Root/ObjectivePanel/VBox/ObjectiveList
@onready var prompt_label: Label = $Root/PromptPanel/Prompt
@onready var title_label: Label = $Root/ObjectivePanel/VBox/MissionTitle
@onready var evidence_label: Label = $Root/EvidencePanel/Evidence

var runtime = null
var player = null


func _ready() -> void:
	for n in get_tree().get_nodes_in_group("mission_runtime"):
		runtime = n
		break
	for n in get_tree().get_nodes_in_group("player"):
		player = n
		break
	prompt_label.text = ""
	if player and player.has_signal("interact_available"):
		player.interact_available.connect(_on_focus)
		player.interact_cleared.connect(_on_blur)
		player.interact_pressed.connect(_on_press)
	if runtime:
		if runtime.has_signal("objective_completed"):
			runtime.objective_completed.connect(func(_m, _i): _refresh())
		if runtime.has_signal("mission_completed"):
			runtime.mission_completed.connect(func(_m): _refresh())
	_refresh()


func _refresh() -> void:
	if runtime == null:
		return
	var mnum: int = 1
	var m: Dictionary = runtime.mission(mnum)
	if m.is_empty():
		return
	title_label.text = "MISSION %02d  %s" % [mnum, String(m.get("title", ""))]
	var lines: Array[String] = []
	var objs: Array = runtime.objectives_for(mnum)
	var done: Array = runtime.objectives.get(mnum, [])
	for i in objs.size():
		var tick := "[x]" if i < done.size() and done[i] else "[ ]"
		var col := "#6f8f6f" if i < done.size() and done[i] else "#d8d2c4"
		lines.append("[color=%s]%s %s[/color]" % [col, tick, _escape(String(objs[i]))])
	objective_label.text = "\n".join(lines)
	evidence_label.text = "EVIDENCE  %d / %d" % [_evidence_count(), objs.size()]


func _evidence_count() -> int:
	var n := 0
	for c in get_tree().get_nodes_in_group("interactable"):
		if c.get("_used") == true:
			n += 1
	return n


func _on_focus(target: Node3D) -> void:
	var txt := "Inspect"
	if target.get("prompt_text") != null:
		txt = String(target.get("prompt_text"))
	prompt_label.text = "[E]  " + txt


func _on_blur() -> void:
	prompt_label.text = ""


func _on_press(target: Node3D) -> void:
	if target.has_method("interact"):
		target.interact(player)
	_refresh()


func _escape(s: String) -> String:
	return s.replace("[", "(").replace("]", ")")
