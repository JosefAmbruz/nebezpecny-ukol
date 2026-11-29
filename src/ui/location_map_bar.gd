@tool
class_name LocationMapBar
extends Control

const DEFAULT_ARROW_TEXTURE: Texture2D = preload("res://assets/ui/ui/arrow down.png")

@export_range(1, 20) var interval_count: int = 3:
	set(value):
		interval_count = maxi(1, value)
		queue_redraw()

@export_range(0.0, 1.0, 0.001) var player_progress: float = 0.0:
	set(value):
		player_progress = clampf(value, 0.0, 1.0)
		queue_redraw()

@export var arrow_texture: Texture2D = DEFAULT_ARROW_TEXTURE:
	set(value):
		arrow_texture = value
		queue_redraw()

@export var arrow_size: Vector2 = Vector2(24.0, 20.0):
	set(value):
		arrow_size = value
		queue_redraw()

@export var arrow_gap: float = 4.0:
	set(value):
		arrow_gap = value
		queue_redraw()

@export var line_thickness: float = 4.0:
	set(value):
		line_thickness = value
		queue_redraw()

@export var tick_height: float = 16.0:
	set(value):
		tick_height = value
		queue_redraw()

@export var tick_thickness: float = 3.5:
	set(value):
		tick_thickness = value
		queue_redraw()

@export var line_color: Color = Color(0.96, 0.96, 0.96, 0.95):
	set(value):
		line_color = value
		queue_redraw()

@export var outline_color: Color = Color(0.05, 0.05, 0.07, 0.92):
	set(value):
		outline_color = value
		queue_redraw()

@export var outline_width: float = 2.0:
	set(value):
		outline_width = maxf(0.0, value)
		queue_redraw()

@export var arrow_modulate: Color = Color(1.0, 0.86, 0.48, 1.0):
	set(value):
		arrow_modulate = value
		queue_redraw()


func _draw() -> void:
	var pad_x := maxf(arrow_size.x * 0.5, tick_thickness * 0.5 + outline_width)
	var x0 := pad_x
	var x1 := maxf(x0 + 1.0, size.x - pad_x)
	var half_tick := tick_height * 0.5
	var line_y := arrow_size.y + arrow_gap + half_tick

	# Tmavý obrys čáry a předělů pro čitelnost bez pozadí
	if outline_width > 0.0:
		draw_line(
			Vector2(x0 - outline_width, line_y),
			Vector2(x1 + outline_width, line_y),
			outline_color,
			line_thickness + outline_width * 2.0,
			true
		)
		for i in range(interval_count + 1):
			var tx := lerpf(x0, x1, float(i) / float(interval_count))
			draw_line(
				Vector2(tx, line_y - half_tick - outline_width),
				Vector2(tx, line_y + half_tick + outline_width),
				outline_color,
				tick_thickness + outline_width * 2.0,
				true
			)

	# Hlavní čára a rovnoměrné intervalové předěly
	draw_line(Vector2(x0, line_y), Vector2(x1, line_y), line_color, line_thickness, true)
	for i in range(interval_count + 1):
		var tx := lerpf(x0, x1, float(i) / float(interval_count))
		draw_line(
			Vector2(tx, line_y - half_tick),
			Vector2(tx, line_y + half_tick),
			line_color,
			tick_thickness,
			true
		)

	# Šipka nad čárou reprezentující pozici hráče
	var tex := arrow_texture if arrow_texture else DEFAULT_ARROW_TEXTURE
	if tex:
		var arrow_x := lerpf(x0, x1, player_progress)
		var arrow_rect := Rect2(
			Vector2(arrow_x - arrow_size.x * 0.5, 0.0),
			arrow_size
		)
		draw_texture_rect(tex, arrow_rect, false, arrow_modulate)
