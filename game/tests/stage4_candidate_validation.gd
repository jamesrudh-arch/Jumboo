extends Node3D
## Isolated Godot 4.7.2 validation scene for the unaccepted Stage 4 candidate.
## This deliberately does not reference the production Marcus model.

const CLIP_KEYS := {
	KEY_1: "ual_Walk",
	KEY_2: "ual2_Idle_TalkingPhone",
	KEY_3: "ual_Punch_Cross",
	KEY_4: "ual2_Sword_Regular_Combo",
}

var _player: AnimationPlayer
var _skeleton: Skeleton3D
var _ticks := 0

func _ready() -> void:
	var players := find_children("*", "AnimationPlayer", true, false)
	var skeletons := find_children("*", "Skeleton3D", true, false)
	if players.is_empty() or skeletons.is_empty():
		push_error("STAGE4 SCENE FAIL: imported candidate missing AnimationPlayer or Skeleton3D")
		return
	_player = players[0] as AnimationPlayer
	_skeleton = skeletons[0] as Skeleton3D
	print("STAGE4 SCENE asset=marcus_stage4_candidate_v8_unaccepted bones=%d clips=%d" % [
		_skeleton.get_bone_count(), _player.get_animation_list().size()])
	_play_clip("ual_Walk")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode
	if CLIP_KEYS.has(key):
		_play_clip(CLIP_KEYS[key])

func _play_clip(clip: String) -> void:
	if _player == null:
		push_error("STAGE4 SCENE FAIL: no AnimationPlayer")
		return
	var resolved := StringName()
	for name in _player.get_animation_list():
		var text := String(name)
		if text == clip or text.contains(clip):
			resolved = name
			break
	if resolved == StringName():
		push_error("STAGE4 SCENE FAIL: candidate clip not found: %s available=%s" % [clip, _player.get_animation_list()])
		return
	_player.play(resolved)
	_player.seek(_player.get_animation(resolved).length * 0.35, true)
	_ticks = 0
	print("STAGE4 SCENE play=%s resolved=%s length=%.3f" % [clip, resolved, _player.get_animation(resolved).length])

func _process(_delta: float) -> void:
	if _player == null or not _player.is_playing():
		return
	_ticks += 1
	if _ticks == 2:
		var hips := _skeleton.find_bone("mixamorig:Hips")
		var pose := _skeleton.get_bone_global_pose(hips).origin if hips >= 0 else Vector3.ZERO
		var finite := is_finite(pose.x) and is_finite(pose.y) and is_finite(pose.z)
		print("STAGE4 SCENE sample clip=%s hips=%s finite=%s" % [
			_player.current_animation, pose, str(finite)])
