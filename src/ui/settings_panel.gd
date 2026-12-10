class_name SettingsPanel
extends PanelContainer

signal close_requested

@export_group("Audio (UI SFX)")
@export var sfx_hover: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/hover.wav")
@export var sfx_click: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/click.wav")
@export var sfx_select: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/select.wav")
@export var sfx_cancel: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/cancel.wav")

@onready var _master_slider: HSlider = %MasterSlider
@onready var _master_value: Label = %MasterValue
@onready var _music_slider: HSlider = %MusicSlider
@onready var _music_value: Label = %MusicValue
@onready var _ambient_slider: HSlider = %AmbientSlider
@onready var _ambient_value: Label = %AmbientValue
@onready var _sfx_slider: HSlider = %SfxSlider
@onready var _sfx_value: Label = %SfxValue
@onready var _voice_slider: HSlider = %VoiceSlider
@onready var _voice_value: Label = %VoiceValue
@onready var _window_mode_row: Control = $Content/DisplaySection/DisplayVBox/WindowModeRow
@onready var _window_mode_option: OptionButton = %WindowModeOption
@onready var _vsync_row: Control = $Content/DisplaySection/DisplayVBox/VsyncRow
@onready var _vsync_button: Button = %VsyncButton
@onready var _mobile_controls_option: OptionButton = %MobileControlsOption
@onready var _dons_button: Button = %DonsButton
@onready var _reset_progress_button: Button = %ResetProgressButton
@onready var _reset_button: Button = %ResetButton
@onready var _close_button: Button = %CloseButton

var _settings: GameSettings
var _is_populating: bool = false
var _sfx_ready: bool = false
var _last_slider_sfx_ms: int = 0
var _bus_rows: Array[Dictionary] = []
var _confirming_progress_reset: bool = false
var _in_match: bool = false


func _ready() -> void:
	_bus_rows = [
		{"bus": &"Master", "slider": _master_slider, "label": _master_value},
		{"bus": &"Music", "slider": _music_slider, "label": _music_value},
		{"bus": &"Ambient", "slider": _ambient_slider, "label": _ambient_value},
		{"bus": &"SFX", "slider": _sfx_slider, "label": _sfx_value},
		{"bus": &"Voice", "slider": _voice_slider, "label": _voice_value},
	]

	_setup_window_mode_options()
	_connect_signals()
	_load_and_sync_ui()


func open_panel(close_button_text: String = "Zpět", in_match: bool = false) -> void:
	_sfx_ready = false
	_in_match = in_match
	_reset_progress_button_state()
	_close_button.text = close_button_text
	_load_and_sync_ui()
	_apply_in_match_locks()
	_master_slider.grab_focus()
	call_deferred("_enable_sfx")


func _apply_in_match_locks() -> void:
	if not is_instance_valid(_dons_button):
		return
	_dons_button.disabled = _in_match
	_dons_button.modulate.a = 0.55 if _in_match else 1.0
	_dons_button.focus_mode = Control.FOCUS_NONE if _in_match else Control.FOCUS_ALL
	if _in_match:
		_mobile_controls_option.focus_neighbor_bottom = _mobile_controls_option.get_path_to(_reset_progress_button)
		_reset_progress_button.focus_neighbor_top = _reset_progress_button.get_path_to(_mobile_controls_option)
	else:
		_mobile_controls_option.focus_neighbor_bottom = _mobile_controls_option.get_path_to(_dons_button)
		_reset_progress_button.focus_neighbor_top = _reset_progress_button.get_path_to(_dons_button)


func has_open_popup() -> bool:
	var window_open := is_instance_valid(_window_mode_option) and _window_mode_option.get_popup().visible
	var mobile_open := is_instance_valid(_mobile_controls_option) and _mobile_controls_option.get_popup().visible
	return window_open or mobile_open


func get_default_focus_control() -> Control:
	return _master_slider


func _setup_window_mode_options() -> void:
	_mobile_controls_option.clear()
	_mobile_controls_option.add_item("Automaticky", GameSettings.MobileControlsMode.AUTO)
	_mobile_controls_option.add_item("Zapnuto", GameSettings.MobileControlsMode.ON)
	_mobile_controls_option.add_item("Vypnuto", GameSettings.MobileControlsMode.OFF)

	if GameSettings.is_mobile_native():
		if is_instance_valid(_window_mode_row):
			_window_mode_row.visible = false
		if is_instance_valid(_vsync_row):
			_vsync_row.visible = false
		_window_mode_option.focus_mode = Control.FOCUS_NONE
		_vsync_button.focus_mode = Control.FOCUS_NONE
		_voice_slider.focus_neighbor_bottom = _voice_slider.get_path_to(_mobile_controls_option)
		_mobile_controls_option.focus_neighbor_top = _mobile_controls_option.get_path_to(_voice_slider)
		return

	_window_mode_option.clear()
	_window_mode_option.add_item("Okno", GameSettings.WindowModeOption.WINDOWED)
	_window_mode_option.add_item("Celá obrazovka", GameSettings.WindowModeOption.FULLSCREEN)
	if not GameSettings.is_web():
		_window_mode_option.add_item("Bezokrajové okno", GameSettings.WindowModeOption.BORDERLESS)
	else:
		if is_instance_valid(_vsync_row):
			_vsync_row.visible = false
		_vsync_button.focus_mode = Control.FOCUS_NONE
		_window_mode_option.focus_neighbor_bottom = _window_mode_option.get_path_to(_mobile_controls_option)
		_mobile_controls_option.focus_neighbor_top = _mobile_controls_option.get_path_to(_window_mode_option)


func _connect_signals() -> void:
	for row in _bus_rows:
		var slider: HSlider = row["slider"]
		var bus_name: StringName = row["bus"]
		var value_label: Label = row["label"]
		slider.value_changed.connect(_on_volume_slider_changed.bind(bus_name, value_label))
		slider.focus_entered.connect(_play_hover_sfx)
		slider.mouse_entered.connect(_on_control_hovered.bind(slider))

	_window_mode_option.item_selected.connect(_on_window_mode_selected)
	_window_mode_option.focus_entered.connect(_play_hover_sfx)
	_window_mode_option.pressed.connect(_play_click_sfx)
	_window_mode_option.get_popup().id_focused.connect(_on_popup_item_focused)

	_vsync_button.toggled.connect(_on_vsync_toggled)
	_vsync_button.focus_entered.connect(_play_hover_sfx)
	_vsync_button.mouse_entered.connect(_on_control_hovered.bind(_vsync_button))

	_mobile_controls_option.item_selected.connect(_on_mobile_controls_selected)
	_mobile_controls_option.focus_entered.connect(_play_hover_sfx)
	_mobile_controls_option.pressed.connect(_play_click_sfx)
	_mobile_controls_option.get_popup().id_focused.connect(_on_popup_item_focused)

	_dons_button.toggled.connect(_on_dons_toggled)
	_dons_button.focus_entered.connect(_play_hover_sfx)
	_dons_button.mouse_entered.connect(_on_control_hovered.bind(_dons_button))

	_reset_progress_button.pressed.connect(_on_reset_progress_pressed)
	_reset_progress_button.focus_entered.connect(_play_hover_sfx)
	_reset_progress_button.focus_exited.connect(_on_reset_progress_focus_exited)
	_reset_progress_button.mouse_entered.connect(_on_control_hovered.bind(_reset_progress_button))

	_reset_button.pressed.connect(_on_reset_pressed)
	_reset_button.focus_entered.connect(_play_hover_sfx)
	_reset_button.mouse_entered.connect(_on_control_hovered.bind(_reset_button))

	_close_button.pressed.connect(_on_close_pressed)
	_close_button.focus_entered.connect(_play_hover_sfx)
	_close_button.mouse_entered.connect(_on_control_hovered.bind(_close_button))


func _load_and_sync_ui() -> void:
	_is_populating = true
	_settings = GameSettings.load_or_create()
	for row in _bus_rows:
		var slider: HSlider = row["slider"]
		var label: Label = row["label"]
		var bus_name: StringName = row["bus"]
		var pct := roundi(_settings.get_volume(bus_name) * 100.0)
		slider.value = pct
		label.text = "%d %%" % pct

	if not GameSettings.is_mobile_native():
		if GameSettings.is_web():
			var is_fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			var web_mode := GameSettings.WindowModeOption.FULLSCREEN if is_fs else GameSettings.WindowModeOption.WINDOWED
			var web_idx := _window_mode_option.get_item_index(web_mode)
			if web_idx >= 0:
				_window_mode_option.select(web_idx)
		else:
			var mode_idx := _window_mode_option.get_item_index(_settings.window_mode)
			_window_mode_option.select(mode_idx if mode_idx >= 0 else 0)
	_vsync_button.button_pressed = _settings.vsync_enabled
	_update_vsync_button_text(_settings.vsync_enabled)
	var mobile_idx := _mobile_controls_option.get_item_index(_settings.mobile_controls_mode)
	_mobile_controls_option.select(mobile_idx if mobile_idx >= 0 else 0)
	_dons_button.button_pressed = _settings.dons_enabled
	_update_dons_button_text(_settings.dons_enabled)
	_is_populating = false


func _on_volume_slider_changed(value: float, bus_name: StringName, value_label: Label) -> void:
	var pct := roundi(value)
	value_label.text = "%d %%" % pct
	if _is_populating or not _settings:
		return
	var linear := clampf(value / 100.0, 0.0, 1.0)
	_settings.set_volume(bus_name, linear)
	AudioManager.set_bus_linear_volume(bus_name, linear)
	_settings.save_to_disk()
	_play_slider_tick_sfx()


func _on_window_mode_selected(index: int) -> void:
	if _is_populating or not _settings:
		return
	var mode_id := _window_mode_option.get_item_id(index)
	_settings.window_mode = mode_id
	GameSettings.apply_window_mode(mode_id)
	if not GameSettings.is_web():
		_settings.save_to_disk()
	_play_ui_sfx(sfx_select)


func _on_vsync_toggled(toggled_on: bool) -> void:
	_update_vsync_button_text(toggled_on)
	if _is_populating or not _settings:
		return
	_settings.vsync_enabled = toggled_on
	GameSettings.apply_vsync(toggled_on)
	_settings.save_to_disk()
	_play_ui_sfx(sfx_select)


func _on_mobile_controls_selected(index: int) -> void:
	if _is_populating or not _settings:
		return
	var mode_id := _mobile_controls_option.get_item_id(index)
	_settings.mobile_controls_mode = mode_id
	GameSettings.apply_mobile_controls_mode(mode_id)
	_settings.save_to_disk()
	_play_ui_sfx(sfx_select)


func _on_dons_toggled(toggled_on: bool) -> void:
	if _in_match:
		return
	_update_dons_button_text(toggled_on)
	if _is_populating or not _settings:
		return
	_settings.dons_enabled = toggled_on
	_settings.save_to_disk()
	_play_ui_sfx(sfx_select)


func _update_dons_button_text(enabled: bool) -> void:
	_dons_button.text = "Zapnuto" if enabled else "Vypnuto"


func _update_vsync_button_text(enabled: bool) -> void:
	_vsync_button.text = "Zapnuto" if enabled else "Vypnuto"


func _on_reset_progress_pressed() -> void:
	if not _confirming_progress_reset:
		_confirming_progress_reset = true
		_reset_progress_button.text = "Opravdu smazat?"
		_reset_progress_button.add_theme_color_override(&"font_color", Color(1.0, 0.45, 0.42, 1.0))
		_play_ui_sfx(sfx_click)
		return

	_confirming_progress_reset = false
	GameProgress.reset_progress(true)
	_reset_progress_button.remove_theme_color_override(&"font_color")
	_reset_progress_button.text = "Smazáno!"
	_play_ui_sfx(sfx_cancel)


func _on_reset_progress_focus_exited() -> void:
	if _confirming_progress_reset:
		_reset_progress_button_state()


func _reset_progress_button_state() -> void:
	_confirming_progress_reset = false
	if is_instance_valid(_reset_progress_button):
		_reset_progress_button.text = "Smazat data"
		_reset_progress_button.remove_theme_color_override(&"font_color")


func _on_reset_pressed() -> void:
	var preserved_dons := _settings.dons_enabled if (_in_match and _settings) else true
	if not _settings:
		_settings = GameSettings.new()
	_settings.reset_to_defaults()
	if _in_match:
		_settings.dons_enabled = preserved_dons
	_settings.apply_all()
	_settings.save_to_disk()
	_load_and_sync_ui()
	_apply_in_match_locks()
	_play_ui_sfx(sfx_click)


func _on_close_pressed() -> void:
	close_requested.emit()


func _on_control_hovered(ctrl: Control) -> void:
	if is_visible_in_tree() and not has_open_popup():
		ctrl.grab_focus()


func _on_popup_item_focused(_id: int) -> void:
	_play_hover_sfx()


func _enable_sfx() -> void:
	_sfx_ready = true


func _play_ui_sfx(stream: AudioStream, volume_db: float = 0.0, pitch_jitter: float = 0.04) -> void:
	if stream:
		AudioManager.play_sfx(stream, volume_db, pitch_jitter)


func _play_hover_sfx() -> void:
	if _sfx_ready:
		_play_ui_sfx(sfx_hover, -4.0, 0.05)


func _play_click_sfx() -> void:
	_play_ui_sfx(sfx_click)


func _play_slider_tick_sfx() -> void:
	if not _sfx_ready:
		return
	var now := Time.get_ticks_msec()
	if now - _last_slider_sfx_ms < 75:
		return
	_last_slider_sfx_ms = now
	_play_ui_sfx(sfx_hover, -7.0, 0.03)
