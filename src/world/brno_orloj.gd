class_name BrnoOrloj
extends Node3D

## Easter egg na Náměstí Svobody: po splnění nebezpečného úkolu může hráč k brněnskému orloji
## uvázat 3 balónky od Madriny. Po uvázání 3. balónku orloj odletí (skryje své stíny) a vysype skleněné kuličky.

signal balloon_tied(count: int, max_count: int)
signal launched
signal marble_collected(value: int)

const MAX_BALLOONS: int = 3
const MARBLE_COUNT: int = 20
const BALLOON_SCENE: PackedScene = preload("res://src/characters/balloon_visual.tscn")
const BALLOON_ATTACH_OFFSETS: Array[Vector3] = [
	Vector3(-0.14, 0.24, 0.03),
	Vector3(0.14, 0.22, 0.04),
	Vector3(0.0, 0.30, 0.05),
]

var current_lane: int = 2
var tied_balloons: int = 0
var has_launched: bool = false

var _quest_completed: bool = false
var _player: Node3D = null
var _lane_system: LaneSystem = null
var _zone: LevelZone = null

var _orloj_mesh: MeshInstance3D = null
var _drop_shadow: MeshInstance3D = null
var _ground_shadow: MeshInstance3D = null
var _safe_object: SafeObject = null
var _interactable: InteractableNpc = null
var _marble_container: Node3D = null
var _marble_timer: Timer = null
var _marbles_spawned: int = 0


func _ready() -> void:
	_orloj_mesh = get_node_or_null("Pero") as MeshInstance3D
	_drop_shadow = get_node_or_null("Pero3") as MeshInstance3D
	_ground_shadow = get_node_or_null("Pero2") as MeshInstance3D
	_safe_object = get_node_or_null("SafeObjectL2") as SafeObject

	_marble_container = Node3D.new()
	_marble_container.name = "Marbles"
	add_child(_marble_container)

	_interactable = InteractableNpc.new()
	_interactable.name = "OrlojInteractable"
	_interactable.interaction_kind = InteractableNpc.InteractionKind.QUEST
	_interactable.interaction_duration = 0.6
	_interactable.character_root = self
	_interactable.position = Vector3(0.0, 2.3, -70.0)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 4.0, 1.2)
	col.shape = shape
	_interactable.add_child(col)
	add_child(_interactable)
	_set_interactable_enabled(false)


func setup_world_refs(player: Node3D, lane_system: LaneSystem, zone: LevelZone) -> void:
	_player = player
	_lane_system = lane_system
	_zone = zone


func sync_interactable_state(quest_completed: bool, player_has_balloon: bool) -> void:
	_quest_completed = quest_completed
	var can_tie := _quest_completed and player_has_balloon and not has_launched and tied_balloons < MAX_BALLOONS
	_set_interactable_enabled(can_tie)


func can_be_interacted_by(actor: Node3D) -> bool:
	if not (actor is Player):
		return false
	return _quest_completed and (actor as Player).has_balloon and not has_launched and tied_balloons < MAX_BALLOONS


func hide_interaction_prompt() -> bool:
	return true


func on_interaction_completed(actor: Node3D, _kind: InteractableNpc.InteractionKind) -> void:
	if not can_be_interacted_by(actor):
		return
	tied_balloons += 1
	_attach_balloon_visual(tied_balloons - 1)
	balloon_tied.emit(tied_balloons, MAX_BALLOONS)
	sync_interactable_state(_quest_completed, false)
	if tied_balloons >= MAX_BALLOONS:
		_launch_orloj()


func _set_interactable_enabled(enabled: bool) -> void:
	if not _interactable:
		return
	_interactable.collision_layer = (1 << 1) if enabled else 0
	_interactable.monitorable = enabled


func _attach_balloon_visual(index: int) -> void:
	if not _orloj_mesh:
		return
	var balloon := BALLOON_SCENE.instantiate() as Node3D
	var offset := BALLOON_ATTACH_OFFSETS[clampi(index, 0, BALLOON_ATTACH_OFFSETS.size() - 1)]
	balloon.position = offset
	# Pero mesh má scale 5 -> zmenšíme balónek zpět na přirozenou světovou velikost
	balloon.scale = Vector3.ONE * 0.22
	_orloj_mesh.add_child(balloon)


func _launch_orloj() -> void:
	if has_launched:
		return
	has_launched = true
	_set_interactable_enabled(false)

	# Skryjeme oba stíny, které orloj vrhá
	if _drop_shadow:
		_drop_shadow.visible = false
	if _ground_shadow:
		_ground_shadow.visible = false

	# Vypneme opěrné místo, aby se nikdo neopíral o prázdný vzduch
	if _safe_object:
		_safe_object.remove_from_group(&"safe_objects")
		_safe_object.monitorable = false
		_safe_object.collision_layer = 0
		_safe_object.set_prompt_visible(false)

	launched.emit()

	if _orloj_mesh:
		var start_pos := _orloj_mesh.position
		var fly_tween := create_tween()
		fly_tween.set_parallel(true)
		fly_tween.tween_property(_orloj_mesh, "position:y", start_pos.y + 22.0, 4.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fly_tween.tween_property(_orloj_mesh, "position:x", start_pos.x + 1.4, 4.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		fly_tween.tween_property(_orloj_mesh, "rotation_degrees:z", -9.0, 4.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		fly_tween.chain().tween_callback(func() -> void:
			if is_instance_valid(_orloj_mesh):
				_orloj_mesh.visible = false
		)

	_start_marble_rain()


func _start_marble_rain() -> void:
	_marbles_spawned = 0
	var start_delay := create_tween()
	start_delay.tween_interval(0.35)
	start_delay.tween_callback(func() -> void:
		_marble_timer = Timer.new()
		_marble_timer.wait_time = 0.14
		_marble_timer.timeout.connect(_spawn_next_marble)
		add_child(_marble_timer)
		_marble_timer.start()
		_spawn_next_marble()
	)


func _spawn_next_marble() -> void:
	if _marbles_spawned >= MARBLE_COUNT:
		if _marble_timer:
			_marble_timer.stop()
			_marble_timer.queue_free()
			_marble_timer = null
		return
	_marbles_spawned += 1

	var marble := OrlojMarble.new()
	var lane_idx := randi_range(0, LaneSystem.LANE_COUNT - 1)
	var floor_y := _zone.floor_y if _zone else 0.6
	var lane_y := _lane_system.get_lane_y_offset(lane_idx) if _lane_system else 0.0
	var lane_scale := _lane_system.get_lane_scale(lane_idx) if _lane_system else 1.0
	var lane_z := -60.0 + float(lane_idx) * 24.0
	if _lane_system:
		lane_z = _lane_system.lane_character_z_starts[lane_idx] - 1.2

	var origin_x := _orloj_mesh.global_position.x if _orloj_mesh else global_position.x
	var origin_y := (_orloj_mesh.global_position.y - 0.6) if _orloj_mesh else 3.0
	origin_y = minf(origin_y, 7.2)

	var min_x := (_zone.min_x + 1.0) if _zone else (global_position.x - 12.0)
	var max_x := (_zone.max_x - 1.0) if _zone else (global_position.x + 15.0)
	var init_vel := Vector3(randf_range(-4.4, 4.4), randf_range(-0.4, 1.8), 0.0)

	_marble_container.add_child(marble)
	marble.setup(
		Vector3(origin_x + randf_range(-0.45, 0.45), origin_y, lane_z),
		init_vel,
		floor_y + lane_y + 0.13 * lane_scale,
		min_x,
		max_x,
		_player,
		lane_scale,
		1
	)
	marble.collected.connect(func(val: int) -> void: marble_collected.emit(val))
