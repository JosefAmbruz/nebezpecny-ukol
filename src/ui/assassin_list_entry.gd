class_name AssassinListEntry
extends PanelContainer

@onready var _portrait_texture: TextureRect = %PortraitTexture
@onready var _name_label: Label = %NameLabel
@onready var _dead_overlay: Control = %DeadOverlay

var character_id: StringName = &""
var _is_bounty: bool = false


func setup(data: CharacterData) -> void:
	character_id = data.id
	_name_label.text = data.display_name
	_portrait_texture.texture = data.portrait
	set_alive(data.is_alive)


func set_alive(alive: bool) -> void:
	_dead_overlay.visible = not alive
	modulate = Color.WHITE if alive else Color(0.55, 0.55, 0.55, 0.8)


func set_bounty_highlighted(highlighted: bool) -> void:
	if _is_bounty == highlighted:
		return
	_is_bounty = highlighted
	if highlighted:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.24, 0.19, 0.06, 0.92)
		style.border_color = Color(1.0, 0.84, 0.24, 1.0)
		style.border_width_left = 4
		style.border_width_top = 4
		style.border_width_right = 4
		style.border_width_bottom = 4
		style.corner_radius_top_left = 8
		style.corner_radius_top_right = 8
		style.corner_radius_bottom_right = 8
		style.corner_radius_bottom_left = 8
		add_theme_stylebox_override(&"panel", style)
		if _name_label:
			_name_label.add_theme_color_override(&"font_color", Color(1.0, 0.90, 0.45, 1.0))
	else:
		remove_theme_stylebox_override(&"panel")
		if _name_label:
			_name_label.remove_theme_color_override(&"font_color")
