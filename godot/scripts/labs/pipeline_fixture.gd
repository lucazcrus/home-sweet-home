class_name PipelineFixture
extends Node3D
## Reimport-safe controller for the Blender fixture. The GLB owns its animation.

@export var animation_name: StringName = &"Open"

var _player: AnimationPlayer
var _clip: StringName = &""
var _open_amount: float = 0.0
var _motion: Tween


func _ready() -> void:
	_resolve_animation()
	_set_progress(0.0)


func get_animation_names() -> PackedStringArray:
	if not is_instance_valid(_player):
		_player = _find_player(self)
	if is_instance_valid(_player):
		return _player.get_animation_list()
	return PackedStringArray()


func get_open_amount() -> float:
	return _open_amount


func set_open(open: bool, immediate: bool = false) -> void:
	if not _resolve_animation():
		return
	if is_instance_valid(_motion):
		_motion.kill()
	var target: float = 1.0 if open else 0.0
	if immediate or is_equal_approx(target, _open_amount):
		_set_progress(target)
		return
	var duration: float = _player.get_animation(_clip).length * absf(target - _open_amount)
	_motion = create_tween()
	_motion.tween_method(_set_progress, _open_amount, target, maxf(0.05, duration)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _resolve_animation() -> bool:
	if not is_instance_valid(_player):
		_player = _find_player(self)
	if not is_instance_valid(_player):
		push_error("The Blender pipeline fixture did not import an AnimationPlayer.")
		return false
	if _clip != &"":
		return true
	for candidate: String in _player.get_animation_list():
		if candidate == str(animation_name) or candidate.ends_with("/" + str(animation_name)):
			_clip = StringName(candidate)
			_player.play(_clip)
			_player.advance(0.0)
			_player.pause()
			return true
	push_error("The Blender pipeline fixture is missing its Open animation.")
	return false


func _set_progress(value: float) -> void:
	_open_amount = clampf(value, 0.0, 1.0)
	if is_instance_valid(_player) and _clip != &"":
		_player.seek(_player.get_animation(_clip).length * _open_amount, true)


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child: Node in node.get_children():
		var found: AnimationPlayer = _find_player(child)
		if is_instance_valid(found):
			return found
	return null


func _exit_tree() -> void:
	if is_instance_valid(_motion):
		_motion.kill()
