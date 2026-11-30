extends Node

# Run with: godot --headless --path . res://tests/test_leaderboard.tscn

const TEST_SAVE_PATH := "user://test_leaderboard_progress.json"
const TEST_PROFILE_PATH := "user://test_leaderboard_profile.tres"
const LEADERBOARD_PANEL_SCENE: PackedScene = preload("res://src/ui/leaderboard_panel.tscn")
const SURVIVAL_END_SCENE: PackedScene = preload("res://src/ui/survival_end_panel.tscn")
const TITLE_SCREEN_SCENE: PackedScene = preload("res://src/ui/title_screen.tscn")


func _ready() -> void:
	_run_tests.call_deferred()


func _run_tests() -> void:
	var orig_save := GameProgress.save_path
	var orig_profile := PlayerProfile.load_or_create()
	var had_profile := ResourceLoader.exists(PlayerProfile.SAVE_PATH)
	GameProgress.save_path = TEST_SAVE_PATH
	GameProgress.reset_progress(false)
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))

	_test_data_queries()
	await _test_leaderboard_panel_ui()
	await _test_survival_end_panel_flow()
	await _test_title_screen_leaderboard_button()
	assert(load("res://src/world.tscn") != null)

	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
	if had_profile:
		orig_profile.save_to_disk()
	elif FileAccess.file_exists(PlayerProfile.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerProfile.SAVE_PATH))
	GameProgress.save_path = orig_save
	GameProgress.load_from_disk(orig_save)

	print("ALL LEADERBOARD TESTS PASSED")
	get_tree().quit(0)


func _test_data_queries() -> void:
	# Všech 12 rodin je v žebříčku i při 0 BV
	var empty_fams := GameProgress.get_sorted_family_rankings()
	assert(empty_fams.size() == 12)
	assert(empty_fams[0]["family"] == "Benedetti" and empty_fams[0]["bv"] == 0)

	# Arkádový styl: Petr Klobása hraje 2x za Benedetti, Anna 1x za Ruvido
	GameProgress.begin_match()
	GameProgress.commit_match_results("Petr Klobása", "Benedetti", 2600, 6)
	GameProgress.begin_match()
	GameProgress.commit_match_results("Anna", "Ruvido", 5200, 10)
	GameProgress.begin_match()
	GameProgress.commit_match_results("Petr Klobása", "Benedetti", 4300, 7)

	var players := GameProgress.get_sorted_player_leaderboard()
	assert(players.size() == 3)
	assert(players[0]["player_name"] == "Anna" and players[0]["score"] == 5200)
	assert(players[1]["player_name"] == "Petr Klobása" and players[1]["score"] == 4300)
	assert(players[2]["player_name"] == "Petr Klobása" and players[2]["score"] == 2600)

	var fams := GameProgress.get_sorted_family_rankings()
	assert(fams[0]["family"] == "Benedetti" and fams[0]["bv"] == 13)
	assert(fams[1]["family"] == "Ruvido" and fams[1]["bv"] == 10)

	# Detail rodiny agreguje unikátní hráče
	var ben_members := GameProgress.get_family_members("Benedetti")
	assert(ben_members.size() == 1)
	assert(ben_members[0]["player_name"] == "Petr Klobása")
	assert(ben_members[0]["total_bv"] == 13)
	assert(ben_members[0]["best_score"] == 4300)
	assert(ben_members[0]["runs"] == 2)

	# Preview pozice hráče
	var preview := GameProgress.build_player_preview_leaderboard("Nováček", "Vega", 4500, 8)
	assert(preview["rows"].size() == 4)
	assert(preview["preview_index"] == 1) # Mezi 5200 a 4300


func _test_leaderboard_panel_ui() -> void:
	var panel := LEADERBOARD_PANEL_SCENE.instantiate() as LeaderboardPanel
	add_child(panel)
	await get_tree().process_frame

	panel.open_panel(LeaderboardPanel.Tab.PLAYERS)
	await get_tree().process_frame
	var rows := panel.get_node("%RowsContainer") as VBoxContainer
	assert(rows.get_child_count() == 3)

	# Přepnutí na tabulku rodin
	panel.switch_tab(LeaderboardPanel.Tab.FAMILIES)
	await get_tree().process_frame
	assert(rows.get_child_count() == 12)

	# Rozkliknutí rodiny Benedetti zobrazí drawer s unikátními hráči
	panel.toggle_family_expanded("Benedetti")
	await get_tree().process_frame
	assert(rows.get_child_count() == 13)
	assert(rows.get_node_or_null("FamilyDrawer_Benedetti") != null)

	panel.queue_free()
	await get_tree().process_frame


func _test_survival_end_panel_flow() -> void:
	var end_panel := SURVIVAL_END_SCENE.instantiate() as SurvivalEndPanel
	add_child(end_panel)
	await get_tree().process_frame

	var profile := PlayerProfile.new()
	profile.player_name = "TestHráč"
	profile.family = "Vega"

	# Otevřít 1. krok (Vega má 0 BV, dostane 20 BV -> skočí na 1. místo před Benedetti s 13 BV!)
	GameProgress.begin_match()
	GameProgress.try_earn_skill(&"hattrick", "TestHráč", "Vega") # +3 BV ze skillu
	end_panel.open("Kolo dokončeno v 18:40!", 6000, 17, 3, profile, 1000)
	await get_tree().process_frame

	assert(end_panel.get_node("%StepConfirm").visible)
	assert("časový bonus +1000 A$" in end_panel.get_node("%ScoreSummaryLabel").text)
	assert(not end_panel.get_node("%StepFamilyAnim").visible)
	assert(end_panel.get_node("%PreviewRows").get_child_count() == 4)

	# Změna jména před potvrzením
	var name_input := end_panel.get_node("%NameInput") as LineEdit
	name_input.text = "Karel Veliký"
	name_input.text_changed.emit("Karel Veliký")
	await get_tree().process_frame

	# Potvrdit -> přepne na 2. krok a spustí animaci rodin
	end_panel.confirm_and_commit()
	await get_tree().process_frame

	assert(not end_panel.get_node("%StepConfirm").visible)
	assert(end_panel.get_node("%StepFamilyAnim").visible)
	assert(end_panel.is_animating())
	# Vega dostala 17 + 3 = 20 BV -> 1. místo -> spustil se Růžový šál (+1 BV, +200 A$) = 21 BV!
	assert(GameProgress.is_skill_unlocked(MatchSkillTracker.SKILL_RUZOVY_SAL))
	assert(GameProgress.get_family_bv("Vega") == 21)

	# Přeskočení animace klávesou
	end_panel.skip_animation()
	await get_tree().process_frame

	assert(not end_panel.is_animating())
	assert(end_panel.get_node("%EndButtons").visible)
	var vega_row := end_panel.get_node("%AnimCanvas/AnimFamilyRow_Vega") as PanelContainer
	assert(is_equal_approx(vega_row.position.y, 0.0)) # Vega je nyní 1. nahoře!

	end_panel.queue_free()
	await get_tree().process_frame


func _test_title_screen_leaderboard_button() -> void:
	var title := TITLE_SCREEN_SCENE.instantiate()
	add_child(title)
	await get_tree().process_frame
	var lb_btn := title.get_node("%LeaderboardButton") as Button
	assert(lb_btn != null)
	lb_btn.pressed.emit()
	await get_tree().process_frame
	assert(title.get_node("%OverlayBackdrop").visible)
	assert(title.get_node("%LeaderboardPanel").visible)
	title.queue_free()
	await get_tree().process_frame
