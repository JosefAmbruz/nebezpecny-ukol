class_name BriefingPanel
extends PanelContainer

signal close_requested

@export_group("Audio (UI SFX)")
@export var sfx_hover: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/hover.wav")

@onready var _close_button: Button = %CloseButton

var _sfx_ready: bool = false


func _ready() -> void:
	_close_button.pressed.connect(_on_close_pressed)
	_close_button.focus_entered.connect(_play_hover_sfx)
	_close_button.mouse_entered.connect(_on_close_hovered)


func open_panel(close_button_text: String = "Zavřít") -> void:
	_sfx_ready = false
	_close_button.text = close_button_text
	_close_button.grab_focus()
	call_deferred("_enable_sfx")


func get_default_focus_control() -> Control:
	return _close_button


func _on_close_pressed() -> void:
	close_requested.emit()


func _on_close_hovered() -> void:
	if is_visible_in_tree():
		_close_button.grab_focus()


func _enable_sfx() -> void:
	_sfx_ready = true


func _play_hover_sfx() -> void:
	if _sfx_ready and sfx_hover:
		AudioManager.play_sfx(sfx_hover, -4.0, 0.05)
