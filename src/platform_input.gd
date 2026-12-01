extends Node

signal touch_controls_changed(enabled: bool)

const MOBILE_FONT_SCALE: float = 1.25
const MOBILE_LARGE_FONT_SCALE: float = 1.12
const MOBILE_BUTTON_HEIGHT_SCALE: float = 1.25
const MOBILE_MIN_BUTTON_HEIGHT: float = 64.0

var _mobile_controls_mode: int = GameSettings.MobileControlsMode.AUTO
var _auto_detected_mobile: bool = false
var _touch_detected_dynamically: bool = false
var _last_emitted_active: bool = false
var _portrait_layer: CanvasLayer = null
var _paused_by_portrait: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_auto_detected_mobile = _detect_mobile_environment()
	var settings := GameSettings.load_or_create()
	_mobile_controls_mode = settings.mobile_controls_mode
	_last_emitted_active = is_touch_controls_active()
	var tree := get_tree()
	if tree:
		tree.node_added.connect(_on_tree_node_added)
		call_deferred("_apply_mobile_scale_to_tree")
	if is_web():
		_setup_portrait_warning_overlay()
		var vp := get_viewport()
		if vp:
			vp.size_changed.connect(_update_portrait_warning)
		call_deferred("_update_portrait_warning")


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		if not _touch_detected_dynamically:
			_touch_detected_dynamically = true
			_notify_if_changed()


func is_mobile_native() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios")


func is_web() -> bool:
	return OS.has_feature("web")


func is_mobile_web() -> bool:
	return is_web() and (_auto_detected_mobile or _touch_detected_dynamically)


func is_touch_controls_active() -> bool:
	match _mobile_controls_mode:
		GameSettings.MobileControlsMode.ON:
			return true
		GameSettings.MobileControlsMode.OFF:
			return false
		_:
			return _auto_detected_mobile or _touch_detected_dynamically


func get_mobile_controls_mode() -> int:
	return _mobile_controls_mode


func set_mobile_controls_mode(mode: int) -> void:
	var clamped := clampi(
		mode,
		GameSettings.MobileControlsMode.AUTO,
		GameSettings.MobileControlsMode.OFF
	)
	if clamped == _mobile_controls_mode:
		return
	_mobile_controls_mode = clamped
	_notify_if_changed()


func get_safe_area_insets(viewport: Viewport) -> Dictionary:
	var result := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if not viewport or DisplayServer.get_name() == "headless":
		return result
	var window_size := Vector2(DisplayServer.window_get_size())
	if window_size.x <= 0.0 or window_size.y <= 0.0:
		return result
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return result
	var vp_size := viewport.get_visible_rect().size
	var scale_x := vp_size.x / window_size.x
	var scale_y := vp_size.y / window_size.y
	result["left"] = maxf(0.0, float(safe.position.x) * scale_x)
	result["top"] = maxf(0.0, float(safe.position.y) * scale_y)
	result["right"] = maxf(0.0, (window_size.x - float(safe.end.x)) * scale_x)
	result["bottom"] = maxf(0.0, (window_size.y - float(safe.end.y)) * scale_y)
	return result


func request_web_landscape_fullscreen() -> void:
	if not is_web():
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	if Engine.has_singleton("JavaScriptBridge"):
		JavaScriptBridge.eval(
			"(function(){try{if(screen.orientation&&screen.orientation.lock){screen.orientation.lock('landscape').catch(function(){});}}catch(e){}})();"
		)


func _detect_mobile_environment() -> bool:
	if is_mobile_native():
		return true
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if is_web() and Engine.has_singleton("JavaScriptBridge"):
		var js := """
		(function() {
			try {
				var coarse = window.matchMedia && window.matchMedia('(pointer: coarse)').matches;
				var noHover = window.matchMedia && window.matchMedia('(hover: none)').matches;
				var ua = navigator.userAgent || '';
				var mobileUa = /Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(ua);
				var ipadOs = (navigator.platform === 'MacIntel' && (navigator.maxTouchPoints || 0) > 1);
				return Boolean(mobileUa || ipadOs || (coarse && noHover));
			} catch (e) {
				return false;
			}
		})();
		"""
		return bool(JavaScriptBridge.eval(js))
	return false


func _notify_if_changed() -> void:
	var active := is_touch_controls_active()
	if active != _last_emitted_active:
		_last_emitted_active = active
		_apply_mobile_scale_to_tree()
		touch_controls_changed.emit(active)
	if is_web():
		_update_portrait_warning()


func _on_tree_node_added(node: Node) -> void:
	if is_touch_controls_active() and node is Control:
		call_deferred("_apply_mobile_scale_to_control", node as Control, true)


func _apply_mobile_scale_to_tree() -> void:
	var tree := get_tree()
	if not tree or not tree.root:
		return
	var enabled := is_touch_controls_active()
	_walk_and_scale_controls(tree.root, enabled)


func _walk_and_scale_controls(node: Node, enabled: bool) -> void:
	if node == _portrait_layer or node is MobileControlsOverlay:
		return
	if node is Control:
		_apply_mobile_scale_to_control(node as Control, enabled)
	for child in node.get_children():
		_walk_and_scale_controls(child, enabled)


func _is_excluded_from_mobile_scale(ctrl: Control) -> bool:
	var cur: Node = ctrl
	while cur:
		if cur == _portrait_layer or cur is MobileControlsOverlay:
			return true
		cur = cur.get_parent()
	return false


func _apply_mobile_scale_to_control(ctrl: Control, enabled: bool) -> void:
	if not is_instance_valid(ctrl) or _is_excluded_from_mobile_scale(ctrl):
		return

	if ctrl is Button or ctrl is Label or ctrl is LineEdit:
		if not ctrl.has_meta(&"_mobile_scale_orig_font"):
			var has_override := ctrl.has_theme_font_size_override(&"font_size")
			var base_size := ctrl.get_theme_font_size(&"font_size")
			ctrl.set_meta(&"_mobile_scale_had_font_override", has_override)
			ctrl.set_meta(&"_mobile_scale_orig_font", base_size)

		var orig_font := int(ctrl.get_meta(&"_mobile_scale_orig_font", 20))
		var had_override := bool(ctrl.get_meta(&"_mobile_scale_had_font_override", false))
		if enabled:
			var factor := MOBILE_FONT_SCALE if orig_font <= 32 else MOBILE_LARGE_FONT_SCALE
			var scaled := clampi(roundi(float(orig_font) * factor), 16, 54)
			ctrl.add_theme_font_size_override(&"font_size", scaled)
		else:
			if had_override:
				ctrl.add_theme_font_size_override(&"font_size", orig_font)
			else:
				ctrl.remove_theme_font_size_override(&"font_size")

	if ctrl is Button:
		if not ctrl.has_meta(&"_mobile_scale_orig_min_size"):
			ctrl.set_meta(&"_mobile_scale_orig_min_size", ctrl.custom_minimum_size)
		var orig_min: Vector2 = ctrl.get_meta(&"_mobile_scale_orig_min_size", Vector2.ZERO)
		if enabled:
			var target_h := maxf(MOBILE_MIN_BUTTON_HEIGHT, roundf(orig_min.y * MOBILE_BUTTON_HEIGHT_SCALE)) if orig_min.y > 0.0 else MOBILE_MIN_BUTTON_HEIGHT
			var target_w := roundf(orig_min.x * 1.15) if orig_min.x > 0.0 else 0.0
			ctrl.custom_minimum_size = Vector2(target_w, target_h)
		else:
			ctrl.custom_minimum_size = orig_min


func _setup_portrait_warning_overlay() -> void:
	_portrait_layer = CanvasLayer.new()
	_portrait_layer.name = "WebPortraitWarningLayer"
	_portrait_layer.layer = 120
	_portrait_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_portrait_layer.visible = false
	add_child(_portrait_layer)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.05, 0.07, 0.10, 0.94)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_portrait_layer.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override(&"separation", 24)
	center.add_child(vbox)

	var title := Label.new()
	title.text = "Otoč telefon na šířku"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", 44)
	title.add_theme_color_override(&"font_color", Color(0.95, 0.98, 1.0, 1.0))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Nebezpečný úkol je určený pro hraní v režimu na šířku."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override(&"font_size", 24)
	subtitle.add_theme_color_override(&"font_color", Color(0.72, 0.84, 0.92, 1.0))
	vbox.add_child(subtitle)

	var fs_btn := Button.new()
	fs_btn.text = "Celá obrazovka na šířku"
	fs_btn.custom_minimum_size = Vector2(340.0, 68.0)
	fs_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fs_btn.add_theme_font_size_override(&"font_size", 26)
	fs_btn.pressed.connect(request_web_landscape_fullscreen)
	vbox.add_child(fs_btn)


func _update_portrait_warning() -> void:
	if not is_instance_valid(_portrait_layer):
		return
	var vp := get_viewport()
	if not vp:
		return
	var vp_size := vp.get_visible_rect().size
	var is_portrait := vp_size.y > vp_size.x * 1.05
	var should_show := is_mobile_web() and is_portrait
	_portrait_layer.visible = should_show

	var tree := get_tree()
	if not tree:
		return
	if should_show:
		if not tree.paused:
			tree.paused = true
			_paused_by_portrait = true
	elif _paused_by_portrait:
		_paused_by_portrait = false
		tree.paused = false
