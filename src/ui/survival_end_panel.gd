class_name SurvivalEndPanel
extends ColorRect

signal return_to_menu_requested
signal restart_requested

const ROW_HEIGHT: float = 48.0
const ROW_GAP: float = 4.0
const ROW_STRIDE: float = ROW_HEIGHT + ROW_GAP

@export_group("Audio (UI SFX)")
@export var sfx_confirm: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/confirm.wav")
@export var sfx_select: AudioStream = preload("res://assets/sfx/ui/01_Core_Interaction/select.wav")

@onready var _step_confirm: VBoxContainer = %StepConfirm
@onready var _title_label: Label = %TitleLabel
@onready var _score_summary_label: Label = %ScoreSummaryLabel
@onready var _name_input: LineEdit = %NameInput
@onready var _family_option: OptionButton = %FamilyOption
@onready var _preview_scroll: ScrollContainer = %PreviewScroll
@onready var _preview_rows: VBoxContainer = %PreviewRows
@onready var _confirm_button: Button = %ConfirmButton

@onready var _step_family_anim: VBoxContainer = %StepFamilyAnim
@onready var _skip_hint_label: Label = %SkipHintLabel
@onready var _anim_scroll: ScrollContainer = %AnimScroll
@onready var _anim_canvas: Control = %AnimCanvas
@onready var _end_buttons: HBoxContainer = %EndButtons
@onready var _main_menu_button: Button = %MainMenuButton
@onready var _play_again_button: Button = %PlayAgainButton
@onready var _end_skill_toast: SkillToast = %EndSkillToast

var _profile: PlayerProfile = null
var _score: int = 0
var _gameplay_bv: int = 0
var _skill_bv: int = 0
var _total_bv: int = 0
var _confirmed: bool = false

var _is_animating: bool = false
var _anim_tween: Tween = null
var _target_family: String = ""
var _after_rows: Array[Dictionary] = []
var _row_nodes: Dictionary = {} # family_name -> Dictionary { panel, rank_label, bv_label, delta_label }


func _ready() -> void:
	visible = false
	_populate_family_options()
	_name_input.text_changed.connect(_on_preview_inputs_changed)
	_family_option.item_selected.connect(_on_family_option_selected)
	_confirm_button.pressed.connect(confirm_and_commit)
	_main_menu_button.pressed.connect(func() -> void: return_to_menu_requested.emit())
	_play_again_button.pressed.connect(func() -> void: restart_requested.emit())


func _input(event: InputEvent) -> void:
	if not visible or not _is_animating:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		skip_animation()


func open(title: String, score: int, gameplay_bv: int, skill_bv: int, profile: PlayerProfile, time_bonus: int = 0) -> void:
	_profile = profile if profile else PlayerProfile.load_or_create()
	_score = score
	_gameplay_bv = maxi(0, gameplay_bv)
	_skill_bv = maxi(0, skill_bv)
	_total_bv = _gameplay_bv + _skill_bv
	_confirmed = false
	_is_animating = false
	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()

	_title_label.text = title
	if time_bonus > 0:
		_score_summary_label.text = "Skóre: %d A$ (časový bonus +%d A$)   |   Body vlivu: +%d BV" % [_score, time_bonus, _total_bv]
	else:
		_score_summary_label.text = "Skóre: %d A$   |   Body vlivu: +%d BV" % [_score, _total_bv]

	var saved_name := _profile.player_name.strip_edges()
	_name_input.text = "" if (saved_name.is_empty() or saved_name == PlayerProfile.DEFAULT_NAME) else saved_name
	_select_family_option(_profile.family)

	_step_confirm.visible = true
	_step_family_anim.visible = false
	visible = true

	_refresh_player_preview()
	_confirm_button.grab_focus()


func confirm_and_commit() -> void:
	if _confirmed:
		return
	_confirmed = true

	var entered_name := _name_input.text.strip_edges()
	var final_name := PlayerProfile.DEFAULT_NAME if entered_name.is_empty() else entered_name
	var final_family := _get_selected_family()

	if _profile:
		_profile.player_name = final_name
		_profile.family = final_family
		_profile.save_to_disk()

	if sfx_confirm and get_node_or_null("/root/AudioManager"):
		AudioManager.play_sfx(sfx_confirm, 0.0, 0.03)

	var before_rows := GameProgress.get_sorted_family_rankings()
	var committed_bv := GameProgress.commit_match_results(final_name, final_family, _score, _gameplay_bv)
	var check_rows := GameProgress.get_sorted_family_rankings()
	if not check_rows.is_empty() and str(check_rows[0]["family"]) == final_family and int(check_rows[0]["bv"]) > 0:
		var sal_res := GameProgress.try_award_leaderboard_skill(MatchSkillTracker.SKILL_RUZOVY_SAL, final_name, final_family)
		if sal_res.get("earned", false):
			committed_bv += int(sal_res.get("reward_bv", 0))
			if _end_skill_toast:
				_end_skill_toast.show_skill(sal_res["skill"])
	_total_bv = committed_bv
	_after_rows = GameProgress.get_sorted_family_rankings()
	_target_family = final_family

	_step_confirm.visible = false
	_step_family_anim.visible = true
	_start_family_animation(before_rows, _after_rows, final_family, committed_bv)


func skip_animation() -> void:
	if not _is_animating:
		return
	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()
	_apply_final_family_state()
	_finish_family_animation()


func is_animating() -> bool:
	return _is_animating


func _populate_family_options() -> void:
	_family_option.clear()
	for fam in GameProgress.FAMILIES:
		_family_option.add_item(fam)


func _select_family_option(family_name: String) -> void:
	var idx := 0
	for i in range(_family_option.item_count):
		if _family_option.get_item_text(i) == family_name:
			idx = i
			break
	if _family_option.item_count > 0:
		_family_option.select(idx)


func _get_selected_family() -> String:
	if _family_option.selected >= 0 and _family_option.selected < _family_option.item_count:
		return _family_option.get_item_text(_family_option.selected)
	return GameProgress.FAMILIES[0] if not GameProgress.FAMILIES.is_empty() else ""


func _on_preview_inputs_changed(_new_text: String) -> void:
	_refresh_player_preview()


func _on_family_option_selected(_index: int) -> void:
	if sfx_select and get_node_or_null("/root/AudioManager"):
		AudioManager.play_sfx(sfx_select, -2.0, 0.04)
	_refresh_player_preview()


func _refresh_player_preview() -> void:
	if not _preview_rows:
		return
	for child in _preview_rows.get_children():
		_preview_rows.remove_child(child)
		child.queue_free()

	var preview_name := _name_input.text.strip_edges()
	if preview_name.is_empty():
		preview_name = PlayerProfile.DEFAULT_NAME
	var preview_family := _get_selected_family()

	var data := GameProgress.build_player_preview_leaderboard(preview_name, preview_family, _score, _total_bv)
	var rows: Array = data["rows"]
	var preview_index: int = int(data["preview_index"])

	for i in range(rows.size()):
		var entry: Dictionary = rows[i]
		var is_preview: bool = bool(entry.get("is_preview", false))
		var panel := PanelContainer.new()
		panel.name = "PreviewRow_%d" % i
		panel.custom_minimum_size = Vector2(0, ROW_HEIGHT)
		panel.add_theme_stylebox_override(&"panel", LeaderboardPanel.create_zebra_row_style(i % 2 == 0, is_preview))

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override(&"separation", 12)
		panel.add_child(hbox)

		var rank_color := Color(1.0, 0.88, 0.42, 1.0) if is_preview else (Color(0.98, 0.82, 0.42, 1.0) if i < 3 else Color(0.84, 0.88, 0.90, 1.0))
		hbox.add_child(_make_label("%d." % (i + 1), 64, HORIZONTAL_ALIGNMENT_CENTER, false, rank_color))
		hbox.add_child(_make_label(str(entry.get("player_name", "")), 0, HORIZONTAL_ALIGNMENT_LEFT, true, Color(1.0, 1.0, 1.0, 1.0)))
		hbox.add_child(_make_label(str(entry.get("family", "")), 190, HORIZONTAL_ALIGNMENT_LEFT, false, Color(0.74, 0.86, 0.90, 1.0)))
		hbox.add_child(_make_label("%d A$" % int(entry.get("score", 0)), 150, HORIZONTAL_ALIGNMENT_RIGHT, false, Color(0.42, 0.95, 0.56, 1.0)))

		_preview_rows.add_child(panel)

	call_deferred("_center_preview_on_index", preview_index)


func _center_preview_on_index(index: int) -> void:
	if not _preview_scroll:
		return
	var target_y := float(index) * ROW_STRIDE - (_preview_scroll.size.y - ROW_HEIGHT) * 0.5
	var vbar := _preview_scroll.get_v_scroll_bar()
	var max_scroll := maxf(0.0, vbar.max_value - vbar.page) if vbar else 0.0
	_preview_scroll.scroll_vertical = roundi(clampf(target_y, 0.0, max_scroll))


func _start_family_animation(before_rows: Array[Dictionary], after_rows: Array[Dictionary], family: String, gained_bv: int) -> void:
	for child in _anim_canvas.get_children():
		_anim_canvas.remove_child(child)
		child.queue_free()
	_row_nodes.clear()

	_anim_canvas.custom_minimum_size = Vector2(0, float(before_rows.size()) * ROW_STRIDE)

	var before_index_by_fam: Dictionary = {}
	var before_bv_by_fam: Dictionary = {}
	var after_index_by_fam: Dictionary = {}
	var after_bv_by_fam: Dictionary = {}

	for i in range(before_rows.size()):
		var f := str(before_rows[i]["family"])
		before_index_by_fam[f] = i
		before_bv_by_fam[f] = int(before_rows[i]["bv"])

	for i in range(after_rows.size()):
		var f := str(after_rows[i]["family"])
		after_index_by_fam[f] = i
		after_bv_by_fam[f] = int(after_rows[i]["bv"])

	for i in range(before_rows.size()):
		var f := str(before_rows[i]["family"])
		var bv := int(before_rows[i]["bv"])
		var is_target := f == family

		var panel := PanelContainer.new()
		panel.name = "AnimFamilyRow_%s" % f
		panel.anchor_left = 0.0
		panel.anchor_right = 1.0
		panel.offset_left = 0.0
		panel.offset_right = 0.0
		panel.offset_top = float(i) * ROW_STRIDE
		panel.offset_bottom = panel.offset_top + ROW_HEIGHT
		panel.custom_minimum_size = Vector2(0, ROW_HEIGHT)
		panel.z_index = 2 if is_target else 0
		panel.add_theme_stylebox_override(&"panel", LeaderboardPanel.create_zebra_row_style(i % 2 == 0, is_target))

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override(&"separation", 12)
		panel.add_child(hbox)

		var rank_lbl := _make_label("%d." % (i + 1), 64, HORIZONTAL_ALIGNMENT_CENTER, false, Color(0.98, 0.82, 0.42, 1.0) if i < 3 else Color(0.84, 0.88, 0.90, 1.0))
		var fam_lbl := _make_label(f, 0, HORIZONTAL_ALIGNMENT_LEFT, true, Color(1.0, 1.0, 1.0, 1.0))
		var delta_lbl := _make_label("+%d BV" % gained_bv, 120, HORIZONTAL_ALIGNMENT_RIGHT, false, Color(0.38, 0.96, 0.50, 1.0))
		delta_lbl.visible = false
		delta_lbl.modulate.a = 0.0
		var bv_lbl := _make_label("%d BV" % bv, 130, HORIZONTAL_ALIGNMENT_RIGHT, false, Color(0.98, 0.84, 0.42, 1.0))

		hbox.add_child(rank_lbl)
		hbox.add_child(fam_lbl)
		hbox.add_child(delta_lbl)
		hbox.add_child(bv_lbl)
		_anim_canvas.add_child(panel)

		_row_nodes[f] = {
			"panel": panel,
			"rank_label": rank_lbl,
			"bv_label": bv_lbl,
			"delta_label": delta_lbl,
		}

	var start_idx := int(before_index_by_fam.get(family, 0))
	var end_idx := int(after_index_by_fam.get(family, start_idx))
	call_deferred("_scroll_anim_to_index", start_idx)

	_is_animating = true
	_skip_hint_label.visible = true
	_end_buttons.visible = false

	if _anim_tween and _anim_tween.is_valid():
		_anim_tween.kill()

	_anim_tween = create_tween().set_ignore_time_scale(true)
	_anim_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)

	# Fáze 1: Zobrazení +BV a přičtení k aktuálnímu skóre rodiny
	if gained_bv > 0 and _row_nodes.has(family):
		var target_rec: Dictionary = _row_nodes[family]
		var delta_lbl: Label = target_rec["delta_label"]
		var bv_lbl: Label = target_rec["bv_label"]
		var old_bv: int = int(before_bv_by_fam.get(family, 0))
		var new_bv: int = int(after_bv_by_fam.get(family, old_bv + gained_bv))

		_anim_tween.tween_callback(func() -> void:
			delta_lbl.visible = true
			delta_lbl.modulate.a = 0.0
		)
		_anim_tween.tween_property(delta_lbl, "modulate:a", 1.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_anim_tween.tween_interval(0.55)
		_anim_tween.tween_method(
			func(val: float) -> void:
				bv_lbl.text = "%d BV" % roundi(val),
			float(old_bv),
			float(new_bv),
			0.65
		).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_anim_tween.parallel().tween_property(delta_lbl, "modulate:a", 0.0, 0.45).set_delay(0.25)
		_anim_tween.tween_callback(func() -> void:
			bv_lbl.text = "%d BV" % new_bv
			delta_lbl.visible = false
		)
		_anim_tween.tween_interval(0.2)
	else:
		_anim_tween.tween_interval(0.35)

	# Fáze 2: Plynulé přeskládání pořadí rodin
	_anim_tween.tween_callback(func() -> void:
		for i in range(after_rows.size()):
			var f := str(after_rows[i]["family"])
			if not _row_nodes.has(f):
				continue
			var rec: Dictionary = _row_nodes[f]
			var rank_lbl: Label = rec["rank_label"]
			var panel: PanelContainer = rec["panel"]
			rank_lbl.text = "%d." % (i + 1)
			rank_lbl.add_theme_color_override(&"font_color", Color(0.98, 0.82, 0.42, 1.0) if i < 3 else Color(0.84, 0.88, 0.90, 1.0))
			panel.add_theme_stylebox_override(&"panel", LeaderboardPanel.create_zebra_row_style(i % 2 == 0, f == family))
	)

	var reorder_parallel := _anim_tween.set_parallel(true)
	for i in range(after_rows.size()):
		var f := str(after_rows[i]["family"])
		if not _row_nodes.has(f):
			continue
		var panel: PanelContainer = _row_nodes[f]["panel"]
		reorder_parallel.tween_property(panel, "position:y", float(i) * ROW_STRIDE, 0.72).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

	if end_idx != start_idx:
		reorder_parallel.tween_callback(_scroll_anim_to_index.bind(end_idx))

	_anim_tween.chain().tween_callback(_finish_family_animation)


func _apply_final_family_state() -> void:
	for i in range(_after_rows.size()):
		var f := str(_after_rows[i]["family"])
		var bv := int(_after_rows[i]["bv"])
		if not _row_nodes.has(f):
			continue
		var rec: Dictionary = _row_nodes[f]
		var panel: PanelContainer = rec["panel"]
		var rank_lbl: Label = rec["rank_label"]
		var bv_lbl: Label = rec["bv_label"]
		var delta_lbl: Label = rec["delta_label"]

		panel.position.y = float(i) * ROW_STRIDE
		panel.add_theme_stylebox_override(&"panel", LeaderboardPanel.create_zebra_row_style(i % 2 == 0, f == _target_family))
		rank_lbl.text = "%d." % (i + 1)
		rank_lbl.add_theme_color_override(&"font_color", Color(0.98, 0.82, 0.42, 1.0) if i < 3 else Color(0.84, 0.88, 0.90, 1.0))
		bv_lbl.text = "%d BV" % bv
		delta_lbl.visible = false

		if f == _target_family:
			call_deferred("_scroll_anim_to_index", i)


func _finish_family_animation() -> void:
	_is_animating = false
	_skip_hint_label.visible = false
	_end_buttons.visible = true
	_main_menu_button.grab_focus()


func _scroll_anim_to_index(index: int) -> void:
	if not _anim_scroll:
		return
	var target_y := float(index) * ROW_STRIDE - (_anim_scroll.size.y - ROW_HEIGHT) * 0.5
	var vbar := _anim_scroll.get_v_scroll_bar()
	var max_scroll := maxf(0.0, vbar.max_value - vbar.page) if vbar else 0.0
	_anim_scroll.scroll_vertical = roundi(clampf(target_y, 0.0, max_scroll))


func _make_label(text: String, min_width: int, align: HorizontalAlignment, expand: bool, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	if min_width > 0:
		lbl.custom_minimum_size = Vector2(min_width, 0)
	if expand:
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.add_theme_font_size_override(&"font_size", 20)
	lbl.add_theme_color_override(&"font_color", color)
	return lbl
