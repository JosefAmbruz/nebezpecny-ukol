class_name DefenseBar
extends Control

## Časovací lišta pro odrážení útoků (slider zleva doprava, zóna úspěchu a středový kritický zásah).

enum Outcome {
	FAIL,
	SUCCESS,
	CRITICAL,
}

@export var track_color: Color = Color(0.10, 0.11, 0.16, 0.94)
@export var track_border_color: Color = Color(0.55, 0.50, 0.42, 0.65)
@export var zone_color: Color = Color(0.92, 0.72, 0.28, 0.52)
@export var zone_border_color: Color = Color(1.0, 0.86, 0.48, 0.92)
@export var crit_zone_color: Color = Color(1.0, 0.92, 0.55, 0.85)
@export var crit_center_line_color: Color = Color(1.0, 0.98, 0.86, 1.0)
@export var success_flash_color: Color = Color(0.32, 0.88, 0.48, 0.85)
@export var crit_flash_color: Color = Color(1.0, 0.84, 0.24, 0.96)
@export var slider_color: Color = Color(1.0, 0.98, 0.92, 1.0)
@export var slider_outline_color: Color = Color(0.06, 0.06, 0.10, 0.95)

var slider_pos: float = 0.0
var zone_center: float = 0.6
var zone_width: float = 0.22
var crit_ratio: float = 0.20

var _feedback_outcome: int = -1


static func evaluate_timing(
	pos: float,
	p_zone_center: float,
	p_zone_width: float,
	p_crit_ratio: float = 0.20
) -> Dictionary:
	var half_w := maxf(0.001, p_zone_width * 0.5)
	var signed_offset := pos - p_zone_center
	var normalized_distance := absf(signed_offset) / half_w
	var outcome := Outcome.FAIL
	if normalized_distance <= p_crit_ratio + 0.0001:
		outcome = Outcome.CRITICAL
	elif normalized_distance <= 1.0 + 0.0001:
		outcome = Outcome.SUCCESS
	return {
		"outcome": outcome,
		"defended": outcome != Outcome.FAIL,
		"is_critical": outcome == Outcome.CRITICAL,
		"normalized_distance": normalized_distance,
		"signed_offset": signed_offset,
		"slider_pos": pos,
		"zone_center": p_zone_center,
		"zone_half_width": half_w,
	}


func setup_zone(p_zone_center: float, p_zone_width: float, p_crit_ratio: float = 0.20) -> void:
	zone_center = clampf(p_zone_center, 0.05, 0.95)
	zone_width = clampf(p_zone_width, 0.04, 0.90)
	crit_ratio = clampf(p_crit_ratio, 0.02, 1.0)
	slider_pos = 0.0
	_feedback_outcome = -1
	queue_redraw()


func set_slider_pos(pos: float) -> void:
	slider_pos = clampf(pos, 0.0, 1.0)
	queue_redraw()


func show_feedback(outcome: int) -> void:
	_feedback_outcome = outcome
	queue_redraw()


func evaluate_current() -> Dictionary:
	return evaluate_timing(slider_pos, zone_center, zone_width, crit_ratio)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return

	var pad_y := 4.0
	var track_rect := Rect2(0.0, pad_y, w, maxf(4.0, h - pad_y * 2.0))
	draw_rect(track_rect, track_color, true)

	# Úspěšná zóna
	var half_w := zone_width * 0.5
	var z_left := clampf(zone_center - half_w, 0.0, 1.0) * w
	var z_right := clampf(zone_center + half_w, 0.0, 1.0) * w
	var zone_rect := Rect2(z_left, track_rect.position.y, maxf(2.0, z_right - z_left), track_rect.size.y)

	var active_zone_fill := zone_color
	var active_zone_border := zone_border_color
	if _feedback_outcome == Outcome.SUCCESS:
		active_zone_fill = success_flash_color
		active_zone_border = Color(0.75, 1.0, 0.82, 1.0)
	elif _feedback_outcome == Outcome.CRITICAL:
		active_zone_fill = crit_flash_color
		active_zone_border = Color(1.0, 0.98, 0.78, 1.0)

	draw_rect(zone_rect, active_zone_fill, true)

	# Kritická zóna uprostřed
	var crit_half_w := half_w * crit_ratio
	var c_left := clampf(zone_center - crit_half_w, 0.0, 1.0) * w
	var c_right := clampf(zone_center + crit_half_w, 0.0, 1.0) * w
	var crit_rect := Rect2(c_left, track_rect.position.y, maxf(2.0, c_right - c_left), track_rect.size.y)
	var active_crit_fill := crit_flash_color if _feedback_outcome == Outcome.CRITICAL else crit_zone_color
	draw_rect(crit_rect, active_crit_fill, true)

	# Přesná středová ryska
	var center_x := zone_center * w
	draw_line(
		Vector2(center_x, track_rect.position.y),
		Vector2(center_x, track_rect.position.y + track_rect.size.y),
		crit_center_line_color,
		2.0
	)

	# Okraje úspěšné zóny a celé lišty
	draw_rect(zone_rect, active_zone_border, false, 1.5)
	draw_rect(track_rect, track_border_color, false, 1.5)

	# Pohyblivý ukazatel (slider)
	var needle_w := 6.0
	var needle_x := clampf(slider_pos * w - needle_w * 0.5, 0.0, maxf(0.0, w - needle_w))
	var outline_rect := Rect2(needle_x - 1.5, 0.0, needle_w + 3.0, h)
	var needle_rect := Rect2(needle_x, 1.5, needle_w, maxf(2.0, h - 3.0))
	var active_needle_color := slider_color
	if _feedback_outcome == Outcome.SUCCESS:
		active_needle_color = Color(0.85, 1.0, 0.88, 1.0)
	elif _feedback_outcome == Outcome.CRITICAL:
		active_needle_color = Color(1.0, 0.96, 0.62, 1.0)
	draw_rect(outline_rect, slider_outline_color, true)
	draw_rect(needle_rect, active_needle_color, true)
