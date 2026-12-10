class_name AppearanceEditor
extends PanelContainer

## Panel úpravy vzhledu hráče. Mění kopii vzhledu a hlásí změny pro živý náhled.
signal appearance_changed(appearance: CharacterAppearance)
signal closed

const POOL: AppearancePool = preload("res://src/characters/default_appearance_pool.tres")
const COLOR_SWATCH_PICKER_SCENE: PackedScene = preload("res://src/ui/color_swatch_picker.tscn")
const GRAYSCALE_SHADER: Shader = preload("res://src/shaders/grayscale_icon.gdshader")
const TOUCH_SCROLL_SCRIPT: Script = preload("res://src/ui/touch_scroll_container.gd")
const BOWLER_HAT_SCENE: PackedScene = preload("res://assets/hair/bowler_hat.tscn")
const ROWS: Array[Array] = [
	[&"gender", "Pohlaví", &"cycle"],
	[&"face", "Obličej", &"cycle"],
	[&"skin", "Kůže", &"color"],
	[&"hair", "Účes", &"cycle"],
	[&"hair_color", "Barva vlasů", &"color"],
	[&"clothing_color", "Oblečení", &"color"],
]

var appearance: CharacterAppearance
var _value_labels: Dictionary = {}
var _color_pickers: Dictionary = {} # key -> ColorSwatchPicker
var _row_controls: Dictionary = {} # key -> Array[Control]
var _photo_mode: bool = false
var _done_button: Button
var _photo_picker_box: VBoxContainer
var _players_tab_btn: Button
var _dons_tab_btn: Button
var _search_input: LineEdit
var _photo_scroll: ScrollContainer
var _players_grid: GridContainer
var _dons_grid: GridContainer
var _photo_cards: Dictionary = {} # photo_key (String) -> Button
var _photo_search_keys: Dictionary = {} # photo_key (String) -> normalized display_name
var _grayscale_material: ShaderMaterial
var _showing_dons_tab: bool = false


func _ready() -> void:
	visible = false
	_grayscale_material = ShaderMaterial.new()
	_grayscale_material.shader = GRAYSCALE_SHADER

	var content := VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 14)
	add_child(content)

	var title := Label.new()
	title.text = "Upravit vzhled"
	title.add_theme_font_size_override(&"font_size", 38)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	_build_photo_picker(content)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override(&"h_separation", 12)
	grid.add_theme_constant_override(&"v_separation", 10)
	content.add_child(grid)

	for row in ROWS:
		var key: StringName = row[0]
		var label := Label.new()
		label.text = row[1]
		label.add_theme_font_size_override(&"font_size", 24)
		grid.add_child(label)

		if row[2] == &"color":
			var left_spacer := Control.new()
			grid.add_child(left_spacer)

			var palette := _get_palette(key)
			var picker := COLOR_SWATCH_PICKER_SCENE.instantiate() as ColorSwatchPicker
			picker.custom_minimum_size = Vector2(150.0, 56.0)
			picker.colors = palette
			picker.columns = mini(6, maxi(1, palette.size()))
			picker.color_selected.connect(_on_color_selected.bind(key))
			grid.add_child(picker)
			_color_pickers[key] = picker

			var right_spacer := Control.new()
			grid.add_child(right_spacer)
			_row_controls[key] = [label, left_spacer, picker, right_spacer]
		else:
			var prev := _make_button("<", _step.bind(key, -1))
			grid.add_child(prev)

			var value := Label.new()
			value.custom_minimum_size = Vector2(150, 0)
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			value.add_theme_font_size_override(&"font_size", 24)
			grid.add_child(value)
			_value_labels[key] = value

			var next := _make_button(">", _step.bind(key, 1))
			grid.add_child(next)
			_row_controls[key] = [label, prev, value, next]

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override(&"separation", 16)
	content.add_child(actions)
	actions.add_child(_make_button("Náhodně", _randomize, 180))
	_done_button = _make_button("Hotovo", func() -> void: closed.emit(), 180)
	actions.add_child(_done_button)


## V režimu reálných fotek se vybírá z mřížky fotek (Hráči / Donové) + barva oblečení.
func open(current: CharacterAppearance, photo_mode: bool = false) -> void:
	_photo_mode = photo_mode
	if current:
		appearance = current.duplicate()
	elif photo_mode:
		appearance = RealPhotos.make_appearance(RealPhotos.list_people(POOL)[0], POOL)
	else:
		appearance = _random_drawn_appearance()

	if _photo_picker_box:
		_photo_picker_box.visible = photo_mode
	for key: StringName in _row_controls:
		var row_visible := (key == &"clothing_color") or (not photo_mode)
		for ctrl: Control in _row_controls[key]:
			ctrl.visible = row_visible

	var clothing_picker := _color_pickers.get(&"clothing_color") as ColorSwatchPicker
	if clothing_picker:
		var clothing_palette := _get_palette(&"clothing_color")
		clothing_picker.colors = clothing_palette
		clothing_picker.columns = mini(6, maxi(1, clothing_palette.size()))

	if photo_mode:
		if _search_input:
			_search_input.text = ""
		_rebuild_photo_grids()
		_select_photo_tab(RealPhotos.is_don_photo_key(appearance.photo_name))
		if _photo_scroll:
			_photo_scroll.scroll_vertical = 0

	visible = true
	_changed()
	if photo_mode:
		_done_button.grab_focus()
	else:
		(_row_controls[&"gender"][1] as Control).grab_focus()


func _build_photo_picker(parent: VBoxContainer) -> void:
	_photo_picker_box = VBoxContainer.new()
	_photo_picker_box.visible = false
	_photo_picker_box.add_theme_constant_override(&"separation", 10)
	parent.add_child(_photo_picker_box)

	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override(&"separation", 10)
	_photo_picker_box.add_child(tabs)

	_players_tab_btn = _make_button("Hráči", _select_photo_tab.bind(false), 180)
	_players_tab_btn.toggle_mode = true
	_players_tab_btn.custom_minimum_size = Vector2(180, 44)
	tabs.add_child(_players_tab_btn)

	_dons_tab_btn = _make_button("Donové", _select_photo_tab.bind(true), 180)
	_dons_tab_btn.toggle_mode = true
	_dons_tab_btn.custom_minimum_size = Vector2(180, 44)
	tabs.add_child(_dons_tab_btn)

	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Hledat podle jména..."
	_search_input.clear_button_enabled = true
	_search_input.custom_minimum_size = Vector2(0, 44)
	_search_input.add_theme_font_size_override(&"font_size", 20)
	_search_input.text_changed.connect(_on_search_changed)
	_photo_picker_box.add_child(_search_input)

	_photo_scroll = ScrollContainer.new()
	_photo_scroll.set_script(TOUCH_SCROLL_SCRIPT)
	_photo_scroll.custom_minimum_size = Vector2(580, 340)
	_photo_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_photo_picker_box.add_child(_photo_scroll)

	var scroll_body := VBoxContainer.new()
	scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_photo_scroll.add_child(scroll_body)

	_players_grid = GridContainer.new()
	_players_grid.columns = 4
	_players_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_grid.add_theme_constant_override(&"h_separation", 10)
	_players_grid.add_theme_constant_override(&"v_separation", 10)
	scroll_body.add_child(_players_grid)

	_dons_grid = GridContainer.new()
	_dons_grid.columns = 4
	_dons_grid.visible = false
	_dons_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dons_grid.add_theme_constant_override(&"h_separation", 10)
	_dons_grid.add_theme_constant_override(&"v_separation", 10)
	scroll_body.add_child(_dons_grid)


func _select_photo_tab(show_dons: bool) -> void:
	_showing_dons_tab = show_dons
	if _players_tab_btn:
		_players_tab_btn.button_pressed = not show_dons
	if _dons_tab_btn:
		_dons_tab_btn.button_pressed = show_dons
	if _players_grid:
		_players_grid.visible = not show_dons
	if _dons_grid:
		_dons_grid.visible = show_dons
	if _photo_scroll:
		_photo_scroll.scroll_vertical = 0


func _rebuild_photo_grids() -> void:
	_photo_cards.clear()
	_photo_search_keys.clear()
	for child in _players_grid.get_children():
		child.queue_free()
	for child in _dons_grid.get_children():
		child.queue_free()

	for person in RealPhotos.list_people(POOL, false):
		var card := _create_photo_card(person, person, true, "")
		_players_grid.add_child(card)
		_photo_cards[person] = card
		_photo_search_keys[person] = _normalize_search(person)

	for fam in GameProgress.FAMILIES:
		var key := RealPhotos.get_don_photo_key(fam)
		if not RealPhotos.has_photo(key):
			continue
		var unlocked := GameProgress.is_don_unlocked(fam)
		var label_text := RealPhotos.get_don_display_name(fam)
		var sub_text := "" if unlocked else "%d / %d" % [GameProgress.get_don_contract_count(fam), GameProgress.DON_CONTRACTS_TO_UNLOCK]
		var card := _create_photo_card(key, label_text, unlocked, sub_text)
		_dons_grid.add_child(card)
		_photo_cards[key] = card
		_photo_search_keys[key] = _normalize_search(label_text)

	_apply_photo_filter()


func _on_search_changed(_new_text: String) -> void:
	_apply_photo_filter()


func _apply_photo_filter() -> void:
	var query := _normalize_search(_search_input.text.strip_edges()) if _search_input else ""
	for key: String in _photo_cards:
		var card := _photo_cards[key] as Control
		if not is_instance_valid(card):
			continue
		var hay := str(_photo_search_keys.get(key, ""))
		card.visible = query.is_empty() or hay.contains(query)
	if _photo_scroll:
		_photo_scroll.scroll_vertical = 0


static func _normalize_search(text: String) -> String:
	var lower := text.to_lower()
	const MAP := {
		"á": "a", "č": "c", "ď": "d", "é": "e", "ě": "e",
		"í": "i", "ň": "n", "ó": "o", "ř": "r", "š": "s",
		"ť": "t", "ú": "u", "ů": "u", "ý": "y", "ž": "z",
	}
	for k in MAP:
		lower = lower.replace(k, MAP[k])
	return lower


func _create_photo_card(photo_key: String, display_name: String, unlocked: bool, subtitle: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(130, 148)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.disabled = not unlocked
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if unlocked else Control.CURSOR_ARROW
	if unlocked:
		btn.pressed.connect(_on_photo_card_pressed.bind(photo_key))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override(&"margin_left", 6)
	margin.add_theme_constant_override(&"margin_top", 8)
	margin.add_theme_constant_override(&"margin_right", 6)
	margin.add_theme_constant_override(&"margin_bottom", 6)
	btn.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override(&"separation", 4)
	margin.add_child(vbox)

	var tex_rect := TextureRect.new()
	tex_rect.texture = RealPhotos.get_texture(photo_key)
	tex_rect.custom_minimum_size = Vector2(84, 84)
	tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		tex_rect.material = _grayscale_material
	vbox.add_child(tex_rect)

	var name_lbl := Label.new()
	name_lbl.text = display_name
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.add_theme_font_size_override(&"font_size", 14)
	name_lbl.add_theme_color_override(
		&"font_color",
		Color(1.0, 0.96, 0.88, 1.0) if unlocked else Color(0.62, 0.65, 0.68, 0.85)
	)
	vbox.add_child(name_lbl)

	if not subtitle.is_empty():
		var sub_lbl := Label.new()
		sub_lbl.text = subtitle
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sub_lbl.add_theme_font_size_override(&"font_size", 12)
		sub_lbl.add_theme_color_override(&"font_color", Color(0.65, 0.68, 0.72, 0.8))
		vbox.add_child(sub_lbl)

	return btn


func _on_photo_card_pressed(photo_key: String) -> void:
	var prev_color := appearance.clothing_color if appearance else Color.WHITE
	appearance = RealPhotos.make_appearance(photo_key, POOL)
	appearance.clothing_color = prev_color
	_changed()


func _refresh_photo_card_selection() -> void:
	var selected_key := appearance.photo_name if appearance else ""
	for key: String in _photo_cards:
		var btn := _photo_cards[key] as Button
		if not is_instance_valid(btn):
			continue
		if key == selected_key:
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.18, 0.28, 0.34, 0.95)
			style.border_color = Color(1.0, 0.84, 0.24, 1.0) if RealPhotos.is_don_photo_key(key) else Color(0.45, 0.90, 1.0, 1.0)
			style.border_width_left = 3
			style.border_width_top = 3
			style.border_width_right = 3
			style.border_width_bottom = 3
			style.corner_radius_top_left = 6
			style.corner_radius_top_right = 6
			style.corner_radius_bottom_right = 6
			style.corner_radius_bottom_left = 6
			btn.add_theme_stylebox_override(&"normal", style)
			btn.add_theme_stylebox_override(&"hover", style)
			btn.add_theme_stylebox_override(&"focus", style)
		else:
			btn.remove_theme_stylebox_override(&"normal")
			btn.remove_theme_stylebox_override(&"hover")
			btn.remove_theme_stylebox_override(&"focus")


func _random_drawn_appearance() -> CharacterAppearance:
	var was_photo := CharacterGenerator.use_real_photos
	CharacterGenerator.use_real_photos = false
	var app := CharacterGenerator.generate_civilian_appearance(POOL, {})
	CharacterGenerator.use_real_photos = was_photo
	return app


func _make_button(text: String, on_pressed: Callable, min_width: float = 56.0) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(min_width, 56)
	button.add_theme_font_size_override(&"font_size", 24)
	button.pressed.connect(on_pressed)
	button.theme_type_variation = &"CenteredButton"
	return button


func _get_palette(key: StringName) -> Array[Color]:
	match key:
		&"skin":
			return POOL.skin_colors
		&"hair_color":
			return POOL.hair_colors
		&"clothing_color":
			var palette := POOL.clothing_colors.duplicate()
			if GameProgress.are_all_skills_unlocked():
				palette.append(CharacterAppearance.ASSASSIN_BRNO_SHIRT_COLOR)
			return palette
	return []


func _get_hair_options(gender: CharacterAppearance.Gender) -> Array:
	var options: Array = [null]
	options.append_array(POOL.get_hair_scenes_for(gender))
	if GameProgress.are_all_skills_unlocked():
		options.append(BOWLER_HAT_SCENE)
	return options


func has_open_popup() -> bool:
	for picker: ColorSwatchPicker in _color_pickers.values():
		if is_instance_valid(picker) and picker.is_popup_open():
			return true
	return false


func close_popups() -> void:
	for picker: ColorSwatchPicker in _color_pickers.values():
		if is_instance_valid(picker):
			picker.close_popup()


func _randomize() -> void:
	if _photo_mode:
		appearance = RealPhotos.make_appearance(RealPhotos.list_people(POOL).pick_random(), POOL)
		if not POOL.clothing_colors.is_empty():
			appearance.clothing_color = POOL.clothing_colors.pick_random()
		_select_photo_tab(RealPhotos.is_don_photo_key(appearance.photo_name))
	else:
		appearance = _random_drawn_appearance()
	_changed()


func _on_color_selected(color: Color, key: StringName) -> void:
	if not appearance:
		return
	match key:
		&"skin":
			appearance.skin_color = color
		&"hair_color":
			appearance.hair_color = color
		&"clothing_color":
			appearance.clothing_color = color
	_changed()


func _step(key: StringName, dir: int) -> void:
	var a := appearance
	match key:
		&"photo":
			var prev_clothing := a.clothing_color
			appearance = RealPhotos.make_appearance(_cycle(RealPhotos.list_people(POOL), a.photo_name, dir), POOL)
			appearance.clothing_color = prev_clothing
		&"gender":
			a.gender = CharacterAppearance.Gender.FEMALE if a.gender == CharacterAppearance.Gender.MALE else CharacterAppearance.Gender.MALE
			var faces := POOL.get_faces_for(a.gender)
			if a.face_texture not in faces and not faces.is_empty():
				a.face_texture = faces[0]
			var hairs := _get_hair_options(a.gender).slice(1)
			if a.headwear_scene and a.headwear_scene not in hairs:
				a.headwear_scene = hairs[0] if not hairs.is_empty() else null
		&"face":
			a.face_texture = _cycle(POOL.get_faces_for(a.gender), a.face_texture, dir)
		&"hair":
			var options := _get_hair_options(a.gender)
			a.headwear_scene = _cycle(options, a.headwear_scene, dir)
	_changed()


func _cycle(options: Array, current: Variant, dir: int) -> Variant:
	if options.is_empty():
		return current
	return options[posmod(_find(options, current) + dir, options.size())]


func _changed() -> void:
	var a := appearance
	var hairs := _get_hair_options(a.gender)
	_value_labels[&"gender"].text = "Žena" if a.gender == CharacterAppearance.Gender.FEMALE else "Muž"
	_value_labels[&"face"].text = _index_text(POOL.get_faces_for(a.gender), a.face_texture)
	if not a.headwear_scene:
		_value_labels[&"hair"].text = "Bez vlasů"
	elif a.headwear_scene == BOWLER_HAT_SCENE:
		_value_labels[&"hair"].text = "Klobouk"
	else:
		_value_labels[&"hair"].text = _index_text(hairs.slice(1), a.headwear_scene)
	if _photo_mode:
		_refresh_photo_card_selection()

	var skin_picker := _color_pickers.get(&"skin") as ColorSwatchPicker
	if skin_picker:
		skin_picker.set_selected_color(a.skin_color)

	var hair_picker := _color_pickers.get(&"hair_color") as ColorSwatchPicker
	if hair_picker:
		var has_hair := a.headwear_scene != null
		hair_picker.disabled = not has_hair
		hair_picker.modulate.a = 1.0 if has_hair else 0.45
		if not has_hair:
			hair_picker.close_popup()
		hair_picker.set_selected_color(a.hair_color)

	var clothing_picker := _color_pickers.get(&"clothing_color") as ColorSwatchPicker
	if clothing_picker:
		clothing_picker.set_selected_color(a.clothing_color)

	appearance_changed.emit(a)


func _index_text(options: Array, current: Variant) -> String:
	return "%d / %d" % [_find(options, current) + 1, options.size()]


## Barvy z uloženého profilu nemusí být bitově stejné jako v poolu.
func _find(options: Array, current: Variant) -> int:
	for i in range(options.size()):
		var option: Variant = options[i]
		if option == current or (option is Color and current is Color and (option as Color).is_equal_approx(current)):
			return i
	return -1
