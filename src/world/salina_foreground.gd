class_name SalinaForeground
extends Node3D

## Občasný průjezd brněnské šaliny (2 spřažené vagony) v popředí přes Náměstí Svobody s rozmazáním.

@export var sfx_arrival: AudioStream = preload("res://assets/audio/salina_arrival.ogg")
@export var sfx_depart: AudioStream = preload("res://assets/audio/salina_depart.ogg")
@export var first_delay_range: Vector2 = Vector2(18.0, 36.0)
@export var interval_range: Vector2 = Vector2(40.0, 75.0)
@export var arrive_duration: float = 5.5
@export var stop_duration: float = 1.8
@export var depart_duration: float = 5.0
@export var foreground_y: float = 1.85
@export var foreground_z: float = 48.0
@export var travel_span: float = 28.0

@onready var _wagons: Node3D = $Wagons

var _player: Node3D = null
var _zone: LevelZone = null
var _is_active_level: bool = false
var _is_passing: bool = false
var _cooldown: float = 24.0
var _tween: Tween = null
var _audio_player: AudioStreamPlayer = null


func _ready() -> void:
	if _wagons:
		_wagons.visible = false
	_cooldown = randf_range(first_delay_range.x, first_delay_range.y)
	_audio_player = AudioStreamPlayer.new()
	_audio_player.bus = &"SFX"
	_audio_player.volume_db = -3.0
	add_child(_audio_player)


func setup_world_refs(player: Node3D, zone: LevelZone) -> void:
	_player = player
	_zone = zone


func set_level_active(level_id: int) -> void:
	var target_id := _zone.level_id if _zone else 1
	_is_active_level = (level_id == target_id)
	if not _is_active_level:
		_cancel_pass()


func _process(delta: float) -> void:
	if not _is_active_level or _is_passing:
		return
	_cooldown -= delta
	if _cooldown <= 0.0:
		_start_pass()


func _start_pass() -> void:
	if not _wagons:
		return
	_is_passing = true
	var dir := 1.0 if randf() < 0.5 else -1.0
	var min_x := (_zone.min_x + 4.0) if _zone else 19.0
	var max_x := (_zone.max_x - 4.0) if _zone else 41.0
	var anchor_x := _player.global_position.x if is_instance_valid(_player) else (min_x + max_x) * 0.5
	var stop_x := clampf(anchor_x, min_x, max_x)
	var start_x := stop_x - dir * travel_span
	var end_x := stop_x + dir * travel_span

	_wagons.scale = Vector3.ONE
	_wagons.rotation_degrees = Vector3(0.0, 0.0 if dir > 0.0 else 180.0, 0.0)
	_wagons.global_position = Vector3(start_x, foreground_y, foreground_z)
	_wagons.visible = true

	_play_sound(sfx_arrival)

	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_wagons, "global_position:x", stop_x, arrive_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(stop_duration)
	_tween.tween_callback(_play_sound.bind(sfx_depart))
	_tween.tween_property(_wagons, "global_position:x", end_x, depart_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish_pass)


func _finish_pass() -> void:
	_is_passing = false
	if _wagons:
		_wagons.visible = false
	_cooldown = randf_range(interval_range.x, interval_range.y)


func _cancel_pass() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null
	if _audio_player and _audio_player.playing:
		_audio_player.stop()
	_is_passing = false
	if _wagons:
		_wagons.visible = false
	_cooldown = maxf(_cooldown, randf_range(12.0, 26.0))


func _play_sound(stream: AudioStream) -> void:
	if not _audio_player or not stream:
		return
	_audio_player.stop()
	_audio_player.stream = stream
	_audio_player.play()
