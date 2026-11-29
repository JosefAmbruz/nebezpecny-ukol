class_name CountdownOverlay
extends Control

signal countdown_finished

@onready var _anim_player: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	if _anim_player:
		_anim_player.animation_finished.connect(_on_animation_finished)


func play_countdown() -> void:
	visible = true
	if _anim_player and _anim_player.has_animation(&"countdown"):
		_anim_player.play(&"countdown")
	else:
		visible = false
		countdown_finished.emit()


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"countdown":
		visible = false
		countdown_finished.emit()
