class_name CountdownOverlay
extends Control

signal countdown_finished

@export_group("Audio (SFX)")
@export var sfx_tick: AudioStream = preload("res://assets/sfx/sfx/vaultElevDing.mp3")
@export var sfx_go: AudioStream = preload("res://assets/sfx/sfx/vaultElevDingHigh.mp3")

@onready var _anim_player: AnimationPlayer = $AnimationPlayer

var _sfx_tween: Tween = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	if _anim_player:
		_anim_player.animation_finished.connect(_on_animation_finished)


func play_countdown() -> void:
	visible = true
	if _anim_player and _anim_player.has_animation(&"countdown"):
		_anim_player.play(&"countdown")
		_play_countdown_sfx()
	else:
		visible = false
		countdown_finished.emit()


func _play_countdown_sfx() -> void:
	if _sfx_tween and _sfx_tween.is_valid():
		_sfx_tween.kill()
	if sfx_tick:
		AudioManager.play_sfx(sfx_tick, -3.0, 0.0)
	_sfx_tween = create_tween()
	_sfx_tween.tween_interval(1.0)
	_sfx_tween.tween_callback(func() -> void:
		if sfx_tick:
			AudioManager.play_sfx(sfx_tick, -3.0, 0.0)
	)
	_sfx_tween.tween_interval(1.0)
	_sfx_tween.tween_callback(func() -> void:
		if sfx_go:
			AudioManager.play_sfx(sfx_go, -1.0, 0.0)
	)


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"countdown":
		visible = false
		countdown_finished.emit()
