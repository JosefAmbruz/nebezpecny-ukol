class_name AssassinListUI
extends CanvasLayer

signal list_visibility_changed(is_open: bool)

const ENTRY_SCENE: PackedScene = preload("res://src/ui/assassin_list_entry.tscn")
const EXEMPLARY_MIN_KILLS: int = 2

@export var slide_open_duration: float = 0.35
@export var slide_close_duration: float = 0.25
@export var peek_y_offset: float = 768.0

@onready var _phone_root: Control = %PhoneRoot
@onready var _clock_label: Label = %PhoneClockLabel
@onready var _tab_bar: Control = %TabBar
@onready var _employees_tab_button: Button = %EmployeesTabButton
@onready var _dons_tab_button: Button = %DonsTabButton
@onready var _sections_container: Control = %SectionsContainer
@onready var _exemplary_header: Label = %ExemplaryHeader
@onready var _exemplary_container: Container = %ExemplaryContainer
@onready var _entries_container: Container = %EntriesContainer
@onready var _dons_section: Control = %DonsSection
@onready var _dons_container: Container = %DonsContainer
@onready var _count_label: Label = %CountLabel
@onready var _tab_prompt: Control = %TabPrompt
@onready var _tab_prompt_label: Label = %TabPromptLabel

var _entries_by_id: Dictionary = {}
var _assassins: Array[CharacterData] = []
var _bounty_target_id: StringName = &""
var _dons_tab_enabled: bool = false
var _showing_dons_tab: bool = false
var _input_locked: bool = false
var _is_open: bool = false
var _open_offset_top: float = 0.0
var _open_offset_bottom: float = 0.0
var _slide_tween: Tween = null


func _ready() -> void:
	_open_offset_top = _phone_root.offset_top
	_open_offset_bottom = _phone_root.offset_bottom
	_set_phone_y_shift(peek_y_offset)
	_phone_root.visible = true
	_setup_touch_toggle()
	if _employees_tab_button:
		_employees_tab_button.pressed.connect(_select_tab.bind(false))
	if _dons_tab_button:
		_dons_tab_button.pressed.connect(_select_tab.bind(true))
	_update_prompt_text()
	_sync_touch_prompt_visuals(PlatformInput.is_touch_controls_active())
	PlatformInput.touch_controls_changed.connect(_sync_touch_prompt_visuals)
	set_clock_progress(0.0)
	_update_count()


func _exit_tree() -> void:
	if PlatformInput.touch_controls_changed.is_connected(_sync_touch_prompt_visuals):
		PlatformInput.touch_controls_changed.disconnect(_sync_touch_prompt_visuals)


func _setup_touch_toggle() -> void:
	if is_instance_valid(_tab_prompt):
		_tab_prompt.mouse_filter = Control.MOUSE_FILTER_STOP
		_tab_prompt.gui_input.connect(_on_phone_toggle_gui_input)
	if is_instance_valid(_phone_root):
		_phone_root.gui_input.connect(_on_phone_root_gui_input)


func _sync_touch_prompt_visuals(touch_enabled: bool) -> void:
	if not is_instance_valid(_tab_prompt):
		return
	# Na mobilech skrýt celý prompt "^ Telefon" (telefon se otevírá kliknutím přímo na model)
	_tab_prompt.visible = not _input_locked and not touch_enabled


func _input(event: InputEvent) -> void:
	if _input_locked or not visible or get_tree().paused:
		return
	if event.is_action_pressed(&"toggle_assassin_list"):
		toggle_list()
		get_viewport().set_input_as_handled()
		return
	if _is_open and _dons_tab_enabled and _tab_bar and _tab_bar.visible:
		if event.is_action_pressed(&"move_left") or event.is_action_pressed(&"ui_left"):
			_select_tab(false)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed(&"move_right") or event.is_action_pressed(&"ui_right"):
			_select_tab(true)
			get_viewport().set_input_as_handled()
			return
	if not PlatformInput.is_touch_controls_active():
		return
	if not _is_tap_or_left_click(event):
		return

	var pos := _get_event_position(event)
	var inside_phone := is_instance_valid(_phone_root) and _phone_root.get_global_rect().has_point(pos)
	if not _is_open and inside_phone:
		_set_open(true, false)
		get_viewport().set_input_as_handled()
	elif _is_open and not inside_phone:
		_set_open(false, false)
		get_viewport().set_input_as_handled()


func _get_event_position(event: InputEvent) -> Vector2:
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).position
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).position
	return Vector2.ZERO


func _on_phone_toggle_gui_input(event: InputEvent) -> void:
	if _input_locked or PlatformInput.is_touch_controls_active():
		return
	if _is_tap_or_left_click(event):
		toggle_list()
		get_viewport().set_input_as_handled()


func _on_phone_root_gui_input(event: InputEvent) -> void:
	if _input_locked or _is_open or PlatformInput.is_touch_controls_active():
		return
	if _is_tap_or_left_click(event):
		toggle_list()
		get_viewport().set_input_as_handled()


func _is_tap_or_left_click(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.device != InputEvent.DEVICE_ID_EMULATION and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	return false


func set_clock_progress(progress: float) -> void:
	if not _clock_label:
		return
	var clamped := clampf(progress, 0.0, 1.0)
	var total_minutes := int(floor(clamped * 60.0))
	var hours := 18 + int(total_minutes / 60)
	var minutes := total_minutes % 60
	_clock_label.text = "%02d:%02d" % [hours, minutes]


func set_input_locked(locked: bool) -> void:
	_input_locked = locked
	if _tab_prompt:
		_tab_prompt.visible = not locked and not PlatformInput.is_touch_controls_active()
	if locked and _is_open:
		_set_open(false, true)


func _unhandled_input(_event: InputEvent) -> void:
	pass


func toggle_list() -> void:
	_set_open(not _is_open, false)


func _set_open(open: bool, instant: bool) -> void:
	if _is_open == open and not instant:
		return
	_is_open = open
	_update_prompt_text()
	list_visibility_changed.emit(open)

	if _slide_tween and _slide_tween.is_valid():
		_slide_tween.kill()

	var target_shift := 0.0 if open else peek_y_offset
	if instant:
		_set_phone_y_shift(target_shift)
		return

	var current_shift := _phone_root.offset_top - _open_offset_top

	_slide_tween = create_tween()
	_slide_tween.set_trans(Tween.TRANS_CUBIC)
	_slide_tween.set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)
	_slide_tween.tween_method(
		_set_phone_y_shift,
		current_shift,
		target_shift,
		slide_open_duration if open else slide_close_duration
	)


func _update_prompt_text() -> void:
	if not _tab_prompt_label:
		return
	_tab_prompt_label.text = "v Zavřít" if _is_open else "^ Telefon"


func _set_phone_y_shift(shift_y: float) -> void:
	_phone_root.offset_top = _open_offset_top + shift_y
	_phone_root.offset_bottom = _open_offset_bottom + shift_y


func set_assassins(assassins: Array[CharacterData]) -> void:
	_assassins = assassins
	_entries_by_id.clear()

	if _exemplary_container:
		for child in _exemplary_container.get_children():
			child.queue_free()
	for child in _entries_container.get_children():
		child.queue_free()

	for data in assassins:
		var entry := ENTRY_SCENE.instantiate() as AssassinListEntry
		_entries_container.add_child(entry)
		entry.setup(data)
		_entries_by_id[data.id] = entry

	refresh_list()
	_update_count()


func set_dons(dons: Array[CharacterData], enabled: bool) -> void:
	if _dons_container:
		for child in _dons_container.get_children():
			child.queue_free()
	_dons_tab_enabled = enabled and not dons.is_empty()
	if _tab_bar:
		_tab_bar.visible = _dons_tab_enabled
	if _dons_tab_enabled and _dons_container:
		for data in dons:
			var entry := ENTRY_SCENE.instantiate() as AssassinListEntry
			_dons_container.add_child(entry)
			entry.setup(data)
	_select_tab(false)


func set_bounty_target(character_id: StringName) -> void:
	if _bounty_target_id != &"":
		var prev := _entries_by_id.get(_bounty_target_id) as AssassinListEntry
		if prev:
			prev.set_bounty_highlighted(false)
	_bounty_target_id = character_id
	if _bounty_target_id != &"":
		var next_entry := _entries_by_id.get(_bounty_target_id) as AssassinListEntry
		if next_entry:
			next_entry.set_bounty_highlighted(true)


func _select_tab(show_dons: bool) -> void:
	if not _dons_tab_enabled:
		show_dons = false
	_showing_dons_tab = show_dons
	if _employees_tab_button:
		_employees_tab_button.button_pressed = not show_dons
	if _dons_tab_button:
		_dons_tab_button.button_pressed = show_dons
	if _sections_container:
		_sections_container.visible = not show_dons
	if _dons_section:
		_dons_section.visible = show_dons


func mark_assassin_dead(character_id: StringName) -> void:
	for data in _assassins:
		if data.id == character_id:
			data.is_alive = false
			break

	var entry := _entries_by_id.get(character_id) as AssassinListEntry
	if entry:
		entry.set_alive(false)

	refresh_list()
	_update_count()


func refresh_list() -> void:
	var exemplary: Array[CharacterData] = []
	var others: Array[CharacterData] = []
	for data in _assassins:
		if not data:
			continue
		if data.is_alive and data.kill_count >= EXEMPLARY_MIN_KILLS:
			exemplary.append(data)
		else:
			others.append(data)

	exemplary.sort_custom(func(a: CharacterData, b: CharacterData) -> bool:
		if a.kill_count != b.kill_count:
			return a.kill_count > b.kill_count
		return _normalize_sort_key(a.display_name) < _normalize_sort_key(b.display_name)
	)
	others.sort_custom(func(a: CharacterData, b: CharacterData) -> bool:
		return _normalize_sort_key(a.display_name) < _normalize_sort_key(b.display_name)
	)

	var show_exemplary := not exemplary.is_empty()
	if _exemplary_header:
		_exemplary_header.visible = show_exemplary
	if _exemplary_container:
		_exemplary_container.visible = show_exemplary
		_place_entries_in_container(exemplary, _exemplary_container)
	_place_entries_in_container(others, _entries_container)


func _place_entries_in_container(list: Array[CharacterData], target_container: Container) -> void:
	if not target_container:
		return
	for idx in range(list.size()):
		var entry := _entries_by_id.get(list[idx].id) as AssassinListEntry
		if not is_instance_valid(entry):
			continue
		if entry.get_parent() != target_container:
			if entry.get_parent():
				entry.get_parent().remove_child(entry)
			target_container.add_child(entry)
		target_container.move_child(entry, idx)


static func _normalize_sort_key(text: String) -> String:
	var lower := text.to_lower()
	const MAP := {
		"á": "a", "č": "c", "ď": "d", "é": "e", "ě": "e",
		"í": "i", "ň": "n", "ó": "o", "ř": "r", "š": "s",
		"ť": "t", "ú": "u", "ů": "u", "ý": "y", "ž": "z",
	}
	for k in MAP:
		lower = lower.replace(k, MAP[k])
	return lower


func _update_count() -> void:
	if not _count_label:
		return
	var alive_count := 0
	for data in _assassins:
		if data.is_alive:
			alive_count += 1
	_count_label.text = "%d naživu" % alive_count
