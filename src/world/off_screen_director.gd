class_name OffScreenDirector
extends Node

signal npc_died(npc: NpcBase, killer: Node3D)
signal quest_npc_interacted(npc: QuestNpc, actor: Node3D, role: QuestNpc.Role)
signal don_interacted(don: NpcBase, actor: Node3D)
signal rival_don_attacked(don: NpcBase, actor: Node3D)
signal level_activated(zone: LevelZone)

const NPC_BASE_SCENE: PackedScene = preload("res://src/characters/npc_base.tscn")
const QUEST_NPC_SCENE: PackedScene = preload("res://src/characters/quest_npc.tscn")
const DEATH_MARK_SCENE: PackedScene = preload("res://src/world/death_mark.tscn")

@export var tick_interval: float = 5.0
@export var freeze_ramp_seconds: float = 25.0

@export_group("Unique Z-Lanes (proti prolínání 3D hlav)")
@export var z_lane_spacing: float = 1.25
@export var z_min: float = -4.5
@export var z_max: float = 4.5
@export var player_reserved_z: float = 2.4

var active_level_id: int = -1
var lane_system: LaneSystem = null
var assassin_aggression_mode: int = GameSettings.AssassinAggression.NORMAL

var _levels: Array[LevelZone] = []
var _pool: AppearancePool = null
var _reserved_signatures: Dictionary = {}
var _spawn_parent: Node3D = null

## Pole slovníků: { "data": CharacterData, "level_id": int, "x_pos": float, "time_frozen": float, "node": NpcBase }
var _assassin_records: Array[Dictionary] = []
## Pole slovníků: { "appearance": CharacterAppearance, "level_id": int, "x_pos": float, "lane_id": int, "time_frozen": float, "is_alive": bool, "node": NpcBase }
var _civilian_records: Array[Dictionary] = []
## Pole slovníků pro Dony: { "data": CharacterData, "family": String, "is_player_family": bool, "level_id": int, "x_pos": float, "lane_id": int, "time_frozen": float, "node": NpcBase }
var _don_records: Array[Dictionary] = []
var _don_can_contract_cb: Callable = Callable()
var _don_unavailable_cb: Callable = Callable()
var _active_civilians: Array[NpcBase] = []
var _active_quest_npc: QuestNpc = null
var _quest_npc_x_by_level: Dictionary = {} # level_id -> float
var _death_mark_records: Array[Dictionary] = []
var _active_death_marks: Array[DeathMark] = []

var _available_z_lanes: Array[float] = []
var _overflow_lane_index: int = 0
var _tick_timer: Timer = null
var _intro_frozen: bool = false


func _ready() -> void:
	_tick_timer = Timer.new()
	_tick_timer.wait_time = tick_interval
	_tick_timer.autostart = false
	_tick_timer.timeout.connect(_on_director_tick)
	add_child(_tick_timer)


func initialize(
	levels: Array[LevelZone],
	assassins: Array[CharacterData],
	pool: AppearancePool,
	reserved_signatures: Dictionary,
	spawn_parent: Node3D,
	player_z: float,
	p_lane_system: LaneSystem = null
) -> void:
	_levels = levels
	_levels.sort_custom(func(a: LevelZone, b: LevelZone) -> bool: return a.level_id < b.level_id)
	_pool = pool
	_reserved_signatures = reserved_signatures
	_spawn_parent = spawn_parent
	player_reserved_z = player_z
	lane_system = p_lane_system

	_quest_npc_x_by_level.clear()
	for zone in _levels:
		_quest_npc_x_by_level[zone.level_id] = zone.quest_npc_start_x

	_assassin_records.clear()
	var quest_lineup_index := 0
	for data in assassins:
		var zone := _get_zone(data.current_level_id)
		var start_x: float
		var start_lane := randi_range(0, LaneSystem.LANE_COUNT - 1)
		if data.can_do_quest and zone:
			# K assassinů stojí na startu vedle hráče a Padrina Pacata na stejné vrstvě (lane 0) uvnitř safe zóny
			start_x = clampf(
				zone.quest_npc_start_x + 3.3 + float(quest_lineup_index) * 1.6,
				zone.min_x + 1.5,
				zone.max_x - 1.5
			)
			start_lane = 0
			quest_lineup_index += 1
		elif zone:
			if zone.level_id == 0:
				var right_min := minf(zone.quest_npc_start_x + 11.0, zone.max_x - 2.0)
				start_x = randf_range(right_min, zone.max_x - 1.5)
			else:
				start_x = zone.get_random_x()
		else:
			start_x = 0.0

		_assassin_records.append({
			"data": data,
			"level_id": data.current_level_id,
			"x_pos": start_x,
			"lane_id": start_lane,
			"time_frozen": 0.0,
			"node": null,
		})

	_civilian_records.clear()
	var used_civilian_signatures := _reserved_signatures.duplicate()
	for zone in _levels:
		for i in range(zone.civilian_count):
			var civ_appearance := CharacterGenerator.generate_civilian_appearance(_pool, used_civilian_signatures)
			used_civilian_signatures[civ_appearance.get_signature()] = true
			var spawn_x := zone.get_random_x()
			if zone.level_id == 0:
				var right_min := minf(zone.quest_npc_start_x + 11.0, zone.max_x - 2.0)
				spawn_x = randf_range(right_min, zone.max_x - 1.5)
			_civilian_records.append({
				"appearance": civ_appearance,
				"level_id": zone.level_id,
				"x_pos": spawn_x,
				"lane_id": i % LaneSystem.LANE_COUNT,
				"time_frozen": 0.0,
				"is_alive": true,
				"node": null,
			})

	_tick_timer.start()


func initialize_dons(
	spawned_dons: Array[Dictionary],
	don_can_contract_cb: Callable = Callable(),
	don_unavailable_cb: Callable = Callable()
) -> void:
	_don_records.clear()
	_don_can_contract_cb = don_can_contract_cb
	_don_unavailable_cb = don_unavailable_cb
	if spawned_dons.is_empty() or _levels.is_empty():
		return

	var non_start_levels: Array[LevelZone] = []
	for z in _levels:
		if z.level_id > 0:
			non_start_levels.append(z)
	if non_start_levels.is_empty():
		non_start_levels = _levels.duplicate()

	for entry in spawned_dons:
		var zone: LevelZone = non_start_levels.pick_random()
		var data := entry["data"] as CharacterData
		if data:
			data.current_level_id = zone.level_id
		_don_records.append({
			"data": data,
			"family": str(entry.get("family", "")),
			"is_player_family": bool(entry.get("is_player_family", false)),
			"level_id": zone.level_id,
			"x_pos": zone.get_random_x(),
			"lane_id": randi_range(0, LaneSystem.LANE_COUNT - 1),
			"time_frozen": 0.0,
			"node": null,
		})


func set_active_npcs_intro_frozen(frozen: bool) -> void:
	_intro_frozen = frozen
	for rec in _assassin_records:
		var npc := rec["node"] as NpcBase
		if is_instance_valid(npc):
			npc.set_intro_frozen(frozen)
	for civ in _active_civilians:
		if is_instance_valid(civ):
			civ.set_intro_frozen(frozen)
	for rec in _don_records:
		var don := rec["node"] as NpcBase
		if is_instance_valid(don):
			don.set_intro_frozen(frozen)


func scatter_starting_quest_assassins() -> void:
	for rec in _assassin_records:
		var data := rec["data"] as CharacterData
		var npc := rec["node"] as NpcBase
		if data and data.can_do_quest and is_instance_valid(npc) and npc.state != NpcBase.State.DEAD:
			npc.scatter_to_next_level()


func activate_level(new_level_id: int) -> void:
	if new_level_id == active_level_id:
		return

	var zone := _get_zone(new_level_id)
	if not zone or not _spawn_parent:
		return

	_despawn_active_level()
	active_level_id = new_level_id
	_reset_z_lanes()

	_spawn_quest_npc_for_zone(zone)
	_spawn_assassins_for_zone(zone)
	_spawn_civilians_for_zone(zone)
	_spawn_dons_for_zone(zone)
	_spawn_death_marks_for_zone(zone)

	level_activated.emit(zone)


func get_zone_for_x(x: float) -> LevelZone:
	for zone in _levels:
		if zone.contains_x(x):
			return zone
	if _levels.is_empty():
		return null
	return _levels[0] if x < _levels[0].min_x else _levels[-1]


func _despawn_active_level() -> void:
	# Uložíme pozice a stav aktivních assassinů zpět do zmraženého poolu a okamžitě uvolníme Z-sloty
	for rec in _assassin_records:
		var npc := rec["node"] as NpcBase
		if is_instance_valid(npc):
			rec["x_pos"] = npc.global_position.x
			rec["lane_id"] = npc.current_lane
			rec["time_frozen"] = 0.0
			if npc.is_exiting_level():
				var exit_side := npc.get_exit_side()
				var crossed_left := exit_side < 0 and npc.global_position.x < npc.level_min_x
				var crossed_right := exit_side > 0 and npc.global_position.x > npc.level_max_x
				if crossed_left or crossed_right:
					var target_lvl := clampi(active_level_id + exit_side, 0, _levels.size() - 1)
					rec["level_id"] = target_lvl
					var data := rec["data"] as CharacterData
					if data:
						data.current_level_id = target_lvl
			if lane_system:
				lane_system.release_slot(npc)
			npc.queue_free()
		rec["node"] = null

	for rec in _civilian_records:
		var civ := rec["node"] as NpcBase
		if is_instance_valid(civ):
			rec["x_pos"] = civ.global_position.x
			rec["lane_id"] = civ.current_lane
			rec["time_frozen"] = 0.0
			if civ.is_exiting_level():
				var exit_side := civ.get_exit_side()
				var crossed_left := exit_side < 0 and civ.global_position.x < civ.level_min_x
				var crossed_right := exit_side > 0 and civ.global_position.x > civ.level_max_x
				if crossed_left or crossed_right:
					rec["level_id"] = clampi(active_level_id + exit_side, 0, _levels.size() - 1)
			if lane_system:
				lane_system.release_slot(civ)
			civ.queue_free()
		rec["node"] = null
	_active_civilians.clear()

	for rec in _don_records:
		var don := rec["node"] as NpcBase
		if is_instance_valid(don):
			rec["x_pos"] = don.global_position.x
			rec["lane_id"] = don.current_lane
			rec["time_frozen"] = 0.0
			if don.is_exiting_level():
				var exit_side := don.get_exit_side()
				var crossed_left := exit_side < 0 and don.global_position.x < don.level_min_x
				var crossed_right := exit_side > 0 and don.global_position.x > don.level_max_x
				if crossed_left or crossed_right:
					var target_lvl := clampi(active_level_id + exit_side, 0, _levels.size() - 1)
					rec["level_id"] = target_lvl
					var data := rec["data"] as CharacterData
					if data:
						data.current_level_id = target_lvl
			if lane_system:
				lane_system.release_slot(don)
			don.queue_free()
		rec["node"] = null

	if is_instance_valid(_active_quest_npc):
		if _active_quest_npc.role != QuestNpc.Role.PADRINO_PACATO:
			_quest_npc_x_by_level[active_level_id] = _active_quest_npc.global_position.x
		if lane_system:
			lane_system.release_slot(_active_quest_npc)
		_active_quest_npc.queue_free()
	_active_quest_npc = null

	for mark in _active_death_marks:
		if is_instance_valid(mark):
			mark.queue_free()
	_active_death_marks.clear()


func _spawn_quest_npc_for_zone(zone: LevelZone) -> void:
	var qnpc := QUEST_NPC_SCENE.instantiate() as QuestNpc
	qnpc.role = zone.quest_npc_role
	if zone.quest_npc_appearance:
		qnpc.appearance = zone.quest_npc_appearance
	if zone.quest_npc_voice:
		qnpc.voice_on_interact = zone.quest_npc_voice

	qnpc.level_min_x = zone.min_x + 1.0
	qnpc.level_max_x = zone.max_x - 1.0

	var spawn_x: float = _quest_npc_x_by_level.get(zone.level_id, zone.quest_npc_start_x)
	var lane_idx := 0 if qnpc.role == QuestNpc.Role.PADRINO_PACATO else randi_range(0, LaneSystem.LANE_COUNT - 1)
	var lane_z := _allocate_z_lane() if not lane_system else 0.0
	_spawn_parent.add_child(qnpc)
	qnpc.global_position = Vector3(spawn_x, zone.floor_y, lane_z)
	if lane_system:
		qnpc.set_lane_system(lane_system, lane_idx)
	qnpc.quest_interacted.connect(_on_quest_npc_interacted)
	_active_quest_npc = qnpc


func _spawn_assassins_for_zone(zone: LevelZone) -> void:
	for rec in _assassin_records:
		var data := rec["data"] as CharacterData
		if not data or not data.is_alive:
			continue
		if rec["level_id"] != zone.level_id:
			continue
		_spawn_assassin_record(rec, zone)


func _spawn_assassin_record(rec: Dictionary, zone: LevelZone, allow_outside_bounds: bool = false) -> NpcBase:
	var data := rec["data"] as CharacterData
	if not data or not data.is_alive or not zone or not _spawn_parent:
		return null
	var existing := rec["node"] as NpcBase
	if is_instance_valid(existing):
		return existing

	var npc := NPC_BASE_SCENE.instantiate() as NpcBase
	npc.level_min_x = zone.min_x + 0.8
	npc.level_max_x = zone.max_x - 0.8
	npc.can_flee_left = zone.level_id > 0
	npc.can_flee_right = zone.level_id < _levels.size() - 1
	npc.apply_character_data(data)
	npc.apply_aggression_mode(assassin_aggression_mode)
	npc.set_intro_frozen(_intro_frozen)

	var lane_idx: int = rec.get("lane_id", randi_range(0, LaneSystem.LANE_COUNT - 1))
	var lane_z := _allocate_z_lane() if not lane_system else 0.0
	var spawn_x := float(rec["x_pos"])
	if not allow_outside_bounds:
		spawn_x = clampf(spawn_x, npc.level_min_x, npc.level_max_x)
	rec["x_pos"] = spawn_x
	npc.position = _spawn_parent.to_local(Vector3(spawn_x, zone.floor_y, lane_z))
	_spawn_parent.add_child(npc)
	if lane_system:
		npc.set_lane_system(lane_system, lane_idx)
	npc.died.connect(_on_npc_died)
	npc.fled_level.connect(_on_assassin_fled)
	rec["node"] = npc
	return npc


func _spawn_civilians_for_zone(zone: LevelZone) -> void:
	for rec in _civilian_records:
		if not bool(rec.get("is_alive", true)):
			continue
		if int(rec["level_id"]) != zone.level_id:
			continue
		_spawn_civilian_record(rec, zone)


func _spawn_civilian_record(rec: Dictionary, zone: LevelZone, allow_outside_bounds: bool = false) -> NpcBase:
	if not bool(rec.get("is_alive", true)) or not zone or not _spawn_parent:
		return null
	var existing := rec["node"] as NpcBase
	if is_instance_valid(existing):
		return existing

	var civ := NPC_BASE_SCENE.instantiate() as NpcBase
	civ.is_assassin = false
	civ.display_name = "Civilista"
	civ.level_min_x = zone.min_x + 0.8
	civ.level_max_x = zone.max_x - 0.8
	civ.can_flee_left = zone.level_id > 0
	civ.can_flee_right = zone.level_id < _levels.size() - 1
	civ.can_wander_between_levels = true
	civ.appearance = rec["appearance"] as CharacterAppearance
	civ.set_intro_frozen(_intro_frozen)

	var lane_idx: int = int(rec.get("lane_id", randi_range(0, LaneSystem.LANE_COUNT - 1)))
	var lane_z := _allocate_z_lane() if not lane_system else 0.0
	var spawn_x := float(rec["x_pos"])
	if not allow_outside_bounds:
		spawn_x = clampf(spawn_x, civ.level_min_x, civ.level_max_x)
	rec["x_pos"] = spawn_x
	civ.position = _spawn_parent.to_local(Vector3(spawn_x, zone.floor_y, lane_z))
	_spawn_parent.add_child(civ)
	if lane_system:
		civ.set_lane_system(lane_system, lane_idx)
	civ.died.connect(_on_npc_died)
	civ.fled_level.connect(_on_civilian_exited_level)
	rec["node"] = civ
	_active_civilians.append(civ)
	return civ


func _spawn_dons_for_zone(zone: LevelZone) -> void:
	for rec in _don_records:
		if int(rec["level_id"]) != zone.level_id:
			continue
		_spawn_don_record(rec, zone)


func _spawn_don_record(rec: Dictionary, zone: LevelZone, allow_outside_bounds: bool = false) -> NpcBase:
	if not zone or not _spawn_parent:
		return null
	var existing := rec["node"] as NpcBase
	if is_instance_valid(existing):
		return existing

	var data := rec["data"] as CharacterData
	if not data:
		return null

	var don := NPC_BASE_SCENE.instantiate() as NpcBase
	don.is_assassin = false
	don.is_don = true
	don.don_family = str(rec.get("family", ""))
	don.is_player_family_don = bool(rec.get("is_player_family", false))
	don.show_name_tag = String(data.id).begins_with("standin_padrino_")
	don.don_can_contract_callback = _don_can_contract_cb
	don.don_unavailable_reason_callback = _don_unavailable_cb
	don.level_min_x = zone.min_x + 0.8
	don.level_max_x = zone.max_x - 0.8
	don.can_flee_left = zone.level_id > 0
	don.can_flee_right = zone.level_id < _levels.size() - 1
	don.can_wander_between_levels = true
	don.apply_character_data(data)
	don.set_intro_frozen(_intro_frozen)

	var lane_idx: int = int(rec.get("lane_id", randi_range(0, LaneSystem.LANE_COUNT - 1)))
	var lane_z := _allocate_z_lane() if not lane_system else 0.0
	var spawn_x := float(rec["x_pos"])
	if not allow_outside_bounds:
		spawn_x = clampf(spawn_x, don.level_min_x, don.level_max_x)
	rec["x_pos"] = spawn_x
	don.position = _spawn_parent.to_local(Vector3(spawn_x, zone.floor_y, lane_z))
	_spawn_parent.add_child(don)
	if lane_system:
		don.set_lane_system(lane_system, lane_idx)
	don.fled_level.connect(_on_don_exited_level)
	don.don_interacted.connect(func(d: NpcBase, actor: Node3D) -> void: don_interacted.emit(d, actor))
	don.rival_don_attacked.connect(func(d: NpcBase, actor: Node3D) -> void: rival_don_attacked.emit(d, actor))
	rec["node"] = don
	return don


func _on_director_tick() -> void:
	if _levels.is_empty():
		return

	# Lehký off-screen pohyb Madriny a Morettiho
	for zone in _levels:
		if zone.level_id == 0 or zone.level_id == active_level_id:
			continue
		_quest_npc_x_by_level[zone.level_id] = zone.get_random_x(2.5)

	# Krokování zmražených assassinů mimo aktivní level
	for rec in _assassin_records:
		var data := rec["data"] as CharacterData
		if not data or not data.is_alive:
			continue
		if rec["level_id"] == active_level_id:
			# Pojistka: živý assassin v aktivním levelu musí mít vždy instanci ve světě
			if not is_instance_valid(rec["node"]):
				var active_zone := _get_zone(active_level_id)
				if active_zone:
					_spawn_assassin_record(rec, active_zone)
			continue

		rec["time_frozen"] = float(rec["time_frozen"]) + tick_interval
		var chance := clampf(float(rec["time_frozen"]) / maxf(1.0, freeze_ramp_seconds), 0.1, 0.85)
		if randf() >= chance:
			continue

		rec["time_frozen"] = 0.0
		_step_frozen_assassin(rec)

	# Krokování zmražených civilistů mimo aktivní level
	for rec in _civilian_records:
		if not bool(rec.get("is_alive", true)):
			continue
		if int(rec["level_id"]) == active_level_id:
			if not is_instance_valid(rec["node"]):
				var active_zone := _get_zone(active_level_id)
				if active_zone:
					_spawn_civilian_record(rec, active_zone)
			continue

		rec["time_frozen"] = float(rec["time_frozen"]) + tick_interval
		var civ_chance := clampf(float(rec["time_frozen"]) / maxf(1.0, freeze_ramp_seconds), 0.1, 0.85)
		if randf() >= civ_chance:
			continue

		rec["time_frozen"] = 0.0
		_step_frozen_civilian(rec)

	# Krokování zmražených Donů mimo aktivní level
	for rec in _don_records:
		if int(rec["level_id"]) == active_level_id:
			if not is_instance_valid(rec["node"]):
				var active_zone := _get_zone(active_level_id)
				if active_zone:
					_spawn_don_record(rec, active_zone)
			continue

		rec["time_frozen"] = float(rec["time_frozen"]) + tick_interval
		var don_chance := clampf(float(rec["time_frozen"]) / maxf(1.0, freeze_ramp_seconds), 0.1, 0.85)
		if randf() >= don_chance:
			continue

		rec["time_frozen"] = 0.0
		_step_frozen_don(rec)


func _step_frozen_assassin(rec: Dictionary) -> void:
	var data := rec["data"] as CharacterData
	var current_lvl: int = rec["level_id"]

	# Assassini s povoleným questem se postupně snaží získat balónek (L2) -> baterku (L3) -> odevzdat (L1)
	if data.can_do_quest and data.quest_stage != CharacterData.QuestStage.COMPLETED:
		match data.quest_stage:
			CharacterData.QuestStage.NONE:
				if current_lvl == 1:
					data.quest_stage = CharacterData.QuestStage.HAS_BALLOON
					return
				_move_record_toward_level(rec, 1)
				return
			CharacterData.QuestStage.HAS_BALLOON:
				if current_lvl == 2:
					data.quest_stage = CharacterData.QuestStage.HAS_BATTERY
					return
				_move_record_toward_level(rec, 2)
				return
			CharacterData.QuestStage.HAS_BATTERY:
				if current_lvl == 0:
					data.quest_stage = CharacterData.QuestStage.COMPLETED
					return
				_move_record_toward_level(rec, 0)
				return

	# Jinak náhodný přesun do napojeného sousedního levelu
	var neighbors: Array[int] = []
	if current_lvl > 0:
		neighbors.append(current_lvl - 1)
	if current_lvl < _levels.size() - 1:
		neighbors.append(current_lvl + 1)

	if not neighbors.is_empty():
		var target_lvl: int = neighbors.pick_random()
		_assign_record_to_level(rec, target_lvl)


func _move_record_toward_level(rec: Dictionary, target_lvl: int) -> void:
	var current_lvl: int = rec["level_id"]
	var step := 1 if target_lvl > current_lvl else -1
	var next_lvl := clampi(current_lvl + step, 0, _levels.size() - 1)
	_assign_record_to_level(rec, next_lvl)


func _assign_record_to_level(rec: Dictionary, target_lvl: int) -> void:
	var zone := _get_zone(target_lvl)
	if not zone:
		return
	var prev_lvl: int = int(rec["level_id"])
	var data := rec["data"] as CharacterData
	rec["level_id"] = target_lvl
	data.current_level_id = target_lvl

	# Přesun do právě aktivního levelu: assassin musí hned vzniknout mimo obrazovku na příslušném okraji
	if target_lvl == active_level_id:
		var entry_dir := 0.0
		if prev_lvl < target_lvl:
			rec["x_pos"] = _get_offscreen_entry_x(zone, -1)
			entry_dir = 1.0
		elif prev_lvl > target_lvl:
			rec["x_pos"] = _get_offscreen_entry_x(zone, 1)
			entry_dir = -1.0
		else:
			rec["x_pos"] = zone.get_random_x()

		var npc := _spawn_assassin_record(rec, zone, entry_dir != 0.0)
		if npc and entry_dir != 0.0:
			npc._looking_right = entry_dir > 0.0
			npc._idle_timer = 0.0
			var base_in := zone.min_x + 1.0 if entry_dir > 0.0 else zone.max_x - 1.0
			npc._wander_target_x = clampf(
				base_in + entry_dir * randf_range(4.0, 8.5),
				npc.level_min_x,
				npc.level_max_x
			)
	else:
		rec["x_pos"] = zone.get_random_x()


func _on_assassin_fled(npc: NpcBase, exit_side: int) -> void:
	if not npc.character_data:
		return
	for rec in _assassin_records:
		if rec["data"] == npc.character_data:
			rec["node"] = null
			rec["time_frozen"] = 0.0
			var target_lvl := clampi(active_level_id + exit_side, 0, _levels.size() - 1)
			if target_lvl == active_level_id and _levels.size() > 1:
				target_lvl = 1 if active_level_id == 0 else active_level_id - 1
			_assign_record_to_level(rec, target_lvl)
			break


func _step_frozen_civilian(rec: Dictionary) -> void:
	var current_lvl: int = int(rec["level_id"])
	var neighbors: Array[int] = []
	if current_lvl > 0:
		neighbors.append(current_lvl - 1)
	if current_lvl < _levels.size() - 1:
		neighbors.append(current_lvl + 1)
	if not neighbors.is_empty():
		var target_lvl: int = neighbors.pick_random()
		_assign_civilian_record_to_level(rec, target_lvl)


func _assign_civilian_record_to_level(rec: Dictionary, target_lvl: int) -> void:
	var zone := _get_zone(target_lvl)
	if not zone:
		return
	var prev_lvl: int = int(rec["level_id"])
	rec["level_id"] = target_lvl

	if target_lvl == active_level_id:
		var entry_dir := 0.0
		if prev_lvl < target_lvl:
			rec["x_pos"] = _get_offscreen_entry_x(zone, -1)
			entry_dir = 1.0
		elif prev_lvl > target_lvl:
			rec["x_pos"] = _get_offscreen_entry_x(zone, 1)
			entry_dir = -1.0
		else:
			rec["x_pos"] = zone.get_random_x()

		var civ := _spawn_civilian_record(rec, zone, entry_dir != 0.0)
		if civ and entry_dir != 0.0:
			civ._looking_right = entry_dir > 0.0
			civ._idle_timer = 0.0
			var base_in := zone.min_x + 1.0 if entry_dir > 0.0 else zone.max_x - 1.0
			civ._wander_target_x = clampf(
				base_in + entry_dir * randf_range(4.0, 8.5),
				civ.level_min_x,
				civ.level_max_x
			)
	else:
		rec["x_pos"] = zone.get_random_x()


func _get_offscreen_entry_x(zone: LevelZone, entry_side: int) -> float:
	var default_x := zone.min_x + 1.0 if entry_side < 0 else zone.max_x - 1.0
	var vp := get_viewport()
	if not vp:
		return default_x
	var cam := vp.get_camera_3d()
	if not cam:
		return default_x
	var vp_size := vp.get_visible_rect().size
	var aspect := vp_size.x / maxf(1.0, vp_size.y)
	var half_w := cam.size * aspect * 0.5
	var margin := 1.6
	var world_min_x := _levels[0].min_x - 2.0 if not _levels.is_empty() else zone.min_x - 2.0
	var world_max_x := _levels[-1].max_x + 2.0 if not _levels.is_empty() else zone.max_x + 2.0
	if entry_side < 0:
		return clampf(minf(default_x, cam.global_position.x - half_w - margin), world_min_x, zone.min_x + 1.0)
	return clampf(maxf(default_x, cam.global_position.x + half_w + margin), zone.max_x - 1.0, world_max_x)


func _on_civilian_exited_level(npc: NpcBase, exit_side: int) -> void:
	_active_civilians.erase(npc)
	for rec in _civilian_records:
		if rec["node"] == npc:
			rec["node"] = null
			rec["lane_id"] = npc.current_lane
			rec["time_frozen"] = 0.0
			var target_lvl := clampi(active_level_id + exit_side, 0, _levels.size() - 1)
			if target_lvl == active_level_id and _levels.size() > 1:
				target_lvl = 1 if active_level_id == 0 else active_level_id - 1
			_assign_civilian_record_to_level(rec, target_lvl)
			break


func _step_frozen_don(rec: Dictionary) -> void:
	var current_lvl: int = int(rec["level_id"])
	var neighbors: Array[int] = []
	if current_lvl > 0:
		neighbors.append(current_lvl - 1)
	if current_lvl < _levels.size() - 1:
		neighbors.append(current_lvl + 1)
	if not neighbors.is_empty():
		var target_lvl: int = neighbors.pick_random()
		_assign_don_record_to_level(rec, target_lvl)


func _assign_don_record_to_level(rec: Dictionary, target_lvl: int) -> void:
	var zone := _get_zone(target_lvl)
	if not zone:
		return
	var prev_lvl: int = int(rec["level_id"])
	rec["level_id"] = target_lvl
	var data := rec["data"] as CharacterData
	if data:
		data.current_level_id = target_lvl

	if target_lvl == active_level_id:
		var entry_dir := 0.0
		if prev_lvl < target_lvl:
			rec["x_pos"] = _get_offscreen_entry_x(zone, -1)
			entry_dir = 1.0
		elif prev_lvl > target_lvl:
			rec["x_pos"] = _get_offscreen_entry_x(zone, 1)
			entry_dir = -1.0
		else:
			rec["x_pos"] = zone.get_random_x()

		var don := _spawn_don_record(rec, zone, entry_dir != 0.0)
		if don and entry_dir != 0.0:
			don._looking_right = entry_dir > 0.0
			don._idle_timer = 0.0
			var base_in := zone.min_x + 1.0 if entry_dir > 0.0 else zone.max_x - 1.0
			don._wander_target_x = clampf(
				base_in + entry_dir * randf_range(4.0, 8.5),
				don.level_min_x,
				don.level_max_x
			)
	else:
		rec["x_pos"] = zone.get_random_x()


func _on_don_exited_level(npc: NpcBase, exit_side: int) -> void:
	for rec in _don_records:
		if rec["node"] == npc:
			rec["node"] = null
			rec["lane_id"] = npc.current_lane
			rec["time_frozen"] = 0.0
			var target_lvl := clampi(active_level_id + exit_side, 0, _levels.size() - 1)
			if target_lvl == active_level_id and _levels.size() > 1:
				target_lvl = 1 if active_level_id == 0 else active_level_id - 1
			_assign_don_record_to_level(rec, target_lvl)
			break


func spawn_death_mark(
	world_pos: Vector3,
	victim_name: String,
	was_assassin: bool,
	gender: CharacterAppearance.Gender = CharacterAppearance.Gender.MALE,
	lane_id: int = 0
) -> void:
	if not _spawn_parent:
		return
	var zone := _get_zone(active_level_id)
	var floor_y := zone.floor_y if zone else world_pos.y
	var record := {
		"level_id": active_level_id,
		"x_pos": world_pos.x,
		"y_pos": floor_y,
		"z_pos": world_pos.z,
		"lane_id": lane_id,
		"frame": randi_range(0, 5),
		"victim_name": victim_name,
		"was_assassin": was_assassin,
		"gender": gender,
	}
	_death_mark_records.append(record)
	_instantiate_death_mark(record)


func _spawn_death_marks_for_zone(zone: LevelZone) -> void:
	for record in _death_mark_records:
		if record["level_id"] == zone.level_id:
			_instantiate_death_mark(record)


func _instantiate_death_mark(record: Dictionary) -> void:
	var mark := DEATH_MARK_SCENE.instantiate() as DeathMark
	var lane_id: int = record.get("lane_id", 0)
	mark.setup(
		record["victim_name"],
		record["was_assassin"],
		record["frame"],
		false,
		record.get("gender", CharacterAppearance.Gender.MALE),
		lane_id
	)
	_spawn_parent.add_child(mark)
	var y_off := lane_system.get_lane_y_offset(lane_id) if lane_system else 0.0
	var s := lane_system.get_lane_scale(lane_id) if lane_system else 1.0
	mark.global_position = Vector3(record["x_pos"], float(record["y_pos"]) + y_off, record["z_pos"])
	mark.scale = Vector3.ONE * s
	_active_death_marks.append(mark)


func _on_npc_died(npc: NpcBase, killer: Node3D) -> void:
	_active_civilians.erase(npc)
	if npc.character_data:
		npc.character_data.is_alive = false
		for rec in _assassin_records:
			if rec["data"] == npc.character_data:
				rec["node"] = null
				break
	else:
		for rec in _civilian_records:
			if rec["node"] == npc:
				rec["is_alive"] = false
				rec["node"] = null
				break

	var victim_name := npc.character_data.display_name if npc.character_data else npc.display_name
	var victim_gender := (
		npc.appearance.gender
		if npc.appearance
		else CharacterAppearance.Gender.MALE
	)
	var mark_pos := Vector3(
		npc.global_position.x,
		npc.global_position.y,
		npc.visuals.global_position.z if npc.visuals else npc.global_position.z
	)
	spawn_death_mark(mark_pos, victim_name, npc.is_assassin, victim_gender, npc.current_lane)
	npc_died.emit(npc, killer)


func _on_quest_npc_interacted(npc: QuestNpc, actor: Node3D, role: QuestNpc.Role) -> void:
	quest_npc_interacted.emit(npc, actor, role)


func _get_zone(level_id: int) -> LevelZone:
	for zone in _levels:
		if zone.level_id == level_id:
			return zone
	return null


func _reset_z_lanes() -> void:
	_available_z_lanes.clear()
	_overflow_lane_index = 0
	var z := z_min
	while z <= z_max + 0.001:
		if absf(z - player_reserved_z) >= z_lane_spacing * 0.85:
			_available_z_lanes.append(z)
		z += z_lane_spacing
	_available_z_lanes.shuffle()


func _allocate_z_lane() -> float:
	if not _available_z_lanes.is_empty():
		return _available_z_lanes.pop_back()
	_overflow_lane_index += 1
	return z_min - float(_overflow_lane_index) * z_lane_spacing
