class_name TouchScrollContainer
extends ScrollContainer

const DRAG_THRESHOLD: float = 14.0
const INERTIA_DECAY: float = 7.5
const MIN_INERTIA_SPEED: float = 20.0
const MAX_INERTIA_SPEED: float = 3600.0

var _pointer_id: int = -1
var _press_pos: Vector2 = Vector2.ZERO
var _last_pos: Vector2 = Vector2.ZERO
var _last_event_time_usec: int = 0
var _dragging: bool = false
var _last_drag_ms: int = 0
var _scroll_accum_y: float = 0.0
var _velocity_y: float = 0.0


func _ready() -> void:
	_apply_scrollbar_style()
	var platform_input := get_node_or_null("/root/PlatformInput")
	if platform_input and platform_input.has_signal(&"touch_controls_changed"):
		platform_input.touch_controls_changed.connect(_on_touch_controls_changed)


func _exit_tree() -> void:
	var platform_input := get_node_or_null("/root/PlatformInput")
	if platform_input and platform_input.has_signal(&"touch_controls_changed"):
		if platform_input.touch_controls_changed.is_connected(_on_touch_controls_changed):
			platform_input.touch_controls_changed.disconnect(_on_touch_controls_changed)


func is_drag_scrolling() -> bool:
	return _dragging


func was_recently_dragged(window_ms: int = 180) -> bool:
	if _dragging:
		return true
	return _last_drag_ms > 0 and (Time.get_ticks_msec() - _last_drag_ms) <= window_ms


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_reset_drag()
		_velocity_y = 0.0
		return

	if not _dragging and absf(_velocity_y) >= MIN_INERTIA_SPEED:
		_scroll_accum_y += _velocity_y * delta
		var step := int(_scroll_accum_y)
		if step != 0:
			var before := scroll_vertical
			scroll_vertical += step
			_scroll_accum_y -= float(step)
			if scroll_vertical == before:
				_velocity_y = 0.0
		_velocity_y *= exp(-INERTIA_DECAY * delta)
		if absf(_velocity_y) < MIN_INERTIA_SPEED:
			_velocity_y = 0.0
			_scroll_accum_y = 0.0


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _is_touch_mode():
		return

	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		_handle_pointer(touch.index, touch.position, touch.pressed)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_handle_drag(drag.index, drag.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device != InputEvent.DEVICE_ID_EMULATION and mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_pointer(-2, mb.position, mb.pressed)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device != InputEvent.DEVICE_ID_EMULATION and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_handle_drag(-2, mm.position)


func _handle_pointer(pointer_id: int, pos: Vector2, pressed: bool) -> void:
	if pressed:
		if _pointer_id != -1:
			return
		if not get_global_rect().has_point(pos):
			return
		_pointer_id = pointer_id
		_press_pos = pos
		_last_pos = pos
		_last_event_time_usec = Time.get_ticks_usec()
		_dragging = false
		_velocity_y = 0.0
		_scroll_accum_y = 0.0
	elif pointer_id == _pointer_id:
		var was_drag := _dragging
		_reset_drag()
		if was_drag:
			_last_drag_ms = Time.get_ticks_msec()
			var vp := get_viewport()
			if vp:
				vp.set_input_as_handled()


func _handle_drag(pointer_id: int, pos: Vector2) -> void:
	if pointer_id != _pointer_id:
		return

	if not _dragging:
		if absf(pos.y - _press_pos.y) < DRAG_THRESHOLD:
			return
		_dragging = true
		_last_pos = pos
		_last_event_time_usec = Time.get_ticks_usec()
		_last_drag_ms = Time.get_ticks_msec()
		var vp := get_viewport()
		if vp:
			vp.set_input_as_handled()
		return

	var now_usec := Time.get_ticks_usec()
	var dt := maxf(0.001, float(now_usec - _last_event_time_usec) / 1000000.0)
	var dy := _last_pos.y - pos.y
	_last_pos = pos
	_last_event_time_usec = now_usec
	_last_drag_ms = Time.get_ticks_msec()

	_scroll_accum_y += dy
	var step := int(_scroll_accum_y)
	if step != 0:
		scroll_vertical += step
		_scroll_accum_y -= float(step)

	var instant_vel := clampf(dy / dt, -MAX_INERTIA_SPEED, MAX_INERTIA_SPEED)
	_velocity_y = lerpf(_velocity_y, instant_vel, 0.45)

	var vp := get_viewport()
	if vp:
		vp.set_input_as_handled()


func _reset_drag() -> void:
	_pointer_id = -1
	_dragging = false


func _is_touch_mode() -> bool:
	var platform_input := get_node_or_null("/root/PlatformInput")
	if platform_input and platform_input.has_method("is_touch_controls_active"):
		return bool(platform_input.is_touch_controls_active())
	return false


func _on_touch_controls_changed(_enabled: bool) -> void:
	_apply_scrollbar_style()


func _apply_scrollbar_style() -> void:
	var vbar := get_v_scroll_bar()
	if not is_instance_valid(vbar):
		return
	if _is_touch_mode():
		vbar.custom_minimum_size.x = 8.0
		vbar.modulate = Color(1.0, 1.0, 1.0, 0.55)
	else:
		vbar.custom_minimum_size.x = 0.0
		vbar.modulate = Color.WHITE
