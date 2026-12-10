class_name GameHud
extends CanvasLayer

signal combine_requested

const TOOTHBRUSH_ICON: Texture2D = preload("res://assets/misc/toothbrush.png")
const BALLOON_ICON: Texture2D = preload("res://assets/misc/baloon.png")
const BATTERY_ICON: Texture2D = preload("res://assets/misc/aaa_batery.png")
const MAIN_MENU_SCENE_PATH: String = "res://src/ui/title_screen.tscn"
const SCORE_UNIT: String = "A$"
const SCORE_COLOR_DEFAULT: Color = Color(1.0, 1.0, 1.0, 1.0)
const SCORE_COLOR_GAIN: Color = Color(0.32, 0.95, 0.45, 1.0)

@export var toothbrush_icon_size: Vector2 = Vector2(128, 128)
@export var skill_icon_size: Vector2 = Vector2(64, 64)
@export var score_count_duration: float = 0.55
@export var score_flash_hold: float = 0.25
@export var score_flash_fade: float = 0.35

@onready var _top_left_panel: Control = $TopLeftPanel
@onready var _quest_icon: TextureRect = %QuestIcon
@onready var _quest_label: Label = %QuestLabel
@onready var _deadline_label: Label = %DeadlineLabel
@onready var _score_panel: MarginContainer = %ScorePanel
@onready var _score_label: Label = %ScoreLabel
@onready var _skills_row: HBoxContainer = %SkillsRow
@onready var _skill_toast: SkillToast = %SkillToast
@onready var _quest_items_row: HBoxContainer = %QuestItemsRow
@onready var _balloon_icon: TextureRect = %BalloonIcon
@onready var _battery_icon: TextureRect = %BatteryIcon
@onready var _combined_icon: TextureRect = %CombinedItemIcon
@onready var _combine_button: Button = %CombineButton
@onready var _combine_progress_panel: Control = %CombineProgressPanel
@onready var _combine_progress_bar: ProgressBar = %CombineProgressBar
@onready var _top_right_container: Control = $TopRightContainer
@onready var _toothbrush_container: HBoxContainer = %ToothbrushContainer
@onready var _location_map_container: Control = %LocationMapContainer
@onready var _location_map_bar: LocationMapBar = %LocationMapBar
@onready var _location_name_label: Label = %LocationNameLabel
@onready var _end_game_panel: Control = %EndGamePanel
@onready var _end_title_label: Label = %EndTitleLabel
@onready var _end_summary_label: Label = %EndSummaryLabel
@onready var _survival_end_panel: SurvivalEndPanel = %SurvivalEndPanel

var _brush_icons: Array[TextureRect] = []
var _defense_feedback: Tween
var _score_target: int = 0
var _displayed_score: float = 0.0
var _score_count_tween: Tween = null
var _score_color_tween: Tween = null
var _combine_pop_tween: Tween = null
var _can_combine: bool = false
var _is_combining: bool = false
var _was_combined: bool = false
var _top_right_base_left: float = -460.0
var _top_right_base_right: float = -24.0
var _top_left_base_right: float = 476.0


func _ready() -> void:
	if is_instance_valid(_top_right_container):
		_top_right_base_left = _top_right_container.offset_left
		_top_right_base_right = _top_right_container.offset_right
	if is_instance_valid(_top_left_panel):
		_top_left_base_right = _top_left_panel.offset_right
	_end_game_panel.visible = false
	if _survival_end_panel:
		_survival_end_panel.visible = false
		_survival_end_panel.return_to_menu_requested.connect(_on_return_to_menu_pressed)
		_survival_end_panel.restart_requested.connect(_on_restart_pressed)
	if _combine_button:
		_combine_button.pressed.connect(_on_combine_pressed)
	set_quest_state(false, false, false, false)
	set_toothbrushes(3, 0)
	_update_score_text(0)
	_set_score_label_color(SCORE_COLOR_DEFAULT)
	_apply_mobile_hud_layout()
	PlatformInput.touch_controls_changed.connect(_on_touch_controls_changed)
	var vp := get_viewport()
	if vp:
		vp.size_changed.connect(_apply_mobile_hud_layout)


func _exit_tree() -> void:
	if PlatformInput.touch_controls_changed.is_connected(_on_touch_controls_changed):
		PlatformInput.touch_controls_changed.disconnect(_on_touch_controls_changed)


func _on_touch_controls_changed(_enabled: bool) -> void:
	_apply_mobile_hud_layout()


func _apply_mobile_hud_layout() -> void:
	if is_instance_valid(_top_right_container):
		if PlatformInput.is_touch_controls_active():
			var insets := PlatformInput.get_safe_area_insets(get_viewport())
			# Posunout kartáčky doleva jen na mobilu, aby se nekryly s tlačítkem Pauzy (96 px + mezera)
			var shift := 124.0 + float(insets["right"])
			_top_right_container.offset_left = _top_right_base_left - shift
			_top_right_container.offset_right = _top_right_base_right - shift
		else:
			_top_right_container.offset_left = _top_right_base_left
			_top_right_container.offset_right = _top_right_base_right
	if is_instance_valid(_top_left_panel):
		_top_left_panel.offset_right = _top_left_base_right + (84.0 if PlatformInput.is_touch_controls_active() else 0.0)


func set_toothbrushes(total: int, broken: int) -> void:
	if not _toothbrush_container:
		return

	if _brush_icons.size() != total:
		for child in _toothbrush_container.get_children():
			child.queue_free()
		_brush_icons.clear()
		for i in range(total):
			var icon := TextureRect.new()
			icon.texture = TOOTHBRUSH_ICON
			icon.custom_minimum_size = toothbrush_icon_size
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_toothbrush_container.add_child(icon)
			_brush_icons.append(icon)

	# Zlomený kartáček jednoduše zmizí (zobrazí se o kartáček méně)
	var intact_count := maxi(0, total - broken)
	for i in range(total):
		_brush_icons[i].visible = i < intact_count


func set_clock_progress(_progress: float) -> void:
	# Hodiny se teď zobrazují přímo na vykukujícím mobilu
	pass


func set_score(score: int) -> void:
	var increased := score > _score_target
	var start_value := _displayed_score
	_score_target = score

	if _score_count_tween and _score_count_tween.is_valid():
		_score_count_tween.kill()

	if increased:
		_score_count_tween = create_tween().set_ignore_time_scale(true)
		_score_count_tween.set_trans(Tween.TRANS_CUBIC)
		_score_count_tween.set_ease(Tween.EASE_OUT)
		_score_count_tween.tween_method(
			func(val: float) -> void:
				_displayed_score = val
				_update_score_text(roundi(val)),
			start_value,
			float(score),
			score_count_duration
		)
		_score_count_tween.tween_callback(func() -> void:
			_displayed_score = float(score)
			_update_score_text(score)
		)

		if _score_color_tween and _score_color_tween.is_valid():
			_score_color_tween.kill()
		_set_score_label_color(SCORE_COLOR_GAIN)
		_score_color_tween = create_tween().set_ignore_time_scale(true)
		_score_color_tween.tween_interval(score_flash_hold)
		_score_color_tween.tween_method(
			_set_score_label_color,
			SCORE_COLOR_GAIN,
			SCORE_COLOR_DEFAULT,
			score_flash_fade
		)
	else:
		_displayed_score = float(score)
		_update_score_text(score)


func _update_score_text(value: int) -> void:
	if _score_label:
		_score_label.text = "%d %s" % [value, SCORE_UNIT]


func _set_score_label_color(color: Color) -> void:
	if _score_label:
		_score_label.add_theme_color_override(&"font_color", color)


func add_earned_skill(skill: SkillData) -> void:
	if not skill:
		return
	if _skills_row:
		var icon := TextureRect.new()
		icon.name = "SkillIcon_%s" % String(skill.id)
		icon.texture = skill.icon
		icon.custom_minimum_size = skill_icon_size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_STOP
		icon.tooltip_text = skill.display_name
		icon.pivot_offset = skill_icon_size * 0.5
		icon.scale = Vector2(0.3, 0.3)
		_skills_row.add_child(icon)

		var pop_tween := create_tween().set_ignore_time_scale(true)
		pop_tween.set_trans(Tween.TRANS_BACK)
		pop_tween.set_ease(Tween.EASE_OUT)
		pop_tween.tween_property(icon, "scale", Vector2.ONE, 0.32)

	if _skill_toast:
		_skill_toast.show_skill(skill)


func show_custom_toast(eyebrow: String, title: String, subtitle: String = "", icon_tex: Texture2D = null) -> void:
	if _skill_toast:
		_skill_toast.show_custom_toast(eyebrow, title, subtitle, icon_tex)


func configure_location_map(interval_count: int) -> void:
	if _location_map_bar:
		_location_map_bar.interval_count = maxi(1, interval_count)


func set_player_map_progress(progress: float) -> void:
	if _location_map_bar:
		_location_map_bar.player_progress = clampf(progress, 0.0, 1.0)


func set_level(level_name: String, _level_id: int) -> void:
	if _location_name_label:
		_location_name_label.text = level_name


func enable_restart() -> void:
	pass


func set_quest_state(has_balloon: bool, has_battery: bool, completed: bool, has_combined: bool = false, can_finish_early: bool = false) -> void:
	if completed and can_finish_early:
		_quest_label.text = "Všichni assassini vyřazeni!"
		if _deadline_label:
			_deadline_label.text = "Vrať se k Padrinu Pacatovi a ukonči kolo"
		if _quest_icon:
			_quest_icon.texture = TOOTHBRUSH_ICON
	elif completed:
		_quest_label.text = "Úkol splněn | Bonus připsán"
		if _deadline_label:
			_deadline_label.text = "Přežij do 19:00"
		if _quest_icon:
			_quest_icon.texture = TOOTHBRUSH_ICON
	elif has_combined:
		_quest_label.text = "Odnes zkombinovaný předmět Padrinu Pacatovi"
		if _deadline_label:
			_deadline_label.text = "Dokonči do 19:00"
		if _quest_icon:
			_quest_icon.texture = _get_combined_icon()
	elif has_balloon and has_battery:
		_quest_label.text = "Zkombinuj balónek s baterií"
		if _deadline_label:
			_deadline_label.text = "Dokonči do 19:00"
		if _quest_icon:
			_quest_icon.texture = _get_combined_icon()
	elif has_balloon:
		_quest_label.text = "Vyzvedni baterii u Padrina Morettiho"
		if _deadline_label:
			_deadline_label.text = "Dokonči do 19:00"
		if _quest_icon:
			_quest_icon.texture = BATTERY_ICON
	else:
		_quest_label.text = "Vyzvedni balónek u Madriny Metticulosy"
		if _deadline_label:
			_deadline_label.text = "Dokonči do 19:00"
		if _quest_icon:
			_quest_icon.texture = BALLOON_ICON

	var show_combined := has_combined and not completed
	if _balloon_icon:
		_balloon_icon.visible = has_balloon and not has_combined and not completed
	if _battery_icon:
		_battery_icon.visible = has_battery and not has_combined and not completed
	if _combined_icon:
		_combined_icon.visible = show_combined
		if show_combined and not _was_combined:
			_play_combined_pop_in()
	_was_combined = show_combined
	if _quest_items_row:
		_quest_items_row.visible = (has_balloon or has_battery or has_combined) and not completed

	_can_combine = has_balloon and has_battery and not has_combined and not completed
	if not _can_combine:
		_is_combining = false
	_refresh_combine_controls()


func set_combining_state(active: bool, progress: float = 0.0) -> void:
	_is_combining = active and _can_combine
	if _combine_progress_bar:
		_combine_progress_bar.value = clampf(progress, 0.0, 1.0)
	_refresh_combine_controls()


func set_combine_progress(progress: float) -> void:
	if _combine_progress_bar:
		_combine_progress_bar.value = clampf(progress, 0.0, 1.0)


func _refresh_combine_controls() -> void:
	var defense_panel := get_node_or_null("%DefensePanel") as Control
	var end_open: bool = (_end_game_panel != null and _end_game_panel.visible) or (_survival_end_panel != null and _survival_end_panel.visible)
	var blocked: bool = end_open or (defense_panel != null and defense_panel.visible)
	if _combine_button:
		_combine_button.visible = _can_combine and not _is_combining and not blocked
	if _combine_progress_panel:
		_combine_progress_panel.visible = _is_combining and not blocked


func _play_combined_pop_in() -> void:
	if not _combined_icon:
		return
	if _combine_pop_tween and _combine_pop_tween.is_valid():
		_combine_pop_tween.kill()
	_combined_icon.pivot_offset = _combined_icon.custom_minimum_size * 0.5
	_combined_icon.scale = Vector2(0.4, 0.4)
	_combine_pop_tween = create_tween()
	_combine_pop_tween.set_trans(Tween.TRANS_BACK)
	_combine_pop_tween.set_ease(Tween.EASE_OUT)
	_combine_pop_tween.tween_property(_combined_icon, "scale", Vector2.ONE, 0.35)


func _on_combine_pressed() -> void:
	if _can_combine and not _is_combining:
		combine_requested.emit()


func _get_combined_icon() -> Texture2D:
	if _combined_icon and _combined_icon.texture:
		return _combined_icon.texture
	return load("res://assets/misc/items_combined.png") as Texture2D


func show_defense_prompt(zone_center: float = 0.6, zone_width: float = 0.22, crit_ratio: float = 0.20) -> void:
	if _defense_feedback:
		_defense_feedback.kill()
	%DefenseLabel.text = "Klepni kamkoli | Odraz útok" if PlatformInput.is_touch_controls_active() else "[F] Odraz útok"
	%DefenseLabel.add_theme_color_override(&"font_color", Color(1.0, 0.91, 0.7, 1.0))
	var bar := %DefenseBar as DefenseBar
	if bar:
		bar.setup_zone(zone_center, zone_width, crit_ratio)
		bar.show()
	$TopLeftPanel.hide()
	if _score_panel:
		_score_panel.hide()
	if _skills_row:
		_skills_row.hide()
	if _location_map_container:
		_location_map_container.hide()
	%DefensePanel.show()
	_refresh_combine_controls()


func set_defense_progress(progress: float) -> void:
	var bar := %DefenseBar as DefenseBar
	if bar:
		bar.set_slider_pos(progress)


func finish_defense_prompt(defended: bool, is_critical: bool = false) -> void:
	if not defended:
		%DefensePanel.hide()
		return
	var bar := %DefenseBar as DefenseBar
	if bar:
		bar.show_feedback(DefenseBar.Outcome.CRITICAL if is_critical else DefenseBar.Outcome.SUCCESS)
	if is_critical:
		%DefenseLabel.text = "Kritické odražení!"
		%DefenseLabel.add_theme_color_override(&"font_color", Color(1.0, 0.88, 0.35, 1.0))
	else:
		%DefenseLabel.text = "Útok odražen"
		%DefenseLabel.add_theme_color_override(&"font_color", Color(0.68, 1.0, 0.75, 1.0))
	$TopLeftPanel.show()
	if _score_panel:
		_score_panel.show()
	if _skills_row:
		_skills_row.show()
	_defense_feedback = create_tween()
	_defense_feedback.tween_interval(0.75)
	_defense_feedback.tween_callback(func() -> void:
		%DefensePanel.hide()
		if _location_map_container and not _end_game_panel.visible:
			_location_map_container.show()
		_refresh_combine_controls()
	)


func show_end_screen(title: String, summary: String, leaderboard: String) -> void:
	_end_title_label.text = title
	_end_summary_label.text = summary
	%LeaderboardRows.text = leaderboard
	_hide_gameplay_hud_for_end()
	if _survival_end_panel:
		_survival_end_panel.hide()
	_end_game_panel.show()
	_refresh_combine_controls()
	%MainMenuButton.grab_focus()


func show_survival_end_screen(title: String, score: int, gameplay_bv: int, skill_bv: int, profile: PlayerProfile, time_bonus: int = 0) -> void:
	_hide_gameplay_hud_for_end()
	_end_game_panel.hide()
	if _survival_end_panel:
		_survival_end_panel.open(title, score, gameplay_bv, skill_bv, profile, time_bonus)
	_refresh_combine_controls()


func _hide_gameplay_hud_for_end() -> void:
	%DefensePanel.hide()
	$TopLeftPanel.hide()
	if _score_panel:
		_score_panel.hide()
	if _skills_row:
		_skills_row.hide()
	if _location_map_container:
		_location_map_container.hide()


func _on_return_to_menu_pressed() -> void:
	if get_node_or_null("/root/AudioManager"):
		AudioManager.stop_music(0.4)
		AudioManager.stop_ambient(0.4)
	var tree := get_tree()
	tree.paused = false
	tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)


func _on_restart_pressed() -> void:
	var tree := get_tree()
	if tree.reload_current_scene() == OK:
		tree.paused = false
