class_name GameHud
extends CanvasLayer

const TOOTHBRUSH_ICON: Texture2D = preload("res://assets/misc/toothbrush.png")
const BALLOON_ICON: Texture2D = preload("res://assets/misc/baloon.png")
const BATTERY_ICON: Texture2D = preload("res://assets/misc/aaa_batery.png")

@export var toothbrush_icon_size: Vector2 = Vector2(128, 128)

@onready var _quest_icon: TextureRect = %QuestIcon
@onready var _quest_label: Label = %QuestLabel
@onready var _deadline_label: Label = %DeadlineLabel
@onready var _quest_items_row: HBoxContainer = %QuestItemsRow
@onready var _balloon_icon: TextureRect = %BalloonIcon
@onready var _battery_icon: TextureRect = %BatteryIcon
@onready var _toothbrush_container: HBoxContainer = %ToothbrushContainer
@onready var _location_map_container: Control = %LocationMapContainer
@onready var _location_map_bar: LocationMapBar = %LocationMapBar
@onready var _location_name_label: Label = %LocationNameLabel
@onready var _end_game_panel: Control = %EndGamePanel
@onready var _end_title_label: Label = %EndTitleLabel
@onready var _end_summary_label: Label = %EndSummaryLabel

var _brush_icons: Array[TextureRect] = []
var _defense_feedback: Tween


func _ready() -> void:
	_end_game_panel.visible = false
	set_quest_state(false, false, false)
	set_toothbrushes(3, 0)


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


func set_score(_score: int) -> void:
	pass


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


func set_quest_state(has_balloon: bool, has_battery: bool, completed: bool) -> void:
	if completed:
		_quest_label.text = "Úkol splněn | Bonus připsán"
		if _deadline_label:
			_deadline_label.text = "Přežij do 19:00"
		if _quest_icon:
			_quest_icon.texture = TOOTHBRUSH_ICON
	elif has_balloon and has_battery:
		_quest_label.text = "Odnes balónek a baterii Padrinu Pacatovi"
		if _deadline_label:
			_deadline_label.text = "Dokonči do 19:00"
		if _quest_icon:
			_quest_icon.texture = BATTERY_ICON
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

	if _balloon_icon:
		_balloon_icon.visible = has_balloon
	if _battery_icon:
		_battery_icon.visible = has_battery
	if _quest_items_row:
		_quest_items_row.visible = has_balloon or has_battery


func show_defense_prompt() -> void:
	if _defense_feedback:
		_defense_feedback.kill()
	%DefenseLabel.text = "[F] Odraz útok"
	set_defense_progress(1.0)
	$TopLeftPanel.hide()
	if _location_map_container:
		_location_map_container.hide()
	%DefenseTime.show()
	%DefensePanel.show()


func set_defense_progress(progress: float) -> void:
	%DefenseTime.value = progress


func finish_defense_prompt(defended: bool) -> void:
	if not defended:
		%DefensePanel.hide()
		return
	%DefenseTime.hide()
	%DefenseLabel.text = "Útok odražen"
	$TopLeftPanel.show()
	_defense_feedback = create_tween()
	_defense_feedback.tween_interval(0.75)
	_defense_feedback.tween_callback(func() -> void:
		%DefensePanel.hide()
		if _location_map_container and not _end_game_panel.visible:
			_location_map_container.show()
	)


func show_end_screen(title: String, summary: String, leaderboard: String) -> void:
	_end_title_label.text = title
	_end_summary_label.text = summary
	%LeaderboardRows.text = leaderboard
	%DefensePanel.hide()
	$TopLeftPanel.hide()
	if _location_map_container:
		_location_map_container.hide()
	_end_game_panel.show()
	%PlayAgain.grab_focus()


func _on_restart_pressed() -> void:
	var tree := get_tree()
	if tree.reload_current_scene() == OK:
		tree.paused = false
