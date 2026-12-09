class_name AppearanceEditor
extends PanelContainer

## Panel úpravy vzhledu hráče. Mění kopii vzhledu a hlásí změny pro živý náhled.
signal appearance_changed(appearance: CharacterAppearance)
signal closed

const POOL: AppearancePool = preload("res://src/characters/default_appearance_pool.tres")
const COLOR_SWATCH_PICKER_SCENE: PackedScene = preload("res://src/ui/color_swatch_picker.tscn")
const ROWS: Array[Array] = [
	[&"photo", "Fotka", &"cycle"],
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


func _ready() -> void:
	visible = false
	var content := VBoxContainer.new()
	content.add_theme_constant_override(&"separation", 16)
	add_child(content)

	var title := Label.new()
	title.text = "Upravit vzhled"
	title.add_theme_font_size_override(&"font_size", 38)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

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


## V režimu reálných fotek se vybírá jen fotka (pohlaví, kůže i vlasy jsou z ní).
func open(current: CharacterAppearance, photo_mode: bool = false) -> void:
	_photo_mode = photo_mode
	if current:
		appearance = current.duplicate()
	elif photo_mode:
		appearance = RealPhotos.make_appearance(RealPhotos.list_people(POOL)[0], POOL)
	else:
		appearance = _random_drawn_appearance()
	for key: StringName in _row_controls:
		var row_visible := (key == &"clothing_color") or ((key == &"photo") == photo_mode)
		for ctrl: Control in _row_controls[key]:
			ctrl.visible = row_visible
	if photo_mode:
		# Šířka podle nejdelšího jména, aby panel při listování fotkami neskákal
		var value_label: Label = _value_labels[&"photo"]
		var font := value_label.get_theme_font(&"font")
		var font_size := value_label.get_theme_font_size(&"font_size")
		var widest := 150.0
		for person in RealPhotos.list_people(POOL):
			widest = maxf(widest, font.get_string_size(person, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
		value_label.custom_minimum_size.x = ceilf(widest)
	visible = true
	_changed()
	(_row_controls[&"photo" if photo_mode else &"gender"][1] as Control).grab_focus()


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
			return POOL.clothing_colors
	return []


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
			var hairs := POOL.get_hair_scenes_for(a.gender)
			if a.headwear_scene and a.headwear_scene not in hairs:
				a.headwear_scene = hairs[0] if not hairs.is_empty() else null
		&"face":
			a.face_texture = _cycle(POOL.get_faces_for(a.gender), a.face_texture, dir)
		&"hair":
			var options: Array = [null]
			options.append_array(POOL.get_hair_scenes_for(a.gender))
			a.headwear_scene = _cycle(options, a.headwear_scene, dir)
	_changed()


func _cycle(options: Array, current: Variant, dir: int) -> Variant:
	if options.is_empty():
		return current
	return options[posmod(_find(options, current) + dir, options.size())]


func _changed() -> void:
	var a := appearance
	var hairs: Array = [null]
	hairs.append_array(POOL.get_hair_scenes_for(a.gender))
	_value_labels[&"photo"].text = a.photo_name
	_value_labels[&"gender"].text = "Žena" if a.gender == CharacterAppearance.Gender.FEMALE else "Muž"
	_value_labels[&"face"].text = _index_text(POOL.get_faces_for(a.gender), a.face_texture)
	_value_labels[&"hair"].text = "Bez vlasů" if not a.headwear_scene else _index_text(hairs.slice(1), a.headwear_scene)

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
