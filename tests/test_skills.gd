extends Node

# Run with: godot --headless --path . res://tests/test_skills.tscn

const TEST_SAVE_PATH := "user://test_skills_progress.json"
const SKILLS_PANEL_SCENE: PackedScene = preload("res://src/ui/skills_panel.tscn")
const GAME_HUD_SCENE: PackedScene = preload("res://src/ui/game_hud.tscn")
const TITLE_SCREEN_SCENE: PackedScene = preload("res://src/ui/title_screen.tscn")


func _ready() -> void:
	_run_tests.call_deferred()


func _run_tests() -> void:
	var original_save_path := GameProgress.save_path
	GameProgress.save_path = TEST_SAVE_PATH
	GameProgress.reset_progress(false)
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))

	_test_hattrick_tracker()
	_test_progress_and_persistence()
	await _test_ui_components()
	assert(load("res://src/world.tscn") != null)

	# Cleanup
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
	GameProgress.save_path = original_save_path
	GameProgress.load_from_disk(original_save_path)

	print("ALL SKILL TESTS PASSED")
	get_tree().quit(0)


func _test_hattrick_tracker() -> void:
	var tracker := MatchSkillTracker.new(10.0, 3)

	# 2 zabití nestačí
	assert(tracker.record_assassin_kill(1.0).is_empty())
	assert(tracker.record_assassin_kill(5.0).is_empty())

	# 3. zabití mimo 10s okno (1.0 -> 12.0 = 11s)
	assert(tracker.record_assassin_kill(12.0).is_empty())

	# 4. zabití v okně se 2. a 3. (5.0, 12.0, 14.5 -> 9.5s) -> Hattrick!
	var triggered := tracker.record_assassin_kill(14.5)
	assert(triggered.size() == 1 and triggered[0] == MatchSkillTracker.SKILL_HATTRICK)

	tracker.reset()
	assert(tracker.record_assassin_kill(20.0).is_empty())


func _test_progress_and_persistence() -> void:
	assert(GameProgress.get_total_skill_count() >= 1)
	assert(GameProgress.get_unlocked_count() == 0)
	assert(not GameProgress.is_skill_unlocked(&"hattrick"))

	# 1. zápas: Petr Klobása (Benedetti) získá Hattrick
	GameProgress.begin_match()
	var res1 := GameProgress.try_earn_skill(&"hattrick", "Petr Klobása", "Benedetti")
	assert(res1.get("earned", false) == true)
	assert(res1.get("is_first_unlock", false) == true)
	assert(res1.get("reward_money", 0) == 1000)
	assert(res1.get("reward_bv", 0) == 3)

	# Druhý Hattrick ve stejném zápase nesmí projít
	var res_dup := GameProgress.try_earn_skill(&"hattrick", "Petr Klobása", "Benedetti")
	assert(res_dup.get("earned", true) == false)

	# Odemknutí je uložené okamžitě, ale BV ještě není připsané před koncem zápasu
	GameProgress.load_from_disk(TEST_SAVE_PATH)
	assert(GameProgress.is_skill_unlocked(&"hattrick"))
	assert(GameProgress.get_first_achiever(&"hattrick") == "Petr Klobása")
	assert(GameProgress.get_unlocked_count() == 1)
	assert(GameProgress.get_family_bv("Benedetti") == 0)

	# Konec zápasu připíše BV rodině a uloží záznam do leaderboardu
	var committed_bv := GameProgress.commit_match_results("Petr Klobása", "Benedetti", 4900)
	assert(committed_bv == 3)
	GameProgress.load_from_disk(TEST_SAVE_PATH)
	assert(GameProgress.get_family_bv("Benedetti") == 3)
	assert(GameProgress.get_leaderboard().size() == 1)
	assert(GameProgress.get_leaderboard()[0]["player_name"] == "Petr Klobása")

	# 2. zápas: jiný hráč (Jan Novák, Ruvido) získá Hattrick -> první držitel zůstává Petr Klobása
	GameProgress.begin_match()
	var res2 := GameProgress.try_earn_skill(&"hattrick", "Jan Novák", "Ruvido")
	assert(res2.get("earned", false) == true)
	assert(res2.get("is_first_unlock", true) == false)
	assert(GameProgress.get_first_achiever(&"hattrick") == "Petr Klobása")
	assert(GameProgress.get_times_earned(&"hattrick") == 2)
	GameProgress.commit_match_results("Jan Novák", "Ruvido", 2300)
	assert(GameProgress.get_family_bv("Ruvido") == 3)
	assert(GameProgress.get_family_bv("Benedetti") == 3)

	# Neherní skill (např. budoucí Chameleon) se dá získat jen jednou a BV připíše hned
	var chameleon := SkillData.new()
	chameleon.id = &"test_chameleon"
	chameleon.display_name = "Chameleon"
	chameleon.description = "Strav čas v editoru."
	chameleon.reward_money = 0
	chameleon.reward_bv = 1
	chameleon.is_gameplay_skill = false

	var test_registry := SkillRegistry.new()
	test_registry.skills.append(GameProgress.get_skill(&"hattrick"))
	test_registry.skills.append(chameleon)
	var orig_registry := GameProgress.registry
	GameProgress.registry = test_registry

	var res_cham := GameProgress.try_earn_skill(&"test_chameleon", "Anna", "Vega")
	assert(res_cham.get("earned", false) == true)
	assert(GameProgress.get_family_bv("Vega") == 1)
	var res_cham2 := GameProgress.try_earn_skill(&"test_chameleon", "Anna", "Vega")
	assert(res_cham2.get("earned", true) == false)

	GameProgress.registry = orig_registry


func _test_ui_components() -> void:
	# Test zamčeného a odemčeného zobrazení v SkillsPanel
	GameProgress.reset_progress(true)
	var panel := SKILLS_PANEL_SCENE.instantiate() as SkillsPanel
	add_child(panel)
	await get_tree().process_frame

	assert(panel.get_node("%CounterLabel").text == "Získáno: 0 / 1")
	var locked_card := panel.get_node("%SkillsGrid").get_child(0)
	assert(locked_card.get_node("VBoxContainer/Icon").material != null)
	assert(locked_card.get_node_or_null("VBoxContainer/LockedLabel") != null)
	assert(locked_card.get_node_or_null("VBoxContainer/AchieverLabel") == null)

	GameProgress.begin_match()
	GameProgress.try_earn_skill(&"hattrick", "Petr Klobása", "Benedetti")
	panel.open_panel()
	await get_tree().process_frame

	assert(panel.get_node("%CounterLabel").text == "Získáno: 1 / 1")
	var unlocked_card := panel.get_node("%SkillsGrid").get_child(0)
	assert(unlocked_card.get_node("VBoxContainer/Icon").material == null)
	assert(unlocked_card.get_node("VBoxContainer/AchieverLabel").text == "První získal: Petr Klobása")
	panel.queue_free()

	# Test HUD ikony s tooltipem a toastem
	var hud := GAME_HUD_SCENE.instantiate() as GameHud
	add_child(hud)
	await get_tree().process_frame
	var hattrick := GameProgress.get_skill(&"hattrick")
	hud.add_earned_skill(hattrick)
	await get_tree().process_frame
	var skills_row := hud.get_node("%SkillsRow") as HBoxContainer
	assert(skills_row.get_child_count() == 1)
	var icon_node := skills_row.get_child(0) as TextureRect
	assert(icon_node.tooltip_text == "Hattrick")
	assert(hud.get_node("%SkillToast").visible)
	hud.queue_free()

	# Test TitleScreen tlačítka Skilly a otevření overlaye
	var title := TITLE_SCREEN_SCENE.instantiate()
	add_child(title)
	await get_tree().process_frame
	var skills_btn := title.get_node("%SkillsButton") as Button
	assert(skills_btn != null)
	skills_btn.pressed.emit()
	await get_tree().process_frame
	assert(title.get_node("%OverlayBackdrop").visible)
	assert(title.get_node("%SkillsPanel").visible)
	title.queue_free()
	await get_tree().process_frame
