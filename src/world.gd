extends Node3D

const DEFENSE_NORMAL_DURATION_MS := 1100
const DEFENSE_RUSH_DURATION_MS := 650
const DEFENSE_NORMAL_ZONE_WIDTH := 0.22
const DEFENSE_RUSH_ZONE_WIDTH := 0.15
const DEFENSE_CRIT_RATIO := 0.20
const DEFENSE_ZONE_MIN_CENTER := 0.35
const DEFENSE_ZONE_MAX_CENTER := 0.85
const DEFENSE_TIME_SCALE := 0.18
const DON_CONTRACT_COST := 400
const DON_BOUNTY_BONUS_SCORE := 1000
const DON_BOUNTY_BONUS_BV := 2
const RIVAL_DON_PENALTY := -1000
const STANDIN_PADRINO_NAMES: Array[String] = [
	"Padrino Sornione",
	"Padrino Regare",
	"Padrino Silenzio",
	"Padrino Vecchio",
]
const STANDIN_PADRINO_HAT: PackedScene = preload("res://assets/hair/bowler_hat.tscn")
const STANDIN_PADRINO_FACE: Texture2D = preload("res://assets/faces/face13.png")
const COUNTDOWN_OVERLAY_SCENE: PackedScene = preload("res://src/ui/countdown_overlay.tscn")

@export var appearance_pool: AppearancePool = preload("res://src/characters/default_appearance_pool.tres")
@export var total_assassins: int = 8
@export var quest_assassins: int = 4

@export_group("Match Rules (18:00 - 19:00)")
@export var match_duration_seconds: float = 300.0
@export var max_toothbrushes: int = 3
@export var score_assassin_kill: int = 1300
@export var score_civilian_penalty: int = -50
@export var score_quest_bonus: int = 3000
@export var score_time_bonus_per_minute_per_kill: int = 25
@export var bv_assassin_kill: int = 3
@export var bv_per_victim_kill: int = 1
@export var bv_quest_bonus: int = 4

@export_group("Skills")
@export var hattrick_window_seconds: float = 10.0
@export var jednim_vrzem_window_seconds: float = 4.0
@export var la_vendetta_window_seconds: float = 10.0
@export var edge_kill_buffer: float = 2.0

@export_group("Camera")
@export var camera_half_width: float = 6.0
@export var camera_smooth_speed: float = 6.0
@export var zoom_focus_y_offset: float = 1.05
@export var list_zoom_factor: float = 0.65
@export var list_zoom_duration: float = 0.35
@export var list_zoom_x_offset: float = 0.9
@export var lean_zoom_factor: float = 0.78
@export var lean_zoom_duration: float = 0.35
@export var assassinate_zoom_factor: float = 0.65
@export var assassinate_focus_y_offset: float = 1.05
@export var assassinate_zoom_return_duration: float = 0.32
@export var assassinate_time_scale: float = 0.25
@export var combine_duration: float = 3.5
@export var combine_zoom_factor: float = 0.6
@export var combine_zoom_duration: float = 0.35

@export_group("Defense (Odrážení útoků)")
@export var defense_normal_duration_ms: int = DEFENSE_NORMAL_DURATION_MS
@export var defense_rush_duration_ms: int = DEFENSE_RUSH_DURATION_MS
@export_range(0.05, 0.5, 0.01) var defense_normal_zone_width: float = DEFENSE_NORMAL_ZONE_WIDTH
@export_range(0.05, 0.5, 0.01) var defense_rush_zone_width: float = DEFENSE_RUSH_ZONE_WIDTH
@export_range(0.05, 0.5, 0.01) var defense_crit_ratio: float = DEFENSE_CRIT_RATIO
@export var crit_stun_duration: float = 1.5

@export_group("Audio (Hudba & SFX)")
@export var background_music: AudioStream
@export var sfx_assassin_tag: AudioStream = preload("res://assets/audio/sfx_assassin_tag.tres")
@export var sfx_brush_break: AudioStream = preload("res://assets/sfx/sfx/vaultbroken.mp3")
@export var sfx_quest_progress: AudioStream = preload("res://assets/audio/sfx_quest_progress.tres")
@export var sfx_combine_start: AudioStream = preload("res://assets/sfx/sfx/item_in.mp3")
@export var sfx_combine_complete: AudioStream = preload("res://assets/audio/sfx_quest_progress.tres")
@export var sfx_quest_complete: AudioStream = preload("res://assets/sfx/sfx/logo sparkle.mp3")
@export var sfx_list_toggle: AudioStream = preload("res://assets/sfx/sfx/quickSwap.mp3")
@export var sfx_list_close: AudioStream = preload("res://assets/sfx/sfx/quickSwapClose.mp3")
@export var sfx_player_killed: AudioStream = preload("res://assets/sfx/sfx/KO.mp3")
@export var sfx_defense_start: AudioStream = preload("res://assets/sfx/sfx/sharpen.mp3")
@export var sfx_defense_success: AudioStream = preload("res://assets/sfx/sfx/shield_up.mp3")
@export var sfx_defense_crit: AudioStream = preload("res://assets/sfx/ui/02_Feedback/success.wav")
@export var sfx_orloj_launch: AudioStream = preload("res://assets/sfx/sfx/boost_start.mp3")
@export var sfx_marble_collect: AudioStream = preload("res://assets/sfx/sfx/vaultElevDingHigh.mp3")
@export var sfx_bounty_kill: AudioStream = preload("res://assets/sfx/sfx/logo sparkle.mp3")
@export var sfx_victory: AudioStream = preload("res://assets/sfx/sfx/tv_applause.mp3")
@export var sfx_defeat: AudioStream = preload("res://assets/sfx/sfx/ghost_fizzle_lose.mp3")

@onready var _player: Player = $Player
@onready var _player_camera: Camera3D = $Player/Camera3D
@onready var _director: OffScreenDirector = $OffScreenDirector
@onready var _lane_system: LaneSystem = get_node_or_null("LaneSystem") as LaneSystem
@onready var _active_npcs_container: Node3D = $ActiveNpcs
@onready var _levels_root: Node3D = $Levels
@onready var _assassin_list_ui: AssassinListUI = $AssassinListUI
@onready var _game_hud: GameHud = $GameHud
@onready var _pause_menu: PauseMenu = get_node_or_null("PauseMenu") as PauseMenu
@onready var _brno_orloj: BrnoOrloj = get_node_or_null("Levels/Level2/Pero") as BrnoOrloj
@onready var _salina_foreground: SalinaForeground = get_node_or_null("Levels/Level2/SalinaForeground") as SalinaForeground

var assassins: Array[CharacterData] = []
var reserved_signatures: Dictionary = {}

var _levels: Array[LevelZone] = []
var _active_zone: LevelZone = null
var _world_min_x: float = -15.0
var _world_max_x: float = 75.0
var _camera_base_offset: Vector3 = Vector3.ZERO
var _camera_base_size: float = 6.8
var _camera_zoom_tween: Tween = null
var _is_list_open: bool = false
var _is_leaning: bool = false
var _is_combining: bool = false
var _combine_elapsed: float = 0.0
var _is_assassinating: bool = false
var _assassinate_progress: float = 0.0
var _assassinate_target: Node3D = null
var _assassinate_start_cam_pos: Vector3 = Vector3.ZERO

var _elapsed_time: float = 0.0
var _score: int = 0
var _player_assassin_kills: int = 0
var _kill_bv: int = 0
var _quest_bv: int = 0
var _broken_toothbrushes: int = 0
var _quest_completed: bool = false
var _match_ended: bool = false
var _defense_attacker: NpcBase
var _defense_start_ms: int = 0
var _defense_deadline_ms: int = 0
var _defense_window_ms: int = DEFENSE_NORMAL_DURATION_MS
var _defense_zone_center: float = 0.6
var _defense_zone_width: float = DEFENSE_NORMAL_ZONE_WIDTH
var last_defense_result: Dictionary = {}
var _normal_time_scale: float = 1.0
var _player_profile: PlayerProfile = null
var _skill_tracker: MatchSkillTracker = null
var _mobile_controls_overlay: MobileControlsOverlay = null
var _dons_enabled: bool = true
var _all_dons_by_family: Dictionary = {} # family (String) -> CharacterData
var _active_bounty_id: StringName = &""
var _bounty_locked_by_npc_steal: bool = false


func _ready() -> void:
	for child in _levels_root.get_children():
		if child is LevelZone:
			_levels.append(child)
	_levels.sort_custom(func(a: LevelZone, b: LevelZone) -> bool: return a.level_id < b.level_id)

	if not _levels.is_empty():
		_world_min_x = _levels[0].min_x + 0.6
		_world_max_x = _levels[-1].max_x - 0.6

	if not _lane_system:
		_lane_system = LaneSystem.new()
		_lane_system.name = "LaneSystem"
		add_child(_lane_system)

	for node in get_tree().get_nodes_in_group(&"safe_objects"):
		var safe_obj := node as SafeObject
		if safe_obj:
			safe_obj.align_to_lane_system(_lane_system)

	if _player:
		_player.set_lane_system(_lane_system, 0)

	if _player_camera:
		_camera_base_offset = _player_camera.position
		_camera_base_size = _player_camera.size
		_player_camera.top_level = true
		_player_camera.global_position = _player.global_position + _camera_base_offset

	_director.npc_died.connect(_on_npc_died)
	_director.quest_npc_interacted.connect(_on_quest_npc_interacted)
	_director.don_interacted.connect(_on_don_interacted)
	_director.rival_don_attacked.connect(_on_rival_don_attacked)
	_director.level_activated.connect(_on_level_activated)
	_player.defense_requested.connect(_start_defense)
	_player.killed_by_assassin.connect(_on_player_killed)
	_player.lean_state_changed.connect(_on_player_lean_state_changed)
	_player.interaction_started.connect(_on_player_interaction_started)
	_player.interaction_progress_changed.connect(_on_player_interaction_progress_changed)
	_player.interaction_cancelled.connect(_on_player_interaction_ended)
	_player.interaction_completed.connect(_on_player_interaction_completed)
	if _assassin_list_ui:
		_assassin_list_ui.list_visibility_changed.connect(_on_assassin_list_visibility_changed)
	if _game_hud:
		_game_hud.combine_requested.connect(_start_combining)
	if _pause_menu:
		_pause_menu.can_pause_callback = _can_pause_match
	if _brno_orloj:
		var level2_zone: LevelZone = null
		for z in _levels:
			if z.level_id == 1:
				level2_zone = z
				break
		_brno_orloj.setup_world_refs(_player, _lane_system, level2_zone)
		_brno_orloj.balloon_tied.connect(_on_orloj_balloon_tied)
		_brno_orloj.launched.connect(_on_orloj_launched)
		_brno_orloj.marble_collected.connect(_on_orloj_marble_collected)
	if _salina_foreground:
		var svobodak_zone: LevelZone = null
		for z in _levels:
			if z.level_id == 1:
				svobodak_zone = z
				break
		_salina_foreground.setup_world_refs(_player, svobodak_zone)

	_mobile_controls_overlay = MobileControlsOverlay.new()
	_mobile_controls_overlay.name = "MobileControlsOverlay"
	add_child(_mobile_controls_overlay)
	_mobile_controls_overlay.setup(_player, _pause_menu, _assassin_list_ui)

	_start_match()


func _can_pause_match() -> bool:
	return not _match_ended and _defense_deadline_ms == 0 and is_processing()


func _start_match() -> void:
	set_process(false)
	# Vzhled z úpravy postavy; žádný assassin ani civilista nesmí vypadat stejně jako hráč.
	_player_profile = PlayerProfile.load_or_create()
	_player_assassin_kills = 0
	_kill_bv = 0
	_quest_bv = 0
	_active_bounty_id = &""
	_bounty_locked_by_npc_steal = false
	_all_dons_by_family.clear()
	var game_settings := GameSettings.load_or_create()
	_apply_gameplay_settings(game_settings)
	if _player:
		_player.can_finish_match_early = false
	_skill_tracker = MatchSkillTracker.new(hattrick_window_seconds, 3)
	_skill_tracker.jednim_vrzem_window_seconds = jednim_vrzem_window_seconds
	_skill_tracker.la_vendetta_window_seconds = la_vendetta_window_seconds
	_skill_tracker.edge_kill_buffer = edge_kill_buffer
	_skill_tracker.total_levels_required = maxi(1, _levels.size())
	GameProgress.begin_match()
	var custom_appearance := _player_profile.get_play_appearance(appearance_pool)
	CharacterGenerator.use_real_photos = _player_profile.use_real_photos and custom_appearance != null
	var player_reserved: Dictionary = {}
	if custom_appearance:
		player_reserved[custom_appearance.get_signature()] = true
	assassins = CharacterGenerator.generate_assassins(
		appearance_pool,
		total_assassins,
		quest_assassins,
		maxi(1, _levels.size()),
		player_reserved
	)
	reserved_signatures = CharacterGenerator.collect_reserved_signatures(assassins)

	if _player and _player.visuals:
		var player_appearance := (
			custom_appearance
			if custom_appearance
			else CharacterGenerator.generate_civilian_appearance(appearance_pool, reserved_signatures)
		)
		reserved_signatures[player_appearance.get_signature()] = true
		_player.visuals.appearance = player_appearance

	var all_dons: Array[CharacterData] = []
	var spawned_dons: Array[Dictionary] = []
	if _dons_enabled:
		all_dons = _build_all_dons_data(reserved_signatures)
		spawned_dons = _select_spawned_dons(all_dons)

	var to_bake: Array[CharacterData] = []
	to_bake.append_array(assassins)
	to_bake.append_array(all_dons)
	await PortraitBaker.bake_portraits(self, to_bake)

	if _assassin_list_ui:
		_assassin_list_ui.set_assassins(assassins)
		_assassin_list_ui.set_dons(all_dons, _dons_enabled)
		_assassin_list_ui.set_bounty_target(&"")

	if _game_hud:
		_game_hud.set_toothbrushes(max_toothbrushes, _broken_toothbrushes)
		_game_hud.configure_location_map(_levels.size())

	_director.initialize(
		_levels,
		assassins,
		appearance_pool,
		reserved_signatures,
		_active_npcs_container,
		_player.global_position.z,
		_lane_system
	)
	_director.initialize_dons(
		spawned_dons,
		_can_declare_don_contract,
		_get_don_contract_unavailable_reason
	)

	var start_zone := _director.get_zone_for_x(_player.global_position.x)
	if start_zone:
		_director.activate_level(start_zone.level_id)
	_update_hud_location_map()

	if background_music and (not _active_zone or not _active_zone.music_override):
		AudioManager.play_music(background_music)

	_run_intro_countdown()


func _run_intro_countdown() -> void:
	_player.set_movement_locked(true)
	if _mobile_controls_overlay:
		_mobile_controls_overlay.set_gameplay_blocked(true)
	if _assassin_list_ui:
		_assassin_list_ui.set_input_locked(true)
	_director.set_active_npcs_intro_frozen(true)

	var layer := CanvasLayer.new()
	layer.name = "CountdownLayer"
	layer.layer = 10
	add_child(layer)

	var overlay := COUNTDOWN_OVERLAY_SCENE.instantiate() as CountdownOverlay
	layer.add_child(overlay)
	overlay.countdown_finished.connect(func() -> void:
		layer.queue_free()
		_on_intro_countdown_finished()
	)
	overlay.play_countdown()


func _on_intro_countdown_finished() -> void:
	if _match_ended:
		return
	_player.set_intro_marker_visible(false)
	_player.set_movement_locked(false)
	if _mobile_controls_overlay:
		_mobile_controls_overlay.set_gameplay_blocked(false)
	if _assassin_list_ui:
		_assassin_list_ui.set_input_locked(false)
	_director.set_active_npcs_intro_frozen(false)
	_director.scatter_starting_quest_assassins()
	_game_hud.enable_restart()
	set_process(true)


func _physics_process(delta: float) -> void:
	if _match_ended or _defense_deadline_ms != 0:
		return

	# Omezení pohybu hráče na celkovou šířku 3 levelů
	_player.global_position.x = clampf(_player.global_position.x, _world_min_x, _world_max_x)

	# Detekce přechodu hráče do jiného levelu
	var zone := _director.get_zone_for_x(_player.global_position.x)
	if zone and zone.level_id != _director.active_level_id:
		_director.activate_level(zone.level_id)

	_update_hud_location_map()
	_update_camera_clamp(delta)


func _process(delta: float) -> void:
	if _match_ended:
		return
	if _defense_deadline_ms != 0:
		if not is_instance_valid(_defense_attacker) or _defense_attacker.state == NpcBase.State.DEAD:
			_finish_defense({"outcome": DefenseBar.Outcome.SUCCESS, "defended": true, "is_critical": false})
			return
		var now_ms := Time.get_ticks_msec()
		if now_ms >= _defense_deadline_ms:
			var timeout_result := DefenseBar.evaluate_timing(1.0, _defense_zone_center, _defense_zone_width, defense_crit_ratio)
			timeout_result["outcome"] = DefenseBar.Outcome.FAIL
			timeout_result["defended"] = false
			timeout_result["is_critical"] = false
			_game_hud.set_defense_progress(1.0)
			_finish_defense(timeout_result)
		else:
			var progress := clampf(float(now_ms - _defense_start_ms) / float(maxi(1, _defense_window_ms)), 0.0, 1.0)
			_game_hud.set_defense_progress(progress)
		return
	if _is_combining:
		_combine_elapsed += delta
		var combine_progress := clampf(_combine_elapsed / maxf(0.1, combine_duration), 0.0, 1.0)
		if _game_hud:
			_game_hud.set_combine_progress(combine_progress)
		if _combine_elapsed >= combine_duration:
			_finish_combining()
	_update_match_clock(delta)


func _input(event: InputEvent) -> void:
	if _defense_deadline_ms == 0:
		return
	get_viewport().set_input_as_handled()
	var triggered: bool = false
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		triggered = key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_F
	elif event is InputEventScreenTouch:
		triggered = (event as InputEventScreenTouch).pressed
	elif PlatformInput.is_touch_controls_active() and event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		triggered = mb.device != InputEvent.DEVICE_ID_EMULATION and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if triggered:
		var now_ms := Time.get_ticks_msec()
		var progress := clampf(float(now_ms - _defense_start_ms) / float(maxi(1, _defense_window_ms)), 0.0, 1.0)
		_game_hud.set_defense_progress(progress)
		var result := DefenseBar.evaluate_timing(progress, _defense_zone_center, _defense_zone_width, defense_crit_ratio)
		_finish_defense(result)


func _exit_tree() -> void:
	if _defense_deadline_ms != 0 or _is_assassinating:
		Engine.time_scale = _normal_time_scale


func _sync_time_scale() -> void:
	if _defense_deadline_ms != 0:
		Engine.time_scale = _normal_time_scale * DEFENSE_TIME_SCALE
	elif _is_assassinating:
		Engine.time_scale = _normal_time_scale * assassinate_time_scale
	else:
		Engine.time_scale = _normal_time_scale


func _start_defense(attacker: NpcBase) -> void:
	if _match_ended or _defense_deadline_ms != 0:
		if attacker != _defense_attacker and attacker.visuals:
			attacker.visuals.cancel_attack_windup()
		return
	if _is_combining:
		_cancel_combining(false)
	_defense_attacker = attacker
	_defense_window_ms = defense_rush_duration_ms if attacker.is_rush_attack else defense_normal_duration_ms
	_defense_zone_width = defense_rush_zone_width if attacker.is_rush_attack else defense_normal_zone_width
	var min_center := maxf(DEFENSE_ZONE_MIN_CENTER, _defense_zone_width * 0.5 + 0.05)
	var max_center := minf(DEFENSE_ZONE_MAX_CENTER, 1.0 - _defense_zone_width * 0.5 - 0.04)
	_defense_zone_center = randf_range(min_center, maxf(min_center, max_center))
	_defense_start_ms = Time.get_ticks_msec()
	_defense_deadline_ms = _defense_start_ms + _defense_window_ms
	_sync_time_scale()
	_player.set_movement_locked(true)
	if _mobile_controls_overlay:
		_mobile_controls_overlay.set_gameplay_blocked(true)
	_assassin_list_ui.hide()
	$InteractionIndicator.hide()
	attacker.set_physics_process(false)
	if attacker.visuals:
		attacker.visuals.play_attack_windup(_player, _player_camera.global_position.z - 2.0)
	var focus_x := lerpf(attacker.global_position.x, _player.global_position.x, 0.35)
	var focus_y := lerpf(attacker.global_position.y, _player.global_position.y, 0.5) + zoom_focus_y_offset
	var tween := _zoom_camera(_camera_base_size * 0.48, 0.28)
	tween.parallel().tween_property(_player_camera, "global_position:x", focus_x, 0.28)
	tween.parallel().tween_property(_player_camera, "global_position:y", focus_y, 0.28)
	AudioManager.play_sfx(sfx_defense_start, -1.0, 0.04)
	_game_hud.show_defense_prompt(_defense_zone_center, _defense_zone_width, defense_crit_ratio)


func _finish_defense(result: Dictionary) -> void:
	last_defense_result = result
	var attacker := _defense_attacker
	var attacker_active := is_instance_valid(attacker) and attacker.state != NpcBase.State.DEAD
	var defended := bool(result.get("defended", false)) or not attacker_active or _player.is_safe_from_attack()
	var is_critical := defended and bool(result.get("is_critical", false))
	_defense_attacker = null
	_defense_start_ms = 0
	_defense_deadline_ms = 0
	_sync_time_scale()
	_game_hud.finish_defense_prompt(defended, is_critical)
	if attacker_active:
		attacker.set_physics_process(true)
		if defended:
			attacker.on_attack_defended(crit_stun_duration if is_critical else 0.0)
		elif attacker.visuals:
			attacker.visuals.play_attack(_player)

	if defended:
		AudioManager.play_sfx(sfx_defense_success, -1.0, 0.05)
		if is_critical and sfx_defense_crit:
			AudioManager.play_sfx(sfx_defense_crit, 0.0, 0.03)
		if _skill_tracker and attacker_active:
			var attacker_id: StringName = attacker.character_data.id if attacker.character_data else &""
			for skill_id in _skill_tracker.record_defense_success(attacker_id, _elapsed_time):
				_award_gameplay_skill(skill_id)
		_assassin_list_ui.set_input_locked(false)
		_assassin_list_ui.show()
		$InteractionIndicator.show()
		if _mobile_controls_overlay:
			_mobile_controls_overlay.set_gameplay_blocked(false)
		_on_assassin_list_visibility_changed(_is_list_open)
	else:
		_player.on_killed_by_assassin(attacker)


func _on_assassin_list_visibility_changed(is_open: bool) -> void:
	_is_list_open = is_open
	if is_open and _skill_tracker:
		_skill_tracker.record_mobile_opened()
	_player.set_movement_locked(is_open or _is_combining)
	var list_sfx := sfx_list_toggle if is_open else (sfx_list_close if sfx_list_close else sfx_list_toggle)
	AudioManager.play_sfx(list_sfx, -3.0, 0.04)
	_update_resting_zoom(list_zoom_duration)


func _on_player_lean_state_changed(is_leaning: bool) -> void:
	_is_leaning = is_leaning
	if _defense_deadline_ms == 0 and not _is_assassinating and not _is_list_open and not _is_combining:
		_update_resting_zoom(lean_zoom_duration)


func _start_combining() -> void:
	if _match_ended or _defense_deadline_ms != 0 or _is_combining or _is_assassinating:
		return
	if not _player or not _player.is_alive:
		return
	if not (_player.has_balloon and _player.has_battery) or _player.has_combined_item or _quest_completed:
		return

	_is_combining = true
	_combine_elapsed = 0.0
	if _assassin_list_ui:
		_assassin_list_ui.set_input_locked(true)
	_player.set_combining(true)
	_player.set_movement_locked(true)
	_update_resting_zoom(combine_zoom_duration)
	if sfx_combine_start:
		AudioManager.play_sfx(sfx_combine_start, -2.0, 0.04)
	if _game_hud:
		_game_hud.set_combining_state(true, 0.0)


func _finish_combining() -> void:
	if not _is_combining:
		return
	_is_combining = false
	_combine_elapsed = 0.0
	_player.has_combined_item = true
	_player.set_combining(false)
	_player.set_movement_locked(false)
	if _assassin_list_ui:
		_assassin_list_ui.set_input_locked(false)
	_update_resting_zoom(combine_zoom_duration)
	if sfx_combine_complete:
		AudioManager.play_sfx(sfx_combine_complete)
	if _game_hud:
		_game_hud.set_combining_state(false, 0.0)
		_game_hud.set_quest_state(_player.has_balloon, _player.has_battery, _quest_completed, _player.has_combined_item)


func _cancel_combining(restore_controls: bool = true) -> void:
	if not _is_combining:
		return
	_is_combining = false
	_combine_elapsed = 0.0
	if _player:
		_player.set_combining(false)
	if _game_hud:
		_game_hud.set_combining_state(false, 0.0)
	if restore_controls:
		if _player:
			_player.set_movement_locked(_is_list_open)
		if _assassin_list_ui:
			_assassin_list_ui.set_input_locked(false)
		_update_resting_zoom(combine_zoom_duration)


func _update_resting_zoom(duration: float) -> void:
	if not _player_camera:
		return
	var target_size := _camera_base_size
	if _is_combining:
		target_size = _camera_base_size * combine_zoom_factor
	elif _is_list_open:
		target_size = _camera_base_size * list_zoom_factor
	elif _is_leaning:
		target_size = _camera_base_size * lean_zoom_factor
	_zoom_camera(target_size, duration)


func _zoom_camera(target_size: float, duration: float) -> Tween:
	if _camera_zoom_tween and _camera_zoom_tween.is_valid():
		_camera_zoom_tween.kill()

	_camera_zoom_tween = create_tween().set_ignore_time_scale(true)
	_camera_zoom_tween.set_trans(Tween.TRANS_CUBIC)
	_camera_zoom_tween.set_ease(Tween.EASE_OUT)
	_camera_zoom_tween.tween_property(_player_camera, "size", target_size, duration)
	return _camera_zoom_tween


func _on_player_interaction_started(target: InteractableNpc, kind: InteractableNpc.InteractionKind) -> void:
	if kind != InteractableNpc.InteractionKind.ASSASSINATE:
		return
	if _camera_zoom_tween and _camera_zoom_tween.is_valid():
		_camera_zoom_tween.kill()
	_is_assassinating = true
	_assassinate_progress = 0.0
	_assassinate_target = target.get_character_root() if target else null
	if _player_camera:
		_assassinate_start_cam_pos = _player_camera.global_position
	_sync_time_scale()


func _on_player_interaction_progress_changed(progress: float, kind: InteractableNpc.InteractionKind) -> void:
	if not _is_assassinating or kind != InteractableNpc.InteractionKind.ASSASSINATE:
		return
	_assassinate_progress = clampf(progress, 0.0, 1.0)


func _on_player_interaction_completed(_target: InteractableNpc, kind: InteractableNpc.InteractionKind) -> void:
	if kind == InteractableNpc.InteractionKind.ASSASSINATE:
		_on_player_interaction_ended()


func _on_player_interaction_ended() -> void:
	if not _is_assassinating:
		return
	_is_assassinating = false
	_assassinate_progress = 0.0
	_assassinate_target = null
	_sync_time_scale()

	if not _player_camera or _is_list_open:
		return
	if _camera_zoom_tween and _camera_zoom_tween.is_valid():
		_camera_zoom_tween.kill()
	_camera_zoom_tween = create_tween().set_ignore_time_scale(true)
	_camera_zoom_tween.set_trans(Tween.TRANS_CUBIC)
	_camera_zoom_tween.set_ease(Tween.EASE_OUT)
	_camera_zoom_tween.tween_property(_player_camera, "size", _camera_base_size, assassinate_zoom_return_duration)


func _update_camera_clamp(delta: float) -> void:
	if not _active_zone or not _player_camera:
		return

	if _is_assassinating and not _is_list_open:
		# Kubická ease-out křivka: rychlý dramatický nástup na oběť, ke konci zpomaluje
		var eased := 1.0 - pow(1.0 - _assassinate_progress, 3.0)
		_player_camera.size = lerpf(_camera_base_size, _camera_base_size * assassinate_zoom_factor, eased)

		if is_instance_valid(_assassinate_target):
			var victim_pos := _assassinate_target.global_position
			var cam_pos := _player_camera.global_position
			cam_pos.x = lerpf(_assassinate_start_cam_pos.x, victim_pos.x, eased)
			cam_pos.y = lerpf(_assassinate_start_cam_pos.y, victim_pos.y + assassinate_focus_y_offset, eased)
			_player_camera.global_position = cam_pos
		return

	var target_world_x: float
	var target_world_y: float
	if _is_combining:
		target_world_x = _player.global_position.x
		target_world_y = _player.global_position.y + zoom_focus_y_offset
	elif _is_list_open:
		target_world_x = _player.global_position.x + list_zoom_x_offset
		target_world_y = _player.global_position.y + zoom_focus_y_offset
	elif _is_leaning:
		target_world_x = _player.global_position.x
		target_world_y = _player.global_position.y + zoom_focus_y_offset
	else:
		var min_cam_x := _active_zone.min_x + camera_half_width
		var max_cam_x := _active_zone.max_x - camera_half_width
		target_world_x = (
			(_active_zone.min_x + _active_zone.max_x) * 0.5
			if min_cam_x > max_cam_x
			else clampf(_player.global_position.x, min_cam_x, max_cam_x)
		)
		target_world_y = _player.global_position.y + _camera_base_offset.y

	var weight := 1.0 - exp(-camera_smooth_speed * delta)
	var pos := _player_camera.global_position
	pos.x = lerpf(pos.x, target_world_x, weight)
	pos.y = lerpf(pos.y, target_world_y, weight)
	pos.z = _camera_base_offset.z
	_player_camera.global_position = pos


func _update_match_clock(delta: float) -> void:
	_elapsed_time += delta
	var progress := clampf(_elapsed_time / maxf(1.0, match_duration_seconds), 0.0, 1.0)
	if _game_hud:
		_game_hud.set_clock_progress(progress)
	if _assassin_list_ui:
		_assassin_list_ui.set_clock_progress(progress)

	if _elapsed_time >= match_duration_seconds:
		if _skill_tracker:
			var use_photos := _player_profile != null and _player_profile.use_real_photos
			for skill_id in _skill_tracker.evaluate_survival_skills(
				_quest_completed,
				_player_assassin_kills,
				assassins.size(),
				use_photos,
				false,
				_elapsed_time,
				match_duration_seconds,
				_is_playing_as_don(),
				_has_most_kills_of_all_assassins()
			):
				_award_gameplay_skill(skill_id)
		AudioManager.play_sfx(sfx_victory, -1.0, 0.0)
		_end_match("Přežil jsi do 19:00!", "Tvoje konečné skóre: %d A$" % _score, null, true)


func _update_hud_location_map() -> void:
	if not _game_hud or not _player or _levels.is_empty():
		return
	var zone_index := _levels.find(_active_zone)
	if zone_index < 0:
		var fallback_zone := _director.get_zone_for_x(_player.global_position.x)
		zone_index = _levels.find(fallback_zone)
	if zone_index < 0:
		zone_index = 0
	var zone := _levels[zone_index]
	var zone_width := maxf(0.001, zone.max_x - zone.min_x)
	var local_t := clampf((_player.global_position.x - zone.min_x) / zone_width, 0.0, 1.0)
	var total_progress := (float(zone_index) + local_t) / float(_levels.size())
	_game_hud.set_player_map_progress(total_progress)


func _on_level_activated(zone: LevelZone) -> void:
	_active_zone = zone
	if _salina_foreground:
		_salina_foreground.set_level_active(zone.level_id)
	if _game_hud:
		_game_hud.set_level(zone.level_name, zone.level_id)
	if _player:
		_player.set_footstep_stream(zone.footstep_stream)
	AudioManager.play_ambient(zone.ambient_stream)
	AudioManager.set_ambient_oneshots(zone.ambient_oneshots)
	if zone.music_override:
		AudioManager.play_music(zone.music_override)
	elif background_music:
		AudioManager.play_music(background_music)


func _on_npc_died(npc: NpcBase, killer: Node3D) -> void:
	if npc.character_data and npc.character_data.is_assassin and _assassin_list_ui:
		_assassin_list_ui.mark_assassin_dead(npc.character_data.id)

	var is_bounty_target := npc.character_data != null and _active_bounty_id != &"" and npc.character_data.id == _active_bounty_id
	var points := score_assassin_kill if npc.is_assassin else score_civilian_penalty
	if killer == _player:
		AudioManager.play_sfx(sfx_assassin_tag if npc.is_assassin else sfx_brush_break)
		if is_bounty_target and sfx_bounty_kill:
			AudioManager.play_sfx(sfx_bounty_kill, 0.0, 0.03)
		_add_score(points)
		if npc.visuals:
			if is_bounty_target:
				npc.visuals.show_score_popup(points + DON_BOUNTY_BONUS_SCORE, Color(1.0, 0.86, 0.28, 1.0))
			else:
				npc.visuals.show_score_popup(points)
		if npc.is_assassin:
			_player_assassin_kills += 1
			var victim_kills := npc.character_data.kill_count if npc.character_data else 0
			_kill_bv += bv_assassin_kill + victim_kills * bv_per_victim_kill
		if npc.is_assassin and _skill_tracker:
			var kill_zone := _director.get_zone_for_x(npc.global_position.x)
			var kill_level_id := kill_zone.level_id if kill_zone else (_active_zone.level_id if _active_zone else 0)
			var kill_ctx := {
				"level_id": kill_level_id,
				"victim_x": npc.global_position.x,
				"world_min_x": _world_min_x,
				"world_max_x": _world_max_x,
				"victim_id": npc.character_data.id if npc.character_data else &"",
				"is_top_killer_witch_hunt": _is_witch_hunt_target(npc.character_data),
				"quest_completed": _quest_completed,
				"killed_all_assassins": assassins.size() > 0 and _player_assassin_kills >= assassins.size(),
			}
			for skill_id in _skill_tracker.record_assassin_kill(_elapsed_time, kill_ctx):
				_award_gameplay_skill(skill_id)
		if not npc.is_assassin:
			_broken_toothbrushes += 1
			_game_hud.set_toothbrushes(max_toothbrushes, _broken_toothbrushes)
			if _broken_toothbrushes >= max_toothbrushes:
				_award_gameplay_skill(MatchSkillTracker.SKILL_DARWINOVA_CENA)
				AudioManager.play_sfx(sfx_defeat, -1.0, 0.0)
				_end_match("Zlomil jsi všechny kartáčky!", "Omylem jsi vyřadil %d civilisty.\nKonečné skóre: %d A$" % [_broken_toothbrushes, _score])
	elif killer is NpcBase and killer.character_data and killer.character_data.is_assassin:
		killer.character_data.has_killed = true
		killer.character_data.kill_count += 1
		killer.character_data.kill_score += points
		if _assassin_list_ui:
			_assassin_list_ui.refresh_list()

	if npc.character_data and _active_bounty_id != &"" and npc.character_data.id == _active_bounty_id:
		_resolve_bounty_death(npc, killer)

	if npc.is_assassin and not _match_ended:
		_refresh_early_finish_state()


func _resolve_player_family() -> String:
	if _player_profile:
		var fam := _player_profile.family.strip_edges()
		if GameProgress.FAMILIES.has(fam):
			return fam
	return GameProgress.FAMILIES[0]


func _apply_gameplay_settings(settings: GameSettings) -> void:
	if not settings:
		return
	_dons_enabled = settings.dons_enabled
	match_duration_seconds = float(maxi(1, settings.match_duration_minutes) * 60)
	total_assassins = maxi(1, settings.assassin_count)
	quest_assassins = mini(quest_assassins, total_assassins)
	if _director:
		_director.assassin_aggression_mode = settings.assassin_aggression
	match settings.parry_difficulty:
		GameSettings.ParryDifficulty.BAMBINO:
			defense_normal_duration_ms = 1500
			defense_rush_duration_ms = 950
			defense_normal_zone_width = 0.45
			defense_rush_zone_width = 0.32
		GameSettings.ParryDifficulty.MAFIA_BOSS:
			defense_normal_duration_ms = 750
			defense_rush_duration_ms = 480
			defense_normal_zone_width = 0.11
			defense_rush_zone_width = 0.08
		_:
			defense_normal_duration_ms = DEFENSE_NORMAL_DURATION_MS
			defense_rush_duration_ms = DEFENSE_RUSH_DURATION_MS
			defense_normal_zone_width = DEFENSE_NORMAL_ZONE_WIDTH
			defense_rush_zone_width = DEFENSE_RUSH_ZONE_WIDTH


func _is_playing_as_don() -> bool:
	return _player_profile != null and _player_profile.use_real_photos and RealPhotos.is_don_photo_key(_player_profile.photo_name)


func _has_most_kills_of_all_assassins() -> bool:
	if _player_assassin_kills <= 0:
		return false
	for assassin in assassins:
		if assassin and assassin.kill_count >= _player_assassin_kills:
			return false
	return true


func _build_all_dons_data(used_signatures: Dictionary) -> Array[CharacterData]:
	var families := GameProgress.FAMILIES.duplicate()
	families.sort_custom(func(a: String, b: String) -> bool:
		var bv_a := GameProgress.get_family_bv(a)
		var bv_b := GameProgress.get_family_bv(b)
		if bv_a != bv_b:
			return bv_a > bv_b
		return a.nocasecmp_to(b) < 0
	)

	var result: Array[CharacterData] = []
	for fam in families:
		var data := CharacterData.new()
		data.id = StringName("don_" + fam.to_lower())
		data.display_name = RealPhotos.get_don_display_name(fam)
		data.is_assassin = false
		data.is_alive = true
		var don_key := RealPhotos.get_don_photo_key(fam)
		if CharacterGenerator.use_real_photos and RealPhotos.has_photo(don_key):
			var app := RealPhotos.make_don_appearance(fam)
			if appearance_pool and not appearance_pool.clothing_colors.is_empty():
				app.clothing_color = appearance_pool.clothing_colors.pick_random()
			data.appearance = app
		else:
			var app := CharacterGenerator.generate_civilian_appearance(appearance_pool, used_signatures)
			app.gender = CharacterAppearance.Gender.FEMALE if RealPhotos.is_donna_family(fam) else CharacterAppearance.Gender.MALE
			app.don_family_prop = fam
			data.appearance = app
		used_signatures[data.appearance.get_signature()] = true
		_all_dons_by_family[fam] = data
		result.append(data)
	return result


func _select_spawned_dons(_all_dons: Array[CharacterData]) -> Array[Dictionary]:
	var player_fam := _resolve_player_family()
	var player_don_fam := ""
	if _player_profile and _player_profile.use_real_photos and RealPhotos.is_don_photo_key(_player_profile.photo_name):
		player_don_fam = RealPhotos.get_don_family_from_photo_key(_player_profile.photo_name)

	var spawned: Array[Dictionary] = []
	var rival_families: Array[String] = []
	for fam in GameProgress.FAMILIES:
		if fam == player_fam:
			var data := _make_standin_padrino_data(fam) if fam == player_don_fam else (_all_dons_by_family.get(fam) as CharacterData)
			if data:
				spawned.append({"family": fam, "data": data, "is_player_family": true})
		else:
			rival_families.append(fam)

	rival_families.shuffle()
	var rival_count := mini(rival_families.size(), randi_range(2, 4))
	for i in range(rival_count):
		var fam := rival_families[i]
		var data := _make_standin_padrino_data(fam) if fam == player_don_fam else (_all_dons_by_family.get(fam) as CharacterData)
		if data:
			spawned.append({"family": fam, "data": data, "is_player_family": false})
	return spawned


func _make_standin_padrino_data(fam: String) -> CharacterData:
	var data := CharacterData.new()
	data.id = StringName("standin_padrino_" + fam.to_lower())
	data.display_name = STANDIN_PADRINO_NAMES.pick_random()
	data.is_assassin = false
	data.is_alive = true
	var app := CharacterAppearance.new()
	app.gender = CharacterAppearance.Gender.MALE
	app.face_texture = STANDIN_PADRINO_FACE
	app.headwear_scene = STANDIN_PADRINO_HAT
	app.skin_color = Color(0.92, 0.75, 0.62, 1.0)
	app.clothing_color = Color(0.18, 0.18, 0.22, 1.0)
	data.appearance = app
	return data


func _get_living_assassins() -> Array[CharacterData]:
	var living: Array[CharacterData] = []
	for a in assassins:
		if a and a.is_alive:
			living.append(a)
	return living


func _can_declare_don_contract() -> bool:
	return (
		not _match_ended
		and _active_bounty_id == &""
		and not _bounty_locked_by_npc_steal
		and _score >= DON_CONTRACT_COST
		and not _get_living_assassins().is_empty()
	)


func _get_don_contract_unavailable_reason() -> String:
	if _active_bounty_id != &"":
		return "Úkladná vražda již aktivní"
	if _bounty_locked_by_npc_steal:
		return "Poslední cíl zabil někdo jiný"
	if _score < DON_CONTRACT_COST:
		return "Nedostatek A$ (potřeba %d A$)" % DON_CONTRACT_COST
	if _get_living_assassins().is_empty():
		return "Žádný živý cíl"
	return ""


func _on_don_interacted(_don: NpcBase, actor: Node3D) -> void:
	if actor != _player or not _can_declare_don_contract():
		return
	var living := _get_living_assassins()
	if living.is_empty():
		return
	var target: CharacterData = living.pick_random()
	_add_score(-DON_CONTRACT_COST)
	_active_bounty_id = target.id
	if _assassin_list_ui:
		_assassin_list_ui.set_bounty_target(_active_bounty_id)
	if sfx_quest_progress:
		AudioManager.play_sfx(sfx_quest_progress, 0.0, 0.04)
	if _game_hud:
		_game_hud.show_custom_toast("ÚKLADNÁ VRAŽDA", target.display_name, "+%d A$ | +%d BV" % [DON_BOUNTY_BONUS_SCORE, DON_BOUNTY_BONUS_BV], target.portrait)


func _on_rival_don_attacked(don: NpcBase, actor: Node3D) -> void:
	if actor != _player:
		return
	_add_score(RIVAL_DON_PENALTY)
	if don and don.visuals:
		don.visuals.show_score_popup(RIVAL_DON_PENALTY)
	if sfx_brush_break:
		AudioManager.play_sfx(sfx_brush_break, -1.0, 0.04)


func _resolve_bounty_death(npc: NpcBase, killer: Node3D) -> void:
	_active_bounty_id = &""
	if _assassin_list_ui:
		_assassin_list_ui.set_bounty_target(&"")

	if killer == _player:
		_add_score(DON_BOUNTY_BONUS_SCORE)
		_kill_bv += DON_BOUNTY_BONUS_BV
		var fam := _resolve_player_family()
		var unlock_res := GameProgress.record_don_contract_completed(fam, CharacterGenerator.use_real_photos)
		if bool(unlock_res.get("unlocked", false)):
			var don_data := _all_dons_by_family.get(fam) as CharacterData
			var don_name := don_data.display_name if don_data else RealPhotos.get_don_display_name(fam)
			var don_icon: Texture2D = don_data.portrait if don_data else null
			if _game_hud:
				_game_hud.show_custom_toast("DON ODEMČEN!", don_name, "Nová hratelná postava", don_icon)
			if GameProgress.default_skill_sfx:
				AudioManager.play_sfx(GameProgress.default_skill_sfx, 0.0, 0.02)
	elif killer is NpcBase and killer.character_data and killer.character_data.is_assassin:
		killer.character_data.kill_score += DON_BOUNTY_BONUS_SCORE
		_bounty_locked_by_npc_steal = true
	else:
		_bounty_locked_by_npc_steal = true



func _on_quest_npc_interacted(_npc: QuestNpc, actor: Node3D, role: QuestNpc.Role) -> void:
	if actor != _player:
		return

	match role:
		QuestNpc.Role.MADRINA_METTICULOSA:
			if not _player.has_balloon:
				_player.has_balloon = true
				AudioManager.play_sfx(sfx_quest_progress)
		QuestNpc.Role.PADRINO_MORETTI:
			if _player.has_balloon and not _player.has_battery:
				_player.has_battery = true
				AudioManager.play_sfx(sfx_quest_progress)
		QuestNpc.Role.PADRINO_PACATO:
			if _player.has_combined_item and not _quest_completed:
				_quest_completed = true
				_quest_bv = bv_quest_bonus
				_player.has_balloon = false
				_player.has_battery = false
				_player.has_combined_item = false
				AudioManager.play_sfx(sfx_quest_complete if sfx_quest_complete else sfx_quest_progress, 0.0, 0.0)
				_add_score(score_quest_bonus)
				for skill_id in _skill_tracker.record_quest_completed(_elapsed_time, match_duration_seconds):
					_award_gameplay_skill(skill_id)
				if _are_all_assassins_dead():
					_finish_match_early()
					return
			elif _quest_completed and _are_all_assassins_dead():
				_finish_match_early()
				return

	_refresh_early_finish_state()


func _on_player_killed(attacker: Node3D, death_animation: Tween) -> void:
	AudioManager.play_sfx(sfx_player_killed)
	var player_gender := (
		_player.visuals.appearance.gender
		if _player and _player.visuals and _player.visuals.appearance
		else CharacterAppearance.Gender.MALE
	)
	var player_mark_pos := Vector3(
		_player.global_position.x,
		_player.global_position.y,
		_player.visuals.global_position.z if _player.visuals else _player.global_position.z
	)
	_director.spawn_death_mark(player_mark_pos, "Ty", true, player_gender, _player.current_lane)

	var killer_name := "neznámý assassin"
	var killer_is_female := false
	if attacker is NpcBase:
		if not attacker.display_name.is_empty():
			killer_name = attacker.display_name
		if attacker.appearance and attacker.appearance.gender == CharacterAppearance.Gender.FEMALE:
			killer_is_female = true
	if attacker is NpcBase and attacker.character_data and attacker.character_data.is_assassin:
		attacker.character_data.has_killed = true
		attacker.character_data.kill_score += score_assassin_kill

	var end_title := "Byla jsi zabita" if player_gender == CharacterAppearance.Gender.FEMALE else "Byl jsi zabit"
	var got_you := "Dostala tě" if killer_is_female else "Dostal tě"
	_end_match(end_title, "%s %s.\nKonečné skóre: %d" % [got_you, killer_name, _score], death_animation)


func _format_leaderboard() -> String:
	var ranking: Array[Dictionary] = [{"name": "Ty", "score": _score}]
	for assassin in assassins:
		if assassin.has_killed:
			var score := assassin.kill_score
			if assassin.quest_stage == CharacterData.QuestStage.COMPLETED:
				score += score_quest_bonus
			ranking.append({"name": assassin.display_name, "score": score})
	ranking.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["score"] == b["score"]:
			return a["name"] < b["name"]
		return a["score"] > b["score"]
	)

	var rows := PackedStringArray()
	for i in range(ranking.size()):
		var entry := ranking[i]
		rows.append("%d. %s — %d" % [i + 1, entry["name"], entry["score"]])
	return "\n".join(rows)


func _add_score(delta_score: int) -> void:
	_score += delta_score
	if _game_hud:
		_game_hud.set_score(_score)


func _award_gameplay_skill(skill_id: StringName) -> void:
	var player_name := _player_profile.get_effective_name() if _player_profile else PlayerProfile.DEFAULT_NAME
	var family := _player_profile.family if _player_profile else ""
	var result := GameProgress.try_earn_skill(skill_id, player_name, family)
	if not result.get("earned", false):
		return
	var skill: SkillData = result["skill"]
	if skill.reward_money != 0:
		_add_score(skill.reward_money)
	if _game_hud:
		_game_hud.add_earned_skill(skill)


func _is_witch_hunt_target(victim_data: CharacterData) -> bool:
	if not victim_data or _elapsed_time < match_duration_seconds * 0.5:
		return false
	if victim_data.kill_count < 2:
		return false
	var max_kills := victim_data.kill_count
	for assassin in assassins:
		if assassin and (assassin.is_alive or assassin == victim_data):
			if assassin.kill_count > max_kills:
				return false
	return true


func _are_all_assassins_dead() -> bool:
	if assassins.is_empty():
		return false
	for assassin in assassins:
		if assassin and assassin.is_alive:
			return false
	return true


func _refresh_early_finish_state() -> void:
	var ready := _quest_completed and _are_all_assassins_dead()
	if _player:
		_player.can_finish_match_early = ready
	if _game_hud and _player:
		_game_hud.set_quest_state(_player.has_balloon, _player.has_battery, _quest_completed, _player.has_combined_item, ready)
	if _brno_orloj and _player:
		_brno_orloj.sync_interactable_state(_quest_completed, _player.has_balloon)


func _on_orloj_balloon_tied(_count: int, _max_count: int) -> void:
	if _player:
		_player.has_balloon = false
	if sfx_quest_progress:
		AudioManager.play_sfx(sfx_quest_progress, -1.0, 0.05)
	_refresh_early_finish_state()


func _on_orloj_launched() -> void:
	if sfx_orloj_launch:
		AudioManager.play_sfx(sfx_orloj_launch, -1.0, 0.04)


func _on_orloj_marble_collected(value: int) -> void:
	_add_score(value)
	if sfx_marble_collect:
		AudioManager.play_sfx(sfx_marble_collect, -6.0, 0.14)


func _compute_early_finish_time_bonus() -> Dictionary:
	var progress := clampf(_elapsed_time / maxf(1.0, match_duration_seconds), 0.0, 1.0)
	var elapsed_minutes := clampi(floori(progress * 60.0), 0, 59)
	var remaining_minutes := maxi(0, 60 - elapsed_minutes)
	var bonus := remaining_minutes * _player_assassin_kills * score_time_bonus_per_minute_per_kill
	return {
		"elapsed_minutes": elapsed_minutes,
		"remaining_minutes": remaining_minutes,
		"bonus": bonus,
	}


func _finish_match_early() -> void:
	if _match_ended:
		return
	if _skill_tracker:
		var use_photos := _player_profile != null and _player_profile.use_real_photos
		for skill_id in _skill_tracker.evaluate_survival_skills(
			_quest_completed,
			_player_assassin_kills,
			assassins.size(),
			use_photos,
			true,
			_elapsed_time,
			match_duration_seconds,
			_is_playing_as_don(),
			_has_most_kills_of_all_assassins()
		):
			_award_gameplay_skill(skill_id)
	var info := _compute_early_finish_time_bonus()
	var time_bonus: int = int(info["bonus"])
	if time_bonus > 0:
		_add_score(time_bonus)
	AudioManager.play_sfx(sfx_victory, -1.0, 0.0)
	var finish_clock := "18:%02d" % int(info["elapsed_minutes"])
	_end_match("Kolo dokončeno v %s!" % finish_clock, "", null, true, time_bonus)


func _end_match(title: String, summary: String, death_animation: Tween = null, survived_to_end: bool = false, time_bonus: int = 0) -> void:
	if _match_ended:
		return
	if _is_combining:
		_cancel_combining(false)
	_match_ended = true
	_player.set_movement_locked(true)
	if _mobile_controls_overlay:
		_mobile_controls_overlay.set_gameplay_blocked(true)
	_assassin_list_ui.hide()
	$InteractionIndicator.hide()
	get_tree().paused = true
	if death_animation:
		await death_animation.finished
	if not _game_hud:
		return
	if survived_to_end:
		GameProgress.reset_consecutive_deaths()
		var gameplay_bv := _kill_bv + _quest_bv
		var skill_bv := GameProgress.get_pending_match_bv()
		_game_hud.show_survival_end_screen(title, _score, gameplay_bv, skill_bv, _player_profile, time_bonus)
	else:
		var player_name := _player_profile.get_effective_name() if _player_profile else PlayerProfile.DEFAULT_NAME
		var family := _player_profile.family if _player_profile else ""
		var anti_res := GameProgress.record_session_death(player_name, family)
		if anti_res.get("earned", false) and _game_hud:
			_game_hud.add_earned_skill(anti_res["skill"])
		GameProgress.discard_pending_match_bv()
		var full_summary := "%s\nSkóre a BV se zapisují pouze při přežití do 19:00." % summary
		_game_hud.show_end_screen(title, full_summary, _format_leaderboard())
