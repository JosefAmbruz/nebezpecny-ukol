class_name LeaderboardPanel
extends PanelContainer

signal close_requested

enum Tab {
	PLAYERS = 0,
	FAMILIES = 1,
}

const KEYBOARD_SCROLL_STEP: int = 120
const ROW_DARK_BG := Color(0.08, 0.13, 0.16, 0.90)
const ROW_LIGHT_BG := Color(0.14, 0.21, 0.25, 0.90)
const ROW_HIGHLIGHT_BG := Color(0.20, 0.31, 0.22, 0.96)
const ROW_HIGHLIGHT_BORDER := Color(0.98, 0.82, 0.42, 0.95)
const DRAWER_BG := Color(0.05, 0.09, 0.12, 0.95)
const SUBROW_DARK_BG := Color(0.07, 0.11, 0.14, 0.85)
const SUBROW_LIGHT_BG := Color(0.11, 0.17, 0.21, 0.85)

@export_group("Audio (UI SFX)")
@export var sfx_hover: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/hover.wav")
@export var sfx_select: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/select.wav")

@onready var _players_tab_button: Button = %PlayersTabButton
@onready var _families_tab_button: Button = %FamiliesTabButton
@onready var _header_row: HBoxContainer = %HeaderRow
@onready var _scroll_container: ScrollContainer = %ScrollContainer
@onready var _rows_container: VBoxContainer = %RowsContainer
@onready var _close_button: Button = %CloseButton

var _active_tab: Tab = Tab.PLAYERS
var _expanded_family: String = ""
var _sfx_ready: bool = false
var _family_press_name: String = ""
var _family_press_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	_players_tab_button.pressed.connect(_on_tab_pressed.bind(Tab.PLAYERS))
	_families_tab_button.pressed.connect(_on_tab_pressed.bind(Tab.FAMILIES))
	_close_button.pressed.connect(_on_close_pressed)

	for btn: Button in [_players_tab_button, _families_tab_button, _close_button]:
		btn.focus_entered.connect(_play_hover_sfx)
		btn.mouse_entered.connect(_on_button_hovered.bind(btn))

	_refresh_view()


func open_panel(initial_tab: Tab = Tab.PLAYERS, close_button_text: String = "Zavřít") -> void:
	_sfx_ready = false
	_active_tab = initial_tab
	_expanded_family = ""
	_close_button.text = close_button_text
	_refresh_view()
	if _scroll_container:
		_scroll_container.scroll_vertical = 0
	_close_button.grab_focus()
	call_deferred("_enable_sfx")


func switch_tab(tab: Tab) -> void:
	if _active_tab == tab:
		return
	_active_tab = tab
	_expanded_family = ""
	_refresh_view()
	if _scroll_container:
		_scroll_container.scroll_vertical = 0


func scroll_by(delta_y: int) -> void:
	if not _scroll_container:
		return
	var vbar := _scroll_container.get_v_scroll_bar()
	var max_scroll := int(maxf(0.0, vbar.max_value - vbar.page)) if vbar else 0
	_scroll_container.scroll_vertical = clampi(_scroll_container.scroll_vertical + delta_y, 0, max_scroll)


func get_default_focus_control() -> Control:
	return _close_button


func toggle_family_expanded(family: String) -> void:
	_expanded_family = "" if _expanded_family == family else family
	_refresh_view()


func _refresh_view() -> void:
	if not _rows_container:
		return

	_players_tab_button.theme_type_variation = &"CyanButton" if _active_tab == Tab.PLAYERS else &""
	_families_tab_button.theme_type_variation = &"CyanButton" if _active_tab == Tab.FAMILIES else &""

	for child in _rows_container.get_children():
		_rows_container.remove_child(child)
		child.queue_free()

	_rebuild_header()

	if _active_tab == Tab.PLAYERS:
		_populate_players_table()
	else:
		_populate_families_table()


func _rebuild_header() -> void:
	if not _header_row:
		return
	for child in _header_row.get_children():
		_header_row.remove_child(child)
		child.queue_free()

	if _active_tab == Tab.PLAYERS:
		_header_row.add_child(_make_header_label("#", 72, HORIZONTAL_ALIGNMENT_CENTER))
		_header_row.add_child(_make_header_label("HRÁČ", 0, HORIZONTAL_ALIGNMENT_LEFT, true))
		_header_row.add_child(_make_header_label("RODINA", 220, HORIZONTAL_ALIGNMENT_LEFT))
		_header_row.add_child(_make_header_label("SKÓRE", 180, HORIZONTAL_ALIGNMENT_RIGHT))
	else:
		_header_row.add_child(_make_header_label("#", 72, HORIZONTAL_ALIGNMENT_CENTER))
		_header_row.add_child(_make_header_label("RODINA", 0, HORIZONTAL_ALIGNMENT_LEFT, true))
		_header_row.add_child(_make_header_label("HRÁČI", 180, HORIZONTAL_ALIGNMENT_CENTER))
		_header_row.add_child(_make_header_label("BODY VLIVU", 180, HORIZONTAL_ALIGNMENT_RIGHT))


func _populate_players_table() -> void:
	var rows := GameProgress.get_sorted_player_leaderboard()
	if rows.is_empty():
		var empty := Label.new()
		empty.name = "EmptyLabel"
		empty.text = "Zatím nikdo nepřežil do 19:00."
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.add_theme_font_size_override(&"font_size", 22)
		empty.add_theme_color_override(&"font_color", Color(0.72, 0.78, 0.82, 1.0))
		empty.custom_minimum_size = Vector2(0, 120)
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_rows_container.add_child(empty)
		return

	for i in range(rows.size()):
		var entry := rows[i]
		var panel := _make_row_panel(i % 2 == 0, false)
		panel.name = "PlayerRow_%d" % i

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override(&"separation", 12)
		panel.add_child(hbox)

		hbox.add_child(_make_cell_label("%d." % (i + 1), 72, HORIZONTAL_ALIGNMENT_CENTER, false, Color(0.98, 0.82, 0.42, 1.0) if i < 3 else Color(0.84, 0.88, 0.90, 1.0)))
		hbox.add_child(_make_cell_label(str(entry.get("player_name", PlayerProfile.DEFAULT_NAME)), 0, HORIZONTAL_ALIGNMENT_LEFT, true, Color(0.96, 0.98, 1.0, 1.0)))
		hbox.add_child(_make_cell_label(str(entry.get("family", "")), 220, HORIZONTAL_ALIGNMENT_LEFT, false, Color(0.74, 0.86, 0.90, 1.0)))
		hbox.add_child(_make_cell_label("%d A$" % int(entry.get("score", 0)), 180, HORIZONTAL_ALIGNMENT_RIGHT, false, Color(0.42, 0.95, 0.56, 1.0)))

		_rows_container.add_child(panel)


func _populate_families_table() -> void:
	var families := GameProgress.get_sorted_family_rankings()
	for i in range(families.size()):
		var entry := families[i]
		var fam_name := str(entry["family"])
		var bv := int(entry["bv"])
		var members := GameProgress.get_family_members(fam_name)
		var is_expanded := _expanded_family == fam_name

		var panel := _make_row_panel(i % 2 == 0, is_expanded)
		panel.name = "FamilyRow_%s" % fam_name
		panel.mouse_filter = Control.MOUSE_FILTER_STOP
		panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		panel.gui_input.connect(_on_family_row_gui_input.bind(fam_name))

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override(&"separation", 12)
		panel.add_child(hbox)

		var rank_color := Color(0.98, 0.82, 0.42, 1.0) if i < 3 else Color(0.84, 0.88, 0.90, 1.0)
		hbox.add_child(_make_cell_label("%d." % (i + 1), 72, HORIZONTAL_ALIGNMENT_CENTER, false, rank_color))

		var chevron := "v " if is_expanded else "> "
		hbox.add_child(_make_cell_label(chevron + fam_name, 0, HORIZONTAL_ALIGNMENT_LEFT, true, Color(0.96, 0.98, 1.0, 1.0)))

		var member_count_text := _format_player_count(members.size())
		hbox.add_child(_make_cell_label(member_count_text, 180, HORIZONTAL_ALIGNMENT_CENTER, false, Color(0.74, 0.84, 0.88, 1.0)))
		hbox.add_child(_make_cell_label("%d BV" % bv, 180, HORIZONTAL_ALIGNMENT_RIGHT, false, Color(0.98, 0.84, 0.42, 1.0)))

		_rows_container.add_child(panel)

		if is_expanded:
			_rows_container.add_child(_make_family_drawer(fam_name, members))


func _make_family_drawer(fam_name: String, members: Array[Dictionary]) -> PanelContainer:
	var drawer := PanelContainer.new()
	drawer.name = "FamilyDrawer_%s" % fam_name
	var style := StyleBoxFlat.new()
	style.bg_color = DRAWER_BG
	style.border_width_left = 4
	style.border_color = Color(0.58, 0.92, 1.0, 0.75)
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 28
	style.content_margin_right = 20
	style.content_margin_top = 10
	style.content_margin_bottom = 12
	drawer.add_theme_stylebox_override(&"panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	drawer.add_child(vbox)

	if members.is_empty():
		var empty := Label.new()
		empty.name = "NoMembersLabel"
		empty.text = "Za tuto rodinu zatím nikdo nepřežil do 19:00."
		empty.add_theme_font_size_override(&"font_size", 18)
		empty.add_theme_color_override(&"font_color", Color(0.68, 0.74, 0.78, 1.0))
		vbox.add_child(empty)
		return drawer

	for j in range(members.size()):
		var m := members[j]
		var sub := PanelContainer.new()
		var sub_style := StyleBoxFlat.new()
		sub_style.bg_color = SUBROW_DARK_BG if j % 2 == 0 else SUBROW_LIGHT_BG
		sub_style.corner_radius_top_left = 4
		sub_style.corner_radius_top_right = 4
		sub_style.corner_radius_bottom_left = 4
		sub_style.corner_radius_bottom_right = 4
		sub_style.content_margin_left = 14
		sub_style.content_margin_right = 14
		sub_style.content_margin_top = 6
		sub_style.content_margin_bottom = 6
		sub.add_theme_stylebox_override(&"panel", sub_style)

		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 12)
		sub.add_child(row)

		row.add_child(_make_cell_label(str(m["player_name"]), 0, HORIZONTAL_ALIGNMENT_LEFT, true, Color(0.92, 0.96, 0.98, 1.0), 19))
		row.add_child(_make_cell_label("Nejlepší: %d A$" % int(m["best_score"]), 220, HORIZONTAL_ALIGNMENT_RIGHT, false, Color(0.72, 0.86, 0.78, 1.0), 18))
		row.add_child(_make_cell_label("+%d BV" % int(m["total_bv"]), 120, HORIZONTAL_ALIGNMENT_RIGHT, false, Color(0.98, 0.84, 0.42, 1.0), 19))
		vbox.add_child(sub)

	return drawer


static func create_zebra_row_style(is_dark: bool, highlighted: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = ROW_HIGHLIGHT_BG if highlighted else (ROW_DARK_BG if is_dark else ROW_LIGHT_BG)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	if highlighted:
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 2
		style.border_color = ROW_HIGHLIGHT_BORDER
	return style


func _make_row_panel(is_dark: bool, highlighted: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", create_zebra_row_style(is_dark, highlighted))
	return panel


func _make_header_label(text: String, min_width: int, align: HorizontalAlignment, expand: bool = false) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	if min_width > 0:
		lbl.custom_minimum_size = Vector2(min_width, 0)
	if expand:
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override(&"font_size", 17)
	lbl.add_theme_color_override(&"font_color", Color(0.58, 0.92, 1.0, 1.0))
	return lbl


func _make_cell_label(text: String, min_width: int, align: HorizontalAlignment, expand: bool, color: Color, font_size: int = 21) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if min_width > 0:
		lbl.custom_minimum_size = Vector2(min_width, 0)
	if expand:
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.add_theme_font_size_override(&"font_size", font_size)
	lbl.add_theme_color_override(&"font_color", color)
	return lbl


func _format_player_count(count: int) -> String:
	if count == 0:
		return "—"
	if count == 1:
		return "1 hráč"
	if count <= 4:
		return "%d hráči" % count
	return "%d hráčů" % count


func _on_family_row_gui_input(event: InputEvent, fam_name: String) -> void:
	var touch_mode := PlatformInput.is_touch_controls_active()
	if not touch_mode:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_activate_family_row(fam_name)
		return

	# Na mobilu rozbalit rodinu až při puštění prstu bez táhnutí (aby šlo plynule scrollovat)
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		_handle_touch_family_row(fam_name, touch.position, touch.pressed)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device != InputEvent.DEVICE_ID_EMULATION and mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_touch_family_row(fam_name, mb.position, mb.pressed)


func _handle_touch_family_row(fam_name: String, pos: Vector2, pressed: bool) -> void:
	if pressed:
		_family_press_name = fam_name
		_family_press_pos = pos
		return
	if _family_press_name != fam_name:
		return
	_family_press_name = ""
	if pos.distance_to(_family_press_pos) >= TouchScrollContainer.DRAG_THRESHOLD:
		return
	if _scroll_container is TouchScrollContainer and (_scroll_container as TouchScrollContainer).was_recently_dragged():
		return
	_activate_family_row(fam_name)


func _activate_family_row(fam_name: String) -> void:
	if sfx_select and get_node_or_null("/root/AudioManager"):
		AudioManager.play_sfx(sfx_select, -2.0, 0.04)
	toggle_family_expanded(fam_name)


func _on_tab_pressed(tab: Tab) -> void:
	if _active_tab != tab:
		if sfx_select and get_node_or_null("/root/AudioManager"):
			AudioManager.play_sfx(sfx_select, -2.0, 0.04)
		switch_tab(tab)


func _on_close_pressed() -> void:
	close_requested.emit()


func _on_button_hovered(btn: Button) -> void:
	if is_visible_in_tree():
		btn.grab_focus()


func _enable_sfx() -> void:
	_sfx_ready = true


func _play_hover_sfx() -> void:
	if _sfx_ready and sfx_hover and get_node_or_null("/root/AudioManager"):
		AudioManager.play_sfx(sfx_hover, -4.0, 0.05)
