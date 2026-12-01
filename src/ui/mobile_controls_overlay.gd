class_name MobileControlsOverlay
extends CanvasLayer

const MENU_THEME: Theme = preload("res://src/ui/menu_theme.tres")
const PAUSE_BUTTON_SIZE: Vector2 = Vector2(96.0, 96.0)
const LEAN_BUTTON_SIZE: Vector2 = Vector2(248.0, 108.0)

var _player: Player = null
var _pause_menu: PauseMenu = null
var _assassin_list_ui: AssassinListUI = null

var _root: Control = null
var _btn_lean: PanelContainer = null
var _btn_lean_label: Label = null
var _btn_pause: Button = null

var _can_lean: bool = false
var _is_leaning: bool = false
var _is_list_open: bool = false
var _gameplay_blocked: bool = false
var _lean_pointers: Array[int] = []


func setup(player: Player, pause_menu: PauseMenu, assassin_list_ui: AssassinListUI) -> void:
	_player = player
	_pause_menu = pause_menu
	_assassin_list_ui = assassin_list_ui

	if is_instance_valid(_player):
		_player.safe_state_changed.connect(_on_player_safe_state_changed)
		_player.lean_state_changed.connect(_on_player_lean_state_changed)
		_can_lean = _player.can_lean_now()
		_is_leaning = _player.is_leaning()
	if is_instance_valid(_assassin_list_ui):
		_assassin_list_ui.list_visibility_changed.connect(_on_assassin_list_visibility_changed)
	_refresh_visibility()


func set_gameplay_blocked(blocked: bool) -> void:
	_gameplay_blocked = blocked
	if blocked:
		_release_lean()
	_refresh_visibility()


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_apply_safe_area_layout()
	_refresh_visibility()

	PlatformInput.touch_controls_changed.connect(_on_touch_controls_changed)
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_apply_safe_area_layout)


func _exit_tree() -> void:
	_release_lean()
	if PlatformInput.touch_controls_changed.is_connected(_on_touch_controls_changed):
		PlatformInput.touch_controls_changed.disconnect(_on_touch_controls_changed)


func _process(_delta: float) -> void:
	if not visible:
		return
	var paused := get_tree().paused
	if paused:
		_release_lean()
	if is_instance_valid(_btn_lean):
		_btn_lean.visible = not paused and not _is_list_open and not _gameplay_blocked and (_can_lean or _is_leaning)
	if is_instance_valid(_btn_pause):
		_btn_pause.visible = not paused and not _gameplay_blocked


func _input(event: InputEvent) -> void:
	if not visible or get_tree().paused or _gameplay_blocked or _is_list_open:
		return
	if not is_instance_valid(_btn_lean) or not _btn_lean.is_visible_in_tree():
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _btn_lean.get_global_rect().has_point(touch.position):
				_press_lean_pointer(touch.index)
				get_viewport().set_input_as_handled()
		else:
			_release_lean_pointer(touch.index)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _btn_lean.get_global_rect().has_point(mb.position):
				_press_lean_pointer(-1)
				get_viewport().set_input_as_handled()
		else:
			_release_lean_pointer(-1)


func _press_lean_pointer(pointer_id: int) -> void:
	if pointer_id not in _lean_pointers:
		_lean_pointers.append(pointer_id)
	if _lean_pointers.size() == 1:
		Input.action_press(&"lean")
	_update_lean_visual(true)


func _release_lean_pointer(pointer_id: int) -> void:
	if pointer_id in _lean_pointers:
		_lean_pointers.erase(pointer_id)
		if _lean_pointers.is_empty():
			Input.action_release(&"lean")
			_update_lean_visual(false)


func _release_lean() -> void:
	if not _lean_pointers.is_empty():
		_lean_pointers.clear()
		Input.action_release(&"lean")
	_update_lean_visual(false)


func _on_touch_controls_changed(_enabled: bool) -> void:
	if not PlatformInput.is_touch_controls_active():
		_release_lean()
	_apply_safe_area_layout()
	_refresh_visibility()


func _on_player_safe_state_changed(_is_safe: bool, can_lean: bool) -> void:
	_can_lean = can_lean
	_update_lean_label()


func _on_player_lean_state_changed(is_leaning: bool) -> void:
	_is_leaning = is_leaning
	_update_lean_label()


func _on_assassin_list_visibility_changed(is_open: bool) -> void:
	_is_list_open = is_open
	if is_open:
		_release_lean()


func _on_pause_pressed() -> void:
	_release_lean()
	if is_instance_valid(_pause_menu):
		_pause_menu.open_pause()


func _update_lean_label() -> void:
	if is_instance_valid(_btn_lean_label):
		_btn_lean_label.text = "Pustit" if _is_leaning else "Opřít se"


func _refresh_visibility() -> void:
	var should_show := PlatformInput.is_touch_controls_active() and not _gameplay_blocked
	visible = should_show
	if not should_show:
		_release_lean()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "MobileControlsRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = MENU_THEME
	add_child(_root)

	# Kontextové tlačítko Opřít se vpravo dole (nad vykukujícím telefonem)
	_btn_lean = _create_touch_pad_button("Opřít se", LEAN_BUTTON_SIZE, 32)
	_btn_lean.name = "LeanButton"
	_btn_lean.anchor_left = 1.0
	_btn_lean.anchor_top = 1.0
	_btn_lean.anchor_right = 1.0
	_btn_lean.anchor_bottom = 1.0
	_btn_lean_label = _btn_lean.get_node("Label") as Label
	_btn_lean.visible = false
	_root.add_child(_btn_lean)

	# Tlačítko Pauza vpravo nahoře (kartáčky se na mobilu posunou doleva)
	_btn_pause = Button.new()
	_btn_pause.name = "PauseTouchButton"
	_btn_pause.text = "||"
	_btn_pause.focus_mode = Control.FOCUS_NONE
	_btn_pause.theme_type_variation = &"CenteredButton"
	_btn_pause.anchor_left = 1.0
	_btn_pause.anchor_top = 0.0
	_btn_pause.anchor_right = 1.0
	_btn_pause.anchor_bottom = 0.0
	_btn_pause.custom_minimum_size = PAUSE_BUTTON_SIZE
	_btn_pause.size = PAUSE_BUTTON_SIZE
	_btn_pause.add_theme_font_size_override(&"font_size", 36)
	_btn_pause.pressed.connect(_on_pause_pressed)
	_root.add_child(_btn_pause)


func _create_touch_pad_button(caption: String, btn_size: Vector2, font_size: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = btn_size
	panel.size = btn_size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", _make_pad_style(false))

	var lbl := Label.new()
	lbl.name = "Label"
	lbl.text = caption
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override(&"font_size", font_size)
	lbl.add_theme_color_override(&"font_color", Color(0.94, 0.98, 1.0, 0.95))
	lbl.add_theme_constant_override(&"outline_size", 4)
	panel.add_child(lbl)
	return panel


func _make_pad_style(pressed: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.24, 0.72, 0.86, 0.62) if pressed else Color(0.08, 0.11, 0.15, 0.60)
	sb.border_color = Color(0.65, 0.96, 1.0, 0.95) if pressed else Color(0.55, 0.88, 0.98, 0.65)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(24)
	return sb


func _update_lean_visual(pressed: bool) -> void:
	if is_instance_valid(_btn_lean):
		_btn_lean.add_theme_stylebox_override(&"panel", _make_pad_style(pressed))


func _apply_safe_area_layout() -> void:
	var insets := PlatformInput.get_safe_area_insets(get_viewport())
	var pad_right := 24.0 + float(insets["right"])
	var pad_top := 20.0 + float(insets["top"])
	var pad_bottom := 32.0 + float(insets["bottom"])

	if is_instance_valid(_btn_lean):
		_btn_lean.offset_right = -pad_right
		_btn_lean.offset_left = -pad_right - LEAN_BUTTON_SIZE.x
		_btn_lean.offset_bottom = -pad_bottom - 200.0
		_btn_lean.offset_top = -pad_bottom - 200.0 - LEAN_BUTTON_SIZE.y

	if is_instance_valid(_btn_pause):
		_btn_pause.offset_right = -pad_right
		_btn_pause.offset_left = -pad_right - PAUSE_BUTTON_SIZE.x
		_btn_pause.offset_top = pad_top
		_btn_pause.offset_bottom = pad_top + PAUSE_BUTTON_SIZE.y
