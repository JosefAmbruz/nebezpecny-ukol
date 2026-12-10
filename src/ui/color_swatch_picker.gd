@tool
class_name ColorSwatchPicker
extends Button

## Znovupoužitelný GUI prvek pro výběr barvy z palety v popup mřížce.
## Po kliknutí na tlačítko otevře PopupPanel s mřížkou barevných čtverečků
## a po výběru emituje `color_selected(color)`.

signal color_selected(color: Color)
signal popup_opened
signal popup_closed

const SELECTED_BORDER_COLOR := Color(0.58, 0.92, 1.0, 1.0)
const HOVER_BORDER_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const DEFAULT_BORDER_COLOR := Color(0.08, 0.10, 0.14, 0.92)
const ASSASSIN_BRNO_LOGO: Texture2D = preload("res://assets/misc/logo_assassin_brno.png")

@export var colors: Array[Color] = [
	Color(1.00, 1.00, 1.00, 1.0),
	Color(0.85, 0.24, 0.24, 1.0),
	Color(0.54, 0.16, 0.24, 1.0),
	Color(0.92, 0.52, 0.20, 1.0),
	Color(0.94, 0.80, 0.26, 1.0),
	Color(0.28, 0.66, 0.34, 1.0),
	Color(0.18, 0.64, 0.64, 1.0),
	Color(0.26, 0.52, 0.86, 1.0),
	Color(0.20, 0.28, 0.50, 1.0),
	Color(0.56, 0.34, 0.74, 1.0),
	Color(0.88, 0.48, 0.66, 1.0),
	Color(0.56, 0.58, 0.62, 1.0),
]:
	set(value):
		colors = value
		if is_node_ready():
			_rebuild_swatches()

@export var selected_color: Color = Color.WHITE:
	set(value):
		selected_color = value
		if is_node_ready():
			_update_preview()
			_update_swatch_highlights()

@export_range(1, 16) var columns: int = 6:
	set(value):
		columns = maxi(1, value)
		if is_node_ready() and _swatch_grid:
			_swatch_grid.columns = columns

@export var swatch_size: Vector2 = Vector2(44.0, 44.0):
	set(value):
		swatch_size = value
		if is_node_ready():
			_rebuild_swatches()

@export_range(0, 24) var swatch_corner_radius: int = 6:
	set(value):
		swatch_corner_radius = maxi(0, value)
		if is_node_ready():
			_update_preview()
			_rebuild_swatches()

@export var close_on_select: bool = true
@export var popup_gap: float = 8.0

@onready var _color_preview: Panel = %ColorPreview
@onready var _popup: PopupPanel = %SwatchPopup
@onready var _swatch_grid: GridContainer = %SwatchGrid

var _preview_style: StyleBoxFlat
var _swatch_buttons: Array[Button] = []


func _ready() -> void:
	_setup_preview_style()
	if _swatch_grid:
		_swatch_grid.columns = columns
	_update_preview()
	_rebuild_swatches()
	if Engine.is_editor_hint():
		return
	pressed.connect(_on_trigger_pressed)
	if _popup:
		_popup.popup_hide.connect(_on_popup_hidden)


func set_selected_color(color: Color, emit_signal_if_changed: bool = false) -> void:
	var changed := not selected_color.is_equal_approx(color)
	selected_color = color
	if emit_signal_if_changed and changed:
		color_selected.emit(selected_color)


func is_popup_open() -> bool:
	return _popup != null and _popup.visible


func open_popup() -> void:
	if Engine.is_editor_hint() or colors.is_empty() or not _popup:
		return
	_rebuild_swatches()
	_popup.reset_size()
	var popup_size := Vector2(_popup.get_contents_minimum_size())
	var btn_rect := get_global_rect()
	var vp_rect := get_viewport_rect()

	var pos_x := btn_rect.position.x + (btn_rect.size.x - popup_size.x) * 0.5
	var pos_y := btn_rect.end.y + popup_gap
	if pos_y + popup_size.y > vp_rect.end.y - 8.0:
		pos_y = btn_rect.position.y - popup_size.y - popup_gap
	pos_x = clampf(pos_x, vp_rect.position.x + 8.0, maxf(vp_rect.position.x + 8.0, vp_rect.end.x - popup_size.x - 8.0))
	pos_y = clampf(pos_y, vp_rect.position.y + 8.0, maxf(vp_rect.position.y + 8.0, vp_rect.end.y - popup_size.y - 8.0))

	_popup.popup(Rect2i(
		Vector2i(roundi(pos_x), roundi(pos_y)),
		Vector2i(ceili(popup_size.x), ceili(popup_size.y))
	))
	popup_opened.emit()
	_focus_selected_swatch.call_deferred()


func close_popup() -> void:
	if _popup and _popup.visible:
		_popup.hide()


func _on_trigger_pressed() -> void:
	if is_popup_open():
		close_popup()
	else:
		open_popup()


func _on_popup_hidden() -> void:
	popup_closed.emit()
	if is_visible_in_tree():
		grab_focus()


func _on_swatch_pressed(color: Color) -> void:
	selected_color = color
	color_selected.emit(color)
	if close_on_select:
		close_popup()


func _setup_preview_style() -> void:
	if not _color_preview:
		return
	var existing := _color_preview.get_theme_stylebox(&"panel")
	if existing is StyleBoxFlat:
		_preview_style = existing.duplicate() as StyleBoxFlat
	else:
		_preview_style = StyleBoxFlat.new()
		_preview_style.set_border_width_all(2)
		_preview_style.border_color = DEFAULT_BORDER_COLOR
	_color_preview.add_theme_stylebox_override(&"panel", _preview_style)


func _update_preview() -> void:
	if not _preview_style:
		_setup_preview_style()
	if not _preview_style:
		return
	_preview_style.bg_color = selected_color
	_preview_style.set_corner_radius_all(swatch_corner_radius)
	if _color_preview:
		_sync_logo_badge(_color_preview, CharacterAppearance.is_assassin_brno_shirt(selected_color))


func _rebuild_swatches() -> void:
	if not _swatch_grid:
		return
	for child in _swatch_grid.get_children():
		child.queue_free()
	_swatch_buttons.clear()
	_swatch_grid.columns = columns

	for color in colors:
		var btn := Button.new()
		btn.custom_minimum_size = swatch_size
		btn.focus_mode = Control.FOCUS_ALL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.set_meta(&"swatch_color", color)
		_apply_swatch_styles(btn, color, color.is_equal_approx(selected_color))
		if CharacterAppearance.is_assassin_brno_shirt(color):
			_sync_logo_badge(btn, true)
		if not Engine.is_editor_hint():
			btn.pressed.connect(_on_swatch_pressed.bind(color))
		_swatch_grid.add_child(btn)
		_swatch_buttons.append(btn)


func _sync_logo_badge(host: Control, show_badge: bool) -> void:
	var badge := host.get_node_or_null("AssassinLogoBadge") as TextureRect
	if show_badge:
		if not badge:
			badge = TextureRect.new()
			badge.name = "AssassinLogoBadge"
			badge.texture = ASSASSIN_BRNO_LOGO
			badge.set_anchors_preset(Control.PRESET_FULL_RECT)
			badge.offset_left = 4.0
			badge.offset_top = 4.0
			badge.offset_right = -4.0
			badge.offset_bottom = -4.0
			badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			host.add_child(badge)
		badge.visible = true
	elif badge:
		badge.visible = false


func _update_swatch_highlights() -> void:
	for btn in _swatch_buttons:
		if not is_instance_valid(btn):
			continue
		var color: Color = btn.get_meta(&"swatch_color", Color.WHITE)
		_apply_swatch_styles(btn, color, color.is_equal_approx(selected_color))


func _apply_swatch_styles(btn: Button, color: Color, is_selected: bool) -> void:
	var normal := _make_swatch_style(
		color,
		SELECTED_BORDER_COLOR if is_selected else DEFAULT_BORDER_COLOR,
		4 if is_selected else 2
	)
	var hover := _make_swatch_style(color, HOVER_BORDER_COLOR, 4)
	var pressed := _make_swatch_style(color.darkened(0.12), HOVER_BORDER_COLOR, 4)
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", hover)
	btn.add_theme_stylebox_override(&"focus", hover)
	btn.add_theme_stylebox_override(&"pressed", pressed)
	btn.add_theme_stylebox_override(&"hover_pressed", pressed)


func _make_swatch_style(bg_color: Color, border_color: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(swatch_corner_radius)
	return style


func _focus_selected_swatch() -> void:
	if not is_popup_open() or _swatch_buttons.is_empty():
		return
	for btn in _swatch_buttons:
		if is_instance_valid(btn):
			var color: Color = btn.get_meta(&"swatch_color", Color.WHITE)
			if color.is_equal_approx(selected_color):
				btn.grab_focus()
				return
	if is_instance_valid(_swatch_buttons[0]):
		_swatch_buttons[0].grab_focus()
