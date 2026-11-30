class_name VolumeSettings
extends GridContainer

## Posuvníky hlasitosti pro jednotlivé audio busy. Hodnoty ukládá AudioManager.
const ROWS: Array[Array] = [
	[&"Master", "Celková hlasitost"],
	[&"Music", "Hudba"],
	[&"Ambient", "Okolí"],
	[&"SFX", "Efekty"],
	[&"Voice", "Hlasy"],
]


func _ready() -> void:
	columns = 2
	add_theme_constant_override(&"h_separation", 24)
	add_theme_constant_override(&"v_separation", 14)
	for row in ROWS:
		var bus: StringName = row[0]
		var label := Label.new()
		label.text = row[1]
		label.add_theme_font_size_override(&"font_size", 24)
		add_child(label)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.05
		slider.custom_minimum_size = Vector2(300, 32)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value = AudioManager.get_volume(bus)
		slider.value_changed.connect(func(v: float) -> void: AudioManager.set_volume(bus, v))
		add_child(slider)
