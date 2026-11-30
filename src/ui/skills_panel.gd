class_name SkillsPanel
extends PanelContainer

signal close_requested

const GRAYSCALE_SHADER: Shader = preload("res://src/shaders/grayscale_icon.gdshader")
const KEYBOARD_SCROLL_STEP: int = 120

@export_group("Audio (UI SFX)")
@export var sfx_hover: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/hover.wav")

@onready var _counter_label: Label = %CounterLabel
@onready var _scroll_container: ScrollContainer = %ScrollContainer
@onready var _skills_grid: GridContainer = %SkillsGrid
@onready var _close_button: Button = %CloseButton

var _sfx_ready: bool = false
var _grayscale_material: ShaderMaterial = null


func _ready() -> void:
	_grayscale_material = ShaderMaterial.new()
	_grayscale_material.shader = GRAYSCALE_SHADER
	_close_button.pressed.connect(_on_close_pressed)
	_close_button.focus_entered.connect(_play_hover_sfx)
	_close_button.mouse_entered.connect(_on_close_hovered)
	refresh_skills()


func open_panel(close_button_text: String = "Zavřít") -> void:
	_sfx_ready = false
	_close_button.text = close_button_text
	refresh_skills()
	if _scroll_container:
		_scroll_container.scroll_vertical = 0
	_close_button.grab_focus()
	call_deferred("_enable_sfx")


func refresh_skills() -> void:
	if not _skills_grid:
		return

	for child in _skills_grid.get_children():
		_skills_grid.remove_child(child)
		child.queue_free()

	var all_skills := GameProgress.get_all_skills()
	var unlocked_count := GameProgress.get_unlocked_count()
	var total_count := all_skills.size()

	if _counter_label:
		_counter_label.text = "Získáno: %d / %d" % [unlocked_count, total_count]

	for skill in all_skills:
		var unlocked := GameProgress.is_skill_unlocked(skill.id)
		var first_achiever := GameProgress.get_first_achiever(skill.id)
		_skills_grid.add_child(_create_skill_card(skill, unlocked, first_achiever))


func scroll_by(delta_y: int) -> void:
	if not _scroll_container:
		return
	var vbar := _scroll_container.get_v_scroll_bar()
	var max_scroll := int(maxf(0.0, vbar.max_value - vbar.page)) if vbar else 0
	_scroll_container.scroll_vertical = clampi(_scroll_container.scroll_vertical + delta_y, 0, max_scroll)


func get_default_focus_control() -> Control:
	return _close_button


func _create_skill_card(skill: SkillData, unlocked: bool, first_achiever: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.name = "SkillCard_%s" % String(skill.id)
	card.custom_minimum_size = Vector2(300, 260)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.theme_type_variation = &"BriefingStoryPanel" if unlocked else &"SubPanel"

	var vbox := VBoxContainer.new()
	vbox.name = "VBoxContainer"
	vbox.add_theme_constant_override(&"separation", 8)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vbox)

	var icon_rect := TextureRect.new()
	icon_rect.name = "Icon"
	icon_rect.texture = skill.icon
	icon_rect.custom_minimum_size = Vector2(108, 108)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if not unlocked:
		icon_rect.material = _grayscale_material
	vbox.add_child(icon_rect)

	var name_label := Label.new()
	name_label.name = "NameLabel"
	name_label.text = skill.display_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.add_theme_font_size_override(&"font_size", 24)
	name_label.add_theme_constant_override(&"outline_size", 5)
	name_label.add_theme_color_override(
		&"font_color",
		Color(1.0, 0.96, 0.86, 1.0) if unlocked else Color(0.68, 0.72, 0.76, 1.0)
	)
	vbox.add_child(name_label)

	if unlocked:
		var reward_text := skill.format_reward_text()
		if not reward_text.is_empty():
			var reward_label := Label.new()
			reward_label.name = "RewardLabel"
			reward_label.text = reward_text
			reward_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			reward_label.add_theme_font_size_override(&"font_size", 16)
			reward_label.add_theme_color_override(&"font_color", Color(0.38, 0.96, 0.5, 1.0))
			vbox.add_child(reward_label)

		var desc_label := Label.new()
		desc_label.name = "DescriptionLabel"
		desc_label.text = skill.description
		desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.add_theme_font_size_override(&"font_size", 17)
		desc_label.add_theme_color_override(&"font_color", Color(0.92, 0.94, 0.96, 1.0))
		vbox.add_child(desc_label)

		var achiever_label := Label.new()
		achiever_label.name = "AchieverLabel"
		achiever_label.text = "První získal: %s" % (first_achiever if not first_achiever.is_empty() else PlayerProfile.DEFAULT_NAME)
		achiever_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		achiever_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		achiever_label.add_theme_font_size_override(&"font_size", 16)
		achiever_label.add_theme_color_override(&"font_color", Color(0.98, 0.8, 0.56, 1.0))
		vbox.add_child(achiever_label)
	else:
		var locked_label := Label.new()
		locked_label.name = "LockedLabel"
		locked_label.text = "Zamčeno"
		locked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		locked_label.add_theme_font_size_override(&"font_size", 18)
		locked_label.add_theme_color_override(&"font_color", Color(0.58, 0.62, 0.66, 1.0))
		vbox.add_child(locked_label)

	return card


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
