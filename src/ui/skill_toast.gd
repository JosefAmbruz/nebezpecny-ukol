class_name SkillToast
extends PanelContainer

@export var display_duration: float = 3.0
@export var enter_duration: float = 0.28
@export var exit_duration: float = 0.32

@onready var _icon: TextureRect = %ToastIcon
@onready var _eyebrow_label: Label = %ToastEyebrow
@onready var _name_label: Label = %ToastName
@onready var _reward_label: Label = %ToastReward

var _queue: Array[Dictionary] = []
var _is_showing: bool = false
var _tween: Tween = null


func _ready() -> void:
	visible = false
	modulate.a = 0.0


func show_skill(skill: SkillData) -> void:
	if not skill:
		return
	show_custom_toast("SKILL ZÍSKÁN!", skill.display_name, skill.format_reward_text(), skill.icon)


func show_custom_toast(eyebrow: String, title: String, subtitle: String = "", icon_tex: Texture2D = null) -> void:
	_queue.append({
		"eyebrow": eyebrow,
		"title": title,
		"subtitle": subtitle,
		"icon": icon_tex,
	})
	if not _is_showing:
		_play_next()


func clear_toast() -> void:
	_queue.clear()
	_is_showing = false
	if _tween and _tween.is_valid():
		_tween.kill()
	visible = false
	modulate.a = 0.0


func _play_next() -> void:
	if _queue.is_empty():
		_is_showing = false
		visible = false
		return

	_is_showing = true
	var item: Dictionary = _queue.pop_front()
	var icon_tex: Texture2D = item.get("icon") as Texture2D
	if _icon:
		_icon.texture = icon_tex
		_icon.visible = icon_tex != null
	if _eyebrow_label:
		_eyebrow_label.text = str(item.get("eyebrow", ""))
	if _name_label:
		_name_label.text = str(item.get("title", ""))
	if _reward_label:
		var subtitle_text := str(item.get("subtitle", ""))
		_reward_label.text = subtitle_text
		_reward_label.visible = not subtitle_text.is_empty()

	visible = true
	modulate.a = 0.0
	scale = Vector2(0.86, 0.86)
	call_deferred("_sync_pivot")

	if _tween and _tween.is_valid():
		_tween.kill()

	_tween = create_tween().set_ignore_time_scale(true)
	_tween.set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, enter_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, enter_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.chain().tween_interval(display_duration)
	_tween.chain().tween_property(self, "modulate:a", 0.0, exit_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_play_next)


func _sync_pivot() -> void:
	pivot_offset = size * 0.5
