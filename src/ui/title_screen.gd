extends Control

const WORLD_SCENE_PATH := "res://src/world.tscn"
const CHAMELEON_CHANGES_REQUIRED := 15
const REAL_PHOTOS_LOGO_CLICKS_REQUIRED := 12

@export var families: PackedStringArray = PackedStringArray([
	"Benedetti",
	"Constanza",
	"Fettuccione",
	"Gambino",
	"Longitudo",
	"Melagrana",
	"Mortifera",
	"Quixote",
	"Riccio",
	"Ruvido",
	"Stivali",
	"Vega",
])

@export var default_face_texture: Texture2D = preload("res://assets/faces/face1.png")
@export var default_skin_color: Color = Color(0.89, 0.67, 0.50, 1.0)
@export var studio_logo_texture: Texture2D

@export_group("Audio (UI SFX)")
@export var sfx_hover: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/hover.wav")
@export var sfx_click: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/click.wav")
@export var sfx_confirm: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/confirm.wav")
@export var sfx_select: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/select.wav")
@export var sfx_cancel: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/cancel.wav")
@export var sfx_logo_boop: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/toggle_on.wav")

@onready var _briefing_button: Button = %BriefingButton
@onready var _play_button: Button = %PlayButton
@onready var _customize_button: Button = %CustomizeButton
@onready var _leaderboard_button: BaseButton = %LeaderboardButton
@onready var _skills_button: BaseButton = %SkillsButton
@onready var _settings_button: BaseButton = %SettingsButton
@onready var _quit_button: BaseButton = %QuitButton
@onready var _name_input: LineEdit = %NameInput
@onready var _enter_key_hint: PanelContainer = %EnterKeyHint
@onready var _family_option: OptionButton = %FamilyOption
@onready var _photos_row: Control = $LeftPanel/PhotosRow
@onready var _real_photos_toggle: CheckButton = %RealPhotosToggle
@onready var _focus_toothbrush: TextureRect = %FocusToothbrush
@onready var _version_label: Label = %VersionLabel
@onready var _studio_logo_button: PanelContainer = %StudioLogoButton
@onready var _studio_logo_texture_rect: TextureRect = %StudioLogoTexture
@onready var _character_preview_container: SubViewportContainer = %CharacterPreviewContainer
@onready var _character_visuals: CharacterVisuals = %CharacterVisuals
@onready var _overlay_backdrop: ColorRect = %OverlayBackdrop
@onready var _briefing_panel: BriefingPanel = %BriefingPanel
@onready var _settings_panel: SettingsPanel = %SettingsPanel
@onready var _skills_panel: SkillsPanel = %SkillsPanel
@onready var _leaderboard_panel: LeaderboardPanel = %LeaderboardPanel
@onready var _skill_toast: SkillToast = %SkillToast
@onready var _left_panel: Control = $LeftPanel

var profile: PlayerProfile
var _brush_tween: Tween
var _logo_tween: Tween
var _return_focus_control: Control
var _brush_targets: Array[Control] = []
var _is_editing_name: bool = false
var _sfx_ready: bool = false
var _is_quitting: bool = false
var _appearance_editor: AppearanceEditor
var _appearance_change_count: int = 0
var _studio_logo_clicks: int = 0


func _ready() -> void:
	GameProgress.reset_consecutive_deaths()
	AudioManager.stop_ambient(0.2)
	_setup_version()
	_setup_studio_logo()
	_setup_character_preview()
	_setup_families()
	_load_profile()
	_sync_real_photos_visibility()
	_setup_appearance_editor()
	_setup_platform_ui()
	_name_input.editable = false
	_setup_focus_navigation()
	_connect_signals()

	_play_button.grab_focus()
	call_deferred("_snap_toothbrush_to_control", _play_button)
	call_deferred("_enable_ui_sfx")


func _exit_tree() -> void:
	if GameProgress.skill_earned.is_connected(_on_menu_skill_earned):
		GameProgress.skill_earned.disconnect(_on_menu_skill_earned)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if _is_editing_name:
		_stop_editing_name(true, true)
		return
	if _appearance_editor and _appearance_editor.visible:
		_close_appearance_editor()
		return
	if _overlay_backdrop and _overlay_backdrop.visible:
		_close_overlay()
		return


func _process(_delta: float) -> void:
	_update_character_look()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	var viewport := get_viewport()
	if not viewport:
		return

	if _appearance_editor.visible:
		if _appearance_editor.has_open_popup():
			return
		if event.is_action_pressed(&"ui_cancel"):
			_close_appearance_editor()
			viewport.set_input_as_handled()
			return
		if viewport.gui_get_focus_owner() is LineEdit:
			return

	if _overlay_backdrop.visible:
		if _settings_panel.visible:
			if _settings_panel.has_open_popup():
				return
			if event.is_action_pressed(&"ui_cancel"):
				_close_overlay()
				viewport.set_input_as_handled()
				return
			var overlay_focused := viewport.gui_get_focus_owner()
			if overlay_focused is Slider:
				if event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_right"):
					return
				if event.is_action_pressed(&"move_left"):
					(overlay_focused as Slider).value -= (overlay_focused as Slider).step
					viewport.set_input_as_handled()
					return
				if event.is_action_pressed(&"move_right"):
					(overlay_focused as Slider).value += (overlay_focused as Slider).step
					viewport.set_input_as_handled()
					return
			if _handle_directional_navigation(event, overlay_focused):
				viewport.set_input_as_handled()
				return
			if event.is_action_pressed(&"menu_confirm") or event.is_action_pressed(&"ui_select") or event.is_action_pressed(&"ui_accept"):
				if _can_activate_focused_control(overlay_focused):
					viewport.set_input_as_handled()
					_activate_focused_control(overlay_focused)
			return

		if _leaderboard_panel.visible:
			if event.is_action_pressed(&"ui_cancel"):
				_close_overlay()
				viewport.set_input_as_handled()
				return
			if event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"move_up"):
				_leaderboard_panel.scroll_by(-LeaderboardPanel.KEYBOARD_SCROLL_STEP)
				viewport.set_input_as_handled()
				return
			if event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"move_down"):
				_leaderboard_panel.scroll_by(LeaderboardPanel.KEYBOARD_SCROLL_STEP)
				viewport.set_input_as_handled()
				return
			if event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"move_left"):
				_leaderboard_panel.switch_tab(LeaderboardPanel.Tab.PLAYERS)
				viewport.set_input_as_handled()
				return
			if event.is_action_pressed(&"ui_right") or event.is_action_pressed(&"move_right"):
				_leaderboard_panel.switch_tab(LeaderboardPanel.Tab.FAMILIES)
				viewport.set_input_as_handled()
				return
			if event.is_action_pressed(&"menu_confirm") or event.is_action_pressed(&"ui_select") or event.is_action_pressed(&"ui_accept"):
				var lb_focused := viewport.gui_get_focus_owner()
				if _can_activate_focused_control(lb_focused):
					viewport.set_input_as_handled()
					_activate_focused_control(lb_focused)
				else:
					_close_overlay()
					viewport.set_input_as_handled()
			return

		if _skills_panel.visible:
			if event.is_action_pressed(&"ui_up") or event.is_action_pressed(&"move_up"):
				_skills_panel.scroll_by(-SkillsPanel.KEYBOARD_SCROLL_STEP)
				viewport.set_input_as_handled()
				return
			if event.is_action_pressed(&"ui_down") or event.is_action_pressed(&"move_down"):
				_skills_panel.scroll_by(SkillsPanel.KEYBOARD_SCROLL_STEP)
				viewport.set_input_as_handled()
				return

		if event.is_action_pressed(&"ui_cancel"):
			_close_overlay()
			viewport.set_input_as_handled()
		elif event.is_action_pressed(&"menu_confirm") or event.is_action_pressed(&"ui_select") or event.is_action_pressed(&"ui_accept"):
			_close_overlay()
			viewport.set_input_as_handled()
		return

	if _family_option.get_popup().visible:
		return

	var focused := viewport.gui_get_focus_owner()
	if focused == _name_input:
		if _is_editing_name:
			if _is_enter_key(event):
				_stop_editing_name(true, false)
				viewport.set_input_as_handled()
			elif event.is_action_pressed(&"ui_cancel"):
				_stop_editing_name(true, true)
				viewport.set_input_as_handled()
			return
		if _is_enter_key(event):
			_start_editing_name()
			viewport.set_input_as_handled()
			return

	if _handle_directional_navigation(event, focused):
		viewport.set_input_as_handled()
		return

	if event.is_action_pressed(&"menu_confirm") or event.is_action_pressed(&"ui_select"):
		if _can_activate_focused_control(focused):
			viewport.set_input_as_handled()
			_activate_focused_control(focused)


func _is_enter_key(event: InputEventKey) -> bool:
	return event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER


func _setup_version() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	if version.is_empty():
		version = "0.1.0"
	_version_label.text = "verze %s" % version


func _setup_studio_logo() -> void:
	_studio_logo_button.pivot_offset = _studio_logo_button.size * 0.5
	if studio_logo_texture:
		_studio_logo_texture_rect.texture = studio_logo_texture
		_studio_logo_texture_rect.visible = true
		var label := _studio_logo_button.get_node_or_null("StudioLogoVBox/StudioLogoLabel") as Label
		if label:
			label.visible = false


func _setup_character_preview() -> void:
	if not _character_visuals:
		return
	var appearance := CharacterAppearance.new()
	appearance.face_texture = default_face_texture
	appearance.skin_color = default_skin_color
	_character_visuals.appearance = appearance
	_character_visuals.look_forward()


func _setup_appearance_editor() -> void:
	_refresh_preview()
	_appearance_editor = AppearanceEditor.new()
	add_child(_appearance_editor)
	_appearance_editor.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 88)
	# Pravý okraj drží na místě, při delším obsahu se panel roztahuje doleva
	_appearance_editor.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_appearance_editor.grow_vertical = Control.GROW_DIRECTION_BOTH
	_appearance_editor.appearance_changed.connect(func(a: CharacterAppearance) -> void:
		_character_visuals.appearance = a
		_play_hover_sfx()
		_appearance_change_count += 1
		if _appearance_change_count >= CHAMELEON_CHANGES_REQUIRED:
			var pname := profile.get_effective_name() if profile else PlayerProfile.DEFAULT_NAME
			var fam := profile.family if profile else ""
			GameProgress.try_earn_skill(MatchSkillTracker.SKILL_CHAMELEON, pname, fam)
	)
	_appearance_editor.closed.connect(_close_appearance_editor)


## Náhled ukazuje vzhled, se kterým hráč v aktuálním režimu půjde do hry.
func _refresh_preview() -> void:
	var play_appearance := profile.get_play_appearance(AppearanceEditor.POOL)
	if play_appearance:
		_character_visuals.appearance = play_appearance
	else:
		_setup_character_preview()


func _open_appearance_editor() -> void:
	# Editor je vpravo mimo overlay, aby byla postava uprostřed vidět.
	_left_panel.visible = false
	_customize_button.visible = false
	_appearance_editor.open(profile.get_play_appearance(AppearanceEditor.POOL), profile.use_real_photos)
	# Počet řádků se liší podle režimu – panel se zmenší na obsah a znovu ukotví vpravo.
	_appearance_editor.reset_size()
	_appearance_editor.set_anchors_and_offsets_preset.call_deferred(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 88)


func _on_real_photos_toggled(enabled: bool) -> void:
	profile.use_real_photos = enabled
	_save_profile()
	_play_ui_sfx(sfx_select)
	_refresh_preview()
	# S reálnými fotkami musí mít hráč vybranou svou fotku
	if enabled and not profile.get_play_appearance(AppearanceEditor.POOL):
		_open_appearance_editor()


func _close_appearance_editor() -> void:
	_appearance_editor.close_popups()
	if _appearance_editor.appearance.photo_name.is_empty():
		profile.appearance = _appearance_editor.appearance
	else:
		profile.photo_name = _appearance_editor.appearance.photo_name
		profile.photo_clothing_color = _appearance_editor.appearance.clothing_color
	_save_profile()
	_play_ui_sfx(sfx_confirm)
	_appearance_editor.visible = false
	_left_panel.visible = true
	_customize_button.visible = true
	_customize_button.grab_focus()


func _setup_families() -> void:
	_family_option.clear()
	for family_name in families:
		_family_option.add_item(family_name)


func _load_profile() -> void:
	profile = PlayerProfile.load_or_create()

	var saved_name := profile.player_name.strip_edges()
	if saved_name.is_empty() or saved_name == PlayerProfile.DEFAULT_NAME:
		_name_input.text = ""
	else:
		_name_input.text = saved_name

	var selected_index := 0
	if not profile.family.is_empty():
		for i in range(_family_option.item_count):
			if _family_option.get_item_text(i) == profile.family:
				selected_index = i
				break
	if _family_option.item_count > 0:
		_family_option.select(selected_index)
		profile.family = _family_option.get_item_text(selected_index)
	_real_photos_toggle.set_pressed_no_signal(profile.use_real_photos)


func _save_profile() -> void:
	if not profile:
		profile = PlayerProfile.new()
	var entered_name := _name_input.text.strip_edges()
	profile.player_name = PlayerProfile.DEFAULT_NAME if entered_name.is_empty() else entered_name
	if _family_option.selected >= 0 and _family_option.selected < _family_option.item_count:
		profile.family = _family_option.get_item_text(_family_option.selected)
	profile.save_to_disk()


func _setup_platform_ui() -> void:
	if OS.has_feature("web"):
		_quit_button.visible = false
		_quit_button.focus_mode = Control.FOCUS_NONE
		_settings_button.focus_neighbor_right = NodePath("")


func _setup_focus_navigation() -> void:
	_brush_targets = [
		_briefing_button,
		_play_button,
		_customize_button,
		_leaderboard_button,
		_skills_button,
		_settings_button,
	]
	if not OS.has_feature("web"):
		_brush_targets.append(_quit_button)


func _connect_signals() -> void:
	_briefing_button.pressed.connect(_on_briefing_pressed)
	_play_button.pressed.connect(_on_play_pressed)
	_customize_button.pressed.connect(_on_customize_pressed)
	_leaderboard_button.pressed.connect(_on_leaderboard_pressed)
	_skills_button.pressed.connect(_on_skills_pressed)
	_settings_button.pressed.connect(_on_settings_pressed)
	_quit_button.pressed.connect(_on_quit_pressed)
	_briefing_panel.close_requested.connect(_close_overlay)
	_settings_panel.close_requested.connect(_close_overlay)
	_skills_panel.close_requested.connect(_close_overlay)
	_leaderboard_panel.close_requested.connect(_close_overlay)
	GameProgress.skill_earned.connect(_on_menu_skill_earned)

	_name_input.text_changed.connect(_on_name_changed)
	_family_option.item_selected.connect(_on_family_selected)
	_real_photos_toggle.toggled.connect(_on_real_photos_toggled)

	_studio_logo_button.gui_input.connect(_on_studio_logo_gui_input)
	_overlay_backdrop.gui_input.connect(_on_overlay_backdrop_gui_input)
	resized.connect(_on_viewport_resized)
	get_viewport().gui_focus_changed.connect(_on_gui_focus_changed)

	for ctrl in _brush_targets:
		ctrl.focus_entered.connect(_on_brush_target_focused.bind(ctrl))
		ctrl.mouse_entered.connect(_on_brush_target_hovered.bind(ctrl))

	_name_input.focus_entered.connect(_on_name_input_focus_entered)
	_name_input.focus_exited.connect(_on_name_input_focus_exited)
	_name_input.gui_input.connect(_on_name_input_gui_input)
	_family_option.focus_entered.connect(_on_family_option_focus_entered)
	_family_option.pressed.connect(_on_family_option_pressed)
	_family_option.get_popup().id_focused.connect(_on_dropdown_item_focused)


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

	if not is_instance_valid(focused):
		if _settings_panel.visible:
			_settings_panel.get_default_focus_control().grab_focus()
		elif _briefing_panel.visible:
			_briefing_panel.get_default_focus_control().grab_focus()
		elif _skills_panel.visible:
			_skills_panel.get_default_focus_control().grab_focus()
		elif _leaderboard_panel.visible:
			_leaderboard_panel.get_default_focus_control().grab_focus()
		else:
			_play_button.grab_focus()
		return true

	var next_ctrl := focused.find_valid_focus_neighbor(side)
	if is_instance_valid(next_ctrl) and next_ctrl.is_visible_in_tree():
		next_ctrl.grab_focus()
		return true
	return false


func _can_activate_focused_control(focused: Control) -> bool:
	return is_instance_valid(focused) and (focused is OptionButton or focused is BaseButton)


func _activate_focused_control(focused: Control) -> bool:
	if not is_instance_valid(focused):
		return false
	if focused is OptionButton:
		(focused as OptionButton).show_popup()
		return true
	if focused is BaseButton and (focused as BaseButton).toggle_mode:
		(focused as BaseButton).button_pressed = not (focused as BaseButton).button_pressed
		return true
	if focused is BaseButton:
		var btn := focused as BaseButton
		if btn.toggle_mode:
			btn.button_pressed = not btn.button_pressed
		else:
			btn.pressed.emit()
		return true
	return false


func _enable_ui_sfx() -> void:
	_sfx_ready = true


func _play_ui_sfx(stream: AudioStream, volume_db: float = 0.0, pitch_jitter: float = 0.04) -> void:
	if stream:
		AudioManager.play_sfx(stream, volume_db, pitch_jitter)


func _play_hover_sfx() -> void:
	if _sfx_ready:
		_play_ui_sfx(sfx_hover, -4.0, 0.05)


func _on_family_option_focus_entered() -> void:
	_hide_toothbrush()
	_play_hover_sfx()


func _on_family_option_pressed() -> void:
	_play_ui_sfx(sfx_click)


func _on_dropdown_item_focused(_id: int) -> void:
	_play_hover_sfx()


func _on_name_input_focus_entered() -> void:
	_hide_toothbrush()
	_show_enter_key_hint()
	_play_hover_sfx()


func _on_name_input_focus_exited() -> void:
	_stop_editing_name(false, false)
	_hide_enter_key_hint()


func _on_name_input_gui_input(event: InputEvent) -> void:
	var clicked: bool = false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		clicked = mb.device != InputEvent.DEVICE_ID_EMULATION and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		clicked = (event as InputEventScreenTouch).pressed
	if clicked and not _is_editing_name:
		_start_editing_name()


func _start_editing_name() -> void:
	_is_editing_name = true
	_name_input.editable = true
	_name_input.grab_focus()
	_name_input.caret_column = _name_input.text.length()
	if _name_input.has_method(&"edit"):
		_name_input.edit()
	_show_enter_key_hint()
	_play_ui_sfx(sfx_click)


func _stop_editing_name(play_sound: bool = false, cancelled: bool = false) -> void:
	if _is_editing_name:
		_is_editing_name = false
		_name_input.editable = false
		_save_profile()
		if play_sound:
			_play_ui_sfx(sfx_cancel if cancelled else sfx_confirm)
	if _name_input.has_focus():
		_show_enter_key_hint()


func _show_enter_key_hint() -> void:
	if not is_instance_valid(_enter_key_hint):
		return
	if PlatformInput.is_touch_controls_active():
		_enter_key_hint.visible = false
		return
	_enter_key_hint.visible = true
	_enter_key_hint.modulate = Color(0.55, 0.92, 1.0, 1.0) if _is_editing_name else Color.WHITE
	call_deferred("_position_enter_key_hint")


func _hide_enter_key_hint() -> void:
	if is_instance_valid(_enter_key_hint):
		_enter_key_hint.visible = false


func _position_enter_key_hint() -> void:
	if not is_instance_valid(_enter_key_hint) or not is_instance_valid(_name_input):
		return
	var rect := _name_input.get_global_rect()
	var hint_size := _enter_key_hint.size
	_enter_key_hint.global_position = Vector2(
		rect.end.x + 10.0,
		rect.position.y + (rect.size.y - hint_size.y) * 0.5
	)


func _on_brush_target_hovered(ctrl: Control) -> void:
	if _overlay_backdrop.visible or _appearance_editor.visible:
		return
	if get_viewport().gui_get_focus_owner() == _name_input:
		return
	ctrl.grab_focus()


func _on_brush_target_focused(ctrl: Control) -> void:
	_move_toothbrush_to_control(ctrl, false)
	_play_hover_sfx()


func _snap_toothbrush_to_control(ctrl: Control) -> void:
	_move_toothbrush_to_control(ctrl, true)


func _get_toothbrush_target_position(ctrl: Control) -> Vector2:
	var rect := ctrl.get_global_rect()
	var brush_size := _focus_toothbrush.size
	if ctrl == _leaderboard_button or ctrl == _skills_button or ctrl == _settings_button or ctrl == _quit_button:
		return Vector2(rect.position.x - brush_size.x * 0.72, rect.position.y + (rect.size.y - brush_size.y) * 0.5)
	return Vector2(rect.position.x - brush_size.x * 0.24, rect.position.y + (rect.size.y - brush_size.y) * 0.5)


func _move_toothbrush_to_control(ctrl: Control, instant: bool) -> void:
	if not is_instance_valid(ctrl) or not is_instance_valid(_focus_toothbrush):
		return
	var target_pos := _get_toothbrush_target_position(ctrl)
	_focus_toothbrush.visible = true
	if _brush_tween and _brush_tween.is_valid():
		_brush_tween.kill()
	if instant:
		_focus_toothbrush.global_position = target_pos
		_focus_toothbrush.scale = Vector2.ONE
		return

	_brush_tween = create_tween().set_parallel(true)
	_brush_tween.tween_property(_focus_toothbrush, "global_position", target_pos, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_brush_tween.tween_property(_focus_toothbrush, "scale", Vector2(1.14, 0.9), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_brush_tween.chain().tween_property(_focus_toothbrush, "scale", Vector2.ONE, 0.10).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _on_gui_focus_changed(ctrl: Control) -> void:
	if ctrl not in _brush_targets:
		_hide_toothbrush()


func _hide_toothbrush() -> void:
	if _focus_toothbrush:
		_focus_toothbrush.visible = false


func _on_viewport_resized() -> void:
	_studio_logo_button.pivot_offset = _studio_logo_button.size * 0.5
	var focused := get_viewport().gui_get_focus_owner()
	if focused in _brush_targets:
		call_deferred("_snap_toothbrush_to_control", focused)
	if _enter_key_hint.visible:
		call_deferred("_position_enter_key_hint")


func _update_character_look() -> void:
	if not is_instance_valid(_character_visuals) or not is_instance_valid(_character_preview_container):
		return
	if _overlay_backdrop.visible:
		_character_visuals.look_forward()
		return

	var rect := _character_preview_container.get_global_rect()
	var center := rect.get_center()
	var mouse_pos := get_viewport().get_mouse_position()
	var offset := (mouse_pos - center) / maxf(get_viewport_rect().size.x * 0.35, 1.0)
	var look_point := Vector3(
		clampf(offset.x, -1.2, 1.2) * 2.2,
		1.26 - clampf(offset.y, -1.0, 1.0) * 1.1,
		3.2
	)
	_character_visuals.look_at_world_point(look_point)


func _on_name_changed(_new_text: String) -> void:
	_save_profile()


func _on_family_selected(_index: int) -> void:
	_save_profile()
	_play_ui_sfx(sfx_select)


func _on_play_pressed() -> void:
	if profile.use_real_photos and not profile.get_play_appearance(AppearanceEditor.POOL):
		_open_appearance_editor()
		return
	_save_profile()
	_play_ui_sfx(sfx_confirm)
	get_tree().change_scene_to_file(WORLD_SCENE_PATH)


func _on_briefing_pressed() -> void:
	_play_ui_sfx(sfx_click)
	_open_briefing_overlay(_briefing_button)


func _on_leaderboard_pressed() -> void:
	_play_ui_sfx(sfx_click)
	_open_leaderboard_overlay(_leaderboard_button)


func _on_skills_pressed() -> void:
	_play_ui_sfx(sfx_click)
	_open_skills_overlay(_skills_button)


func _on_settings_pressed() -> void:
	_play_ui_sfx(sfx_click)
	_open_settings_overlay(_settings_button)


func _on_customize_pressed() -> void:
	_play_ui_sfx(sfx_click)
	_open_appearance_editor()


func _on_quit_pressed() -> void:
	if OS.has_feature("web") or _is_quitting:
		return
	_is_quitting = true
	_save_profile()
	_play_ui_sfx(sfx_cancel)
	await get_tree().create_timer(0.12).timeout
	get_tree().quit()


func _open_briefing_overlay(return_focus: Control) -> void:
	_return_focus_control = return_focus
	_settings_panel.visible = false
	_skills_panel.visible = false
	_leaderboard_panel.visible = false
	_briefing_panel.visible = true
	_overlay_backdrop.visible = true
	_briefing_panel.open_panel("Zavřít")


func _open_settings_overlay(return_focus: Control) -> void:
	_return_focus_control = return_focus
	_briefing_panel.visible = false
	_skills_panel.visible = false
	_leaderboard_panel.visible = false
	_settings_panel.visible = true
	_overlay_backdrop.visible = true
	_settings_panel.open_panel("Zavřít")


func _open_skills_overlay(return_focus: Control) -> void:
	_return_focus_control = return_focus
	_briefing_panel.visible = false
	_settings_panel.visible = false
	_leaderboard_panel.visible = false
	_skills_panel.visible = true
	_overlay_backdrop.visible = true
	_skills_panel.open_panel("Zavřít")


func _open_leaderboard_overlay(return_focus: Control) -> void:
	_return_focus_control = return_focus
	_briefing_panel.visible = false
	_settings_panel.visible = false
	_skills_panel.visible = false
	_leaderboard_panel.visible = true
	_overlay_backdrop.visible = true
	_leaderboard_panel.open_panel(LeaderboardPanel.Tab.PLAYERS, "Zavřít")


func _close_overlay() -> void:
	_play_ui_sfx(sfx_cancel)
	_overlay_backdrop.visible = false
	_briefing_panel.visible = false
	_settings_panel.visible = false
	_skills_panel.visible = false
	_leaderboard_panel.visible = false
	_sync_real_photos_visibility()
	_sfx_ready = false
	if is_instance_valid(_return_focus_control):
		_return_focus_control.grab_focus()
	else:
		_play_button.grab_focus()
	call_deferred("_enable_ui_sfx")


func _on_menu_skill_earned(skill: SkillData, _is_first_unlock: bool) -> void:
	if _skill_toast:
		_skill_toast.show_skill(skill)
	if _skills_panel and _skills_panel.visible:
		_skills_panel.refresh_skills()


func _on_overlay_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_overlay()


func _sync_real_photos_visibility() -> void:
	var unlocked := GameProgress.is_real_photos_unlocked()
	if is_instance_valid(_photos_row):
		_photos_row.visible = unlocked
	if not unlocked and profile and profile.use_real_photos:
		profile.use_real_photos = false
		_real_photos_toggle.set_pressed_no_signal(false)
		profile.save_to_disk()
		_refresh_preview()
	if is_instance_valid(_family_option) and is_instance_valid(_customize_button):
		if unlocked:
			_family_option.focus_neighbor_bottom = _family_option.get_path_to(_real_photos_toggle)
			_customize_button.focus_neighbor_top = _customize_button.get_path_to(_real_photos_toggle)
		else:
			_family_option.focus_neighbor_bottom = _family_option.get_path_to(_customize_button)
			_customize_button.focus_neighbor_top = _customize_button.get_path_to(_family_option)


func _on_studio_logo_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_play_ui_sfx(sfx_logo_boop, -2.0, 0.08)
		_play_studio_logo_juice()
		if not GameProgress.is_real_photos_unlocked():
			_studio_logo_clicks += 1
			if _studio_logo_clicks >= REAL_PHOTOS_LOGO_CLICKS_REQUIRED:
				GameProgress.unlock_real_photos()
				_play_ui_sfx(sfx_confirm, 0.0, 0.02)
				_sync_real_photos_visibility()


func _play_studio_logo_juice() -> void:
	_studio_logo_button.pivot_offset = _studio_logo_button.size * 0.5
	if _logo_tween and _logo_tween.is_valid():
		_logo_tween.kill()
	_logo_tween = create_tween().set_parallel(true)
	_logo_tween.tween_property(_studio_logo_button, "scale", Vector2(1.18, 0.84), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_logo_tween.tween_property(_studio_logo_button, "rotation_degrees", randf_range(-8.0, 8.0), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_logo_tween.chain().set_parallel(true)
	_logo_tween.tween_property(_studio_logo_button, "scale", Vector2(0.94, 1.08), 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_logo_tween.tween_property(_studio_logo_button, "rotation_degrees", 0.0, 0.22).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	_logo_tween.chain().tween_property(_studio_logo_button, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
