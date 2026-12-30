extends Node3D

@onready var arms: Node3D = $FirstPersonArms
@onready var animation_player: AnimationPlayer = arms.get_node("AnimationPlayer")

var _current_animation := "idle"
var _player: Node3D


func _ready() -> void:
	_player = get_parent().get_parent()
	if animation_player:
		var idle_animation := animation_player.get_animation("idle")
		if idle_animation:
			idle_animation.loop_mode = Animation.LOOP_LINEAR
		animation_player.play("idle")


func _process(_delta: float) -> void:
	if animation_player == null or _player == null:
		return

	var target_animation := "idle"
	var action_animation: String = _player.get("action_animation")
	if action_animation != "" and animation_player.has_animation(action_animation):
		target_animation = action_animation

	if target_animation != _current_animation:
		_current_animation = target_animation
		animation_player.play(target_animation)
