class_name PauseMenu
extends CanvasLayer

const MAIN_MENU_SCENE_PATH := "res://src/ui/title_screen.tscn"

@export_group("Audio (UI SFX)")
@export var sfx_hover: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/hover.wav")
@export var sfx_click: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/click.wav")
@export var sfx_confirm: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/confirm.wav")
@export var sfx_cancel: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/cancel.wav")

@onready var _backdrop: ColorRect = %Backdrop
@onready var _main_panel: PanelContainer = %MainPanel
@onready var _briefing_panel: BriefingPanel = %BriefingPanel
@onready var _settings_panel: SettingsPanel = %SettingsPanel
@onready var _resume_button: Button = %ResumeButton
@onready var _restart_button: Button = %RestartButton
@onready var _briefing_button: Button = %BriefingButton
@onready var _settings_button: Button = %SettingsButton
@onready var _main_menu_button: Button = %MainMenuButton

var can_pause_callback: Callable
var _is_open: bool = false
var _sfx_ready: bool = false


func _ready() -> void:
	_backdrop.visible = false
	_briefing_panel.visible = false
	_settings_panel.visible = false

	_resume_button.pressed.connect(_on_resume_pressed)
	_restart_button.pressed.connect(_on_restart_pressed)
	_briefing_button.pressed.connect(_on_briefing_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_main_menu_button.pressed.connect(_on_main_menu_pressed)
	_briefing_panel.close_requested.connect(_close_subpanel.bind(_briefing_button))
	_settings_panel.close_requested.connect(_close_subpanel.bind(_settings_button))

	for btn: Button in [_resume_button, _restart_button, _briefing_button, _settings_button, _main_menu_button]:
		btn.focus_entered.connect(_play_hover_sfx)
		btn.mouse_entered.connect(_on_button_hovered.bind(btn))


func is_open() -> bool:
	return _is_open


func open_pause() -> void:
	if not _is_open and _can_open_pause():
		_open_pause_menu()


func toggle_pause() -> void:
	if _is_open:
		if _settings_panel.visible:
			_close_subpanel(_settings_button)
		elif _briefing_panel.visible:
			_close_subpanel(_briefing_button)
		else:
			_close_pause_menu()
	elif _can_open_pause():
		_open_pause_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		toggle_pause()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	var viewport := get_viewport()
	if not viewport:
		return

	if _is_open and _settings_panel.visible and _settings_panel.has_open_popup():
		return

	if event.is_action_pressed(&"ui_cancel"):
		if _is_open:
			if _settings_panel.visible:
				_close_subpanel(_settings_button)
			elif _briefing_panel.visible:
				_close_subpanel(_briefing_button)
			else:
				_close_pause_menu()
			viewport.set_input_as_handled()
		elif _can_open_pause():
			_open_pause_menu()
			viewport.set_input_as_handled()
		return

	if not _is_open:
		return

	var focused := viewport.gui_get_focus_owner()
	if _settings_panel.visible and focused is Slider:
		if event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_right"):
			return
		if event.is_action_pressed(&"move_left"):
			(focused as Slider).value -= (focused as Slider).step
			viewport.set_input_as_handled()
			return
		if event.is_action_pressed(&"move_right"):
			(focused as Slider).value += (focused as Slider).step
			viewport.set_input_as_handled()
			return

	if _handle_directional_navigation(event, focused):
		viewport.set_input_as_handled()
		return

	if event.is_action_pressed(&"menu_confirm") or event.is_action_pressed(&"ui_select") or event.is_action_pressed(&"ui_accept"):
		if focused is OptionButton:
			viewport.set_input_as_handled()
			(focused as OptionButton).show_popup()
		elif focused is BaseButton:
			viewport.set_input_as_handled()
			var btn := focused as BaseButton
			if btn.toggle_mode:
				btn.button_pressed = not btn.button_pressed
			else:
				btn.pressed.emit()


func _can_open_pause() -> bool:
	if can_pause_callback.is_valid():
		return bool(can_pause_callback.call())
	return not get_tree().paused


func _open_pause_menu() -> void:
	_is_open = true
	_sfx_ready = false
	_main_panel.visible = true
	_briefing_panel.visible = false
	_settings_panel.visible = false
	_backdrop.visible = true
	get_tree().paused = true
	_play_ui_sfx(sfx_click)
	_resume_button.grab_focus()
	call_deferred("_enable_sfx")


func _close_pause_menu() -> void:
	_is_open = false
	_sfx_ready = false
	_backdrop.visible = false
	_briefing_panel.visible = false
	_settings_panel.visible = false
	get_tree().paused = false
	_play_ui_sfx(sfx_cancel)


func _on_resume_pressed() -> void:
	_close_pause_menu()


func _on_restart_pressed() -> void:
	_play_ui_sfx(sfx_confirm)
	_is_open = false
	_backdrop.visible = false
	var tree := get_tree()
	tree.paused = false
	tree.reload_current_scene()


func _on_briefing_pressed() -> void:
	_play_ui_sfx(sfx_click)
	_sfx_ready = false
	_main_panel.visible = false
	_settings_panel.visible = false
	_briefing_panel.visible = true
	_briefing_panel.open_panel("Zpět")


func _on_settings_pressed() -> void:
	_play_ui_sfx(sfx_click)
	_sfx_ready = false
	_main_panel.visible = false
	_briefing_panel.visible = false
	_settings_panel.visible = true
	_settings_panel.open_panel("Zpět", true)


func _close_subpanel(return_button: Button) -> void:
	_play_ui_sfx(sfx_cancel)
	_sfx_ready = false
	_briefing_panel.visible = false
	_settings_panel.visible = false
	_main_panel.visible = true
	if is_instance_valid(return_button):
		return_button.grab_focus()
	else:
		_resume_button.grab_focus()
	call_deferred("_enable_sfx")


func _on_main_menu_pressed() -> void:
	_play_ui_sfx(sfx_cancel)
	_is_open = false
	_backdrop.visible = false
	AudioManager.stop_music(0.4)
	AudioManager.stop_ambient(0.4)
	var tree := get_tree()
	tree.paused = false
	tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _handle_directional_navigation(event: InputEvent, focused: Control) -> bool:
	var side: Side
	if event.is_action_pressed(&"move_up") or event.is_action_pressed(&"ui_up"):
		side = SIDE_TOP
	elif event.is_action_pressed(&"move_down") or event.is_action_pressed(&"ui_down"):
		side = SIDE_BOTTOM
	elif event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
		side = SIDE_LEFT
	elif event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
		side = SIDE_RIGHT
	else:
		return false

	# Šipky vlevo/vpravo nechá posuvníku hlasitosti.
	if focused is Range and (side == SIDE_LEFT or side == SIDE_RIGHT):
		return false

	if not is_instance_valid(focused):
		if _settings_panel.visible:
			_settings_panel.get_default_focus_control().grab_focus()
		elif _briefing_panel.visible:
			_briefing_panel.get_default_focus_control().grab_focus()
		else:
			_resume_button.grab_focus()
		return true

	var next_ctrl := focused.find_valid_focus_neighbor(side)
	if is_instance_valid(next_ctrl) and next_ctrl.is_visible_in_tree():
		next_ctrl.grab_focus()
		return true
	return false


func _on_button_hovered(btn: Button) -> void:
	if _is_open and btn.is_visible_in_tree():
		btn.grab_focus()


func _enable_sfx() -> void:
	_sfx_ready = true


func _play_ui_sfx(stream: AudioStream, volume_db: float = 0.0, pitch_jitter: float = 0.04) -> void:
	if stream:
		AudioManager.play_sfx(stream, volume_db, pitch_jitter)


func _play_hover_sfx() -> void:
	if _sfx_ready:
		_play_ui_sfx(sfx_hover, -4.0, 0.05)
