class_name NpcBase
extends CharacterBody3D

enum State {
	WANDER,
	LEAN,
	STALK,
	ATTACK,
	RUSH,
	EVADE,
	FLEE,
	DEAD,
}

signal died(npc: NpcBase, killer: Node3D)
signal fled_level(npc: NpcBase, exit_side: int) # -1 = vlevo, +1 = vpravo
signal don_interacted(don: NpcBase, actor: Node3D)
signal rival_don_attacked(don: NpcBase, actor: Node3D)

const BALLOON_SCENE: PackedScene = preload("res://src/characters/balloon_visual.tscn")
const WITNESS_RANGE := 6.0
const STALK_TIME_LIMIT := 8.0

@export var visuals: CharacterVisuals
@export var interactable: InteractableNpc
@export var safe_detector: Area3D
@export var appearance: CharacterAppearance:
	set(value):
		appearance = value
		if visuals and value:
			visuals.appearance = value
@export var is_assassin: bool = false
@export var display_name: String = "NPC"

@export_group("Movement & Bounds")
@export var walk_speed: float = 2.2
@export var flee_speed: float = 6.0
@export var gravity: float = 18.0
@export var level_min_x: float = -13.0
@export var level_max_x: float = 13.0
@export var can_flee_left: bool = true
@export var can_flee_right: bool = true
@export var can_wander_between_levels: bool = false
@export_range(0.0, 1.0, 0.05) var level_cross_chance: float = 0.35

@export_group("Wander & Lean")
@export var idle_time_range: Vector2 = Vector2(1.2, 3.2)
@export var lean_chance: float = 0.28
@export var lean_duration_range: Vector2 = Vector2(3.0, 6.0)
@export var glance_interval_range: Vector2 = Vector2(1.4, 3.0)
## Minimální rozestup v ose X od jiné stojící postavy, aby se NPC neshlukovala a nekrývala si obličeje.
@export var min_stop_spacing: float = 1.65

@export_group("Head Look Variety")
@export var camera_glance_interval_range: Vector2 = Vector2(2.5, 6.0)
@export var camera_glance_duration_range: Vector2 = Vector2(0.9, 2.0)
@export var vertical_look_interval_range: Vector2 = Vector2(1.5, 4.0)
@export var vertical_look_range: float = 1.1

@export_group("Audio (Dabing / Výkřiky)")
@export var voice_flee: AudioStream = preload("res://assets/audio/npc_voice_flee.tres")
@export var voice_death: AudioStream = preload("res://assets/audio/npc_voice_death.tres")
@export var voice_chatter: AudioStream = preload("res://assets/audio/npc_voice_chatter.tres")
@export var sfx_balloon_pop: AudioStream = preload("res://assets/sfx/sfx/balloonPop.mp3")

@export_group("Assassin AI")
@export var detect_range: float = 6.5
@export var attack_range: float = 1.9
@export var attack_duration: float = 1.8
@export var stalk_trigger_chance_per_sec: float = 0.14
@export var balloon_detect_multiplier: float = 2.5
@export var balloon_detect_range_multiplier: float = 1.8
@export var post_abort_cooldown: float = 4.0
@export var player_target_priority_multiplier: float = 1.0

@export_group("Assassin AI – výpad zezadu")
## Od jaké vzdálenosti (zhruba okraj obrazovky) může stopař hráče zezadu přepadnout.
@export var rush_min_distance: float = 4.5
@export var rush_chance_per_sec: float = 0.35
@export var rush_speed: float = 7.5
## Okno na odražení výpadu (reálné ms, běžný útok má 1500 ms).
@export var rush_defense_window_ms: int = 450

@export_group("Death")
## Po kolika sekundách zmizí tělo mrtvoly (kříž s interakcí zůstává na místě).
@export var corpse_lifetime: float = 5.0
@export var corpse_despawn_duration: float = 0.45

var state: State = State.WANDER
var has_balloon: bool = false:
	set(value):
		has_balloon = value
		_sync_balloon_visual()
var character_data: CharacterData = null
var is_don: bool = false
var don_family: String = ""
var is_player_family_don: bool = false
var show_name_tag: bool = false
var don_can_contract_callback: Callable = Callable()
var don_unavailable_reason_callback: Callable = Callable()
var current_lane: int = 0
var lane_system: LaneSystem = null

var _balloon_instance: Node3D = null
var _lane_tween: Tween = null
var _avoidance_cooldown: float = 0.0
var _intro_frozen: bool = false
var _flee_speed_factor: float = 1.0
## True jen během defense_requested z výpadu – svět podle toho zkrátí okno na parry.
var is_rush_attack: bool = false
@onready var _voice_player: AudioStreamPlayer3D = get_node_or_null("VoicePlayer") as AudioStreamPlayer3D
@onready var _ray_right: RayCast3D = get_node_or_null("RayRight") as RayCast3D
@onready var _ray_left: RayCast3D = get_node_or_null("RayLeft") as RayCast3D

var _looking_right: bool = true
var _wander_target_x: float = 0.0
var _wander_speed_factor: float = 1.0
var _idle_timer: float = 0.0
var _reposition_attempts: int = 0
var _glance_timer: float = 0.0

var _camera_glance_cooldown: float = 0.0
var _camera_glance_time_left: float = 0.0
var _vertical_look_timer: float = 0.0
var _vertical_look_offset: float = 0.0

var _target_safe_object: SafeObject = null
var _lean_align_tween: Tween = null
var _overlapping_immunity_zones: Array[SafeObject] = []
var _is_leaning: bool = false
var _lean_timer: float = 0.0

var _stalk_target: Node3D = null
var _stalk_pause_timer: float = 0.0
var _stalk_time_left: float = 0.0
var _attack_elapsed: float = 0.0
var _attack_cooldown: float = 0.0
var _evade_timer: float = 0.0
var _evade_target_x: float = 0.0
var _flee_exit_side: int = 1
var _pending_level_exit: int = 0 # -1 = vlevo, +1 = vpravo, 0 = zůstává v levelu
var _crit_stun_timer: float = 0.0
var _chatter_timer: float = randf_range(6.0, 18.0)


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 # Layer 1: WorldGeometry

	add_to_group(&"npcs")
	if is_assassin:
		add_to_group(&"assassins")

	if visuals and appearance:
		visuals.appearance = appearance

	if safe_detector:
		safe_detector.area_entered.connect(_on_safe_area_entered)
		safe_detector.area_exited.connect(_on_safe_area_exited)

	if is_don and interactable:
		if is_player_family_don:
			interactable.interaction_kind = InteractableNpc.InteractionKind.QUEST
			interactable.interaction_duration = 0.6
		else:
			interactable.interaction_kind = InteractableNpc.InteractionKind.ASSASSINATE

	if show_name_tag and visuals and not display_name.is_empty():
		var name_tag := Label3D.new()
		name_tag.name = "NameMarker"
		name_tag.position = Vector3(0.0, 2.53, 0.45)
		name_tag.pixel_size = 0.008
		name_tag.modulate = Color(0.72, 0.91, 1.0, 1.0)
		name_tag.font_size = 26
		name_tag.outline_size = 8
		name_tag.text = display_name
		visuals.add_child(name_tag)

	_looking_right = randf() > 0.5
	_pick_new_wander_target()
	_reset_glance_timer()
	_camera_glance_cooldown = randf_range(0.8, camera_glance_interval_range.y)
	_vertical_look_timer = randf_range(0.5, vertical_look_interval_range.y)
	_sync_balloon_visual()


func set_lane_system(sys: LaneSystem, initial_lane: int) -> void:
	lane_system = sys
	move_to_lane(initial_lane, true)


func move_to_lane(target_lane: int, instant: bool = false) -> void:
	if not lane_system:
		current_lane = clampi(target_lane, 0, LaneSystem.LANE_COUNT - 1)
		return
	var clamped := lane_system.clamp_lane(target_lane)
	if clamped == current_lane and not instant:
		return
	current_lane = clamped

	# Fyzické tělo zůstává na z = 0 v kolizní vrstvě pruhu; posouvá se pouze vizuál a hitbox
	global_position.z = 0.0
	var lane_layer := lane_system.get_lane_collision_layer(clamped)
	collision_layer = 0 if state == State.DEAD else lane_layer
	if _ray_right:
		_ray_right.collision_mask = lane_layer
	if _ray_left:
		_ray_left.collision_mask = lane_layer

	var target_z := lane_system.claim_slot(self, clamped)
	var target_scale := lane_system.get_lane_scale(clamped)
	var target_y := lane_system.get_lane_y_offset(clamped)

	if _lane_tween and _lane_tween.is_valid():
		_lane_tween.kill()

	if instant:
		if visuals:
			visuals.position.z = target_z
			visuals.scale = Vector3.ONE * target_scale
			visuals.position.y = target_y
		if interactable:
			interactable.position.z = target_z
			interactable.scale = Vector3.ONE * target_scale
			interactable.position.y = target_y
		return

	var dur := lane_system.transition_duration
	_lane_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if visuals:
		# V ortografické kameře mění Z pouze pořadí vykreslení — přepneme hned, aby hlavy neprolétaly skrz ostatní
		visuals.position.z = target_z
		_lane_tween.tween_property(visuals, "scale", Vector3.ONE * target_scale, dur)
		_lane_tween.tween_property(visuals, "position:y", target_y, dur)
	if interactable:
		interactable.position.z = target_z
		_lane_tween.tween_property(interactable, "scale", Vector3.ONE * target_scale, dur)
		_lane_tween.tween_property(interactable, "position:y", target_y, dur)


func _sync_balloon_visual() -> void:
	if not is_node_ready():
		return
	var anchor: Node3D = visuals.get_balloon_anchor() if visuals else null
	if not anchor:
		anchor = get_node_or_null("BalloonAnchor") as Node3D
	if not anchor:
		return
	if has_balloon and not is_instance_valid(_balloon_instance):
		_balloon_instance = BALLOON_SCENE.instantiate() as Node3D
		anchor.add_child(_balloon_instance)
	elif not has_balloon and is_instance_valid(_balloon_instance):
		_balloon_instance.queue_free()
		_balloon_instance = null


func _release_balloon_to_sky() -> void:
	if not is_instance_valid(_balloon_instance):
		return
	var balloon := _balloon_instance
	_balloon_instance = null
	var host := get_parent()
	if not host:
		balloon.queue_free()
		return
	var world_xform := balloon.global_transform
	if balloon.get_parent():
		balloon.get_parent().remove_child(balloon)
	host.add_child(balloon)
	balloon.global_transform = world_xform
	var drift_x := randf_range(-2.2, 2.2)
	var tilt_z := clampf(-drift_x * 5.0, -14.0, 14.0)
	var tween := balloon.create_tween()
	tween.set_parallel(true)
	tween.tween_property(balloon, "global_position:y", world_xform.origin.y + 14.0, 4.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(balloon, "global_position:x", world_xform.origin.x + drift_x, 4.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(balloon, "rotation_degrees:z", tilt_z, 4.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.chain().tween_callback(balloon.queue_free)


func apply_aggression_mode(mode: int) -> void:
	match mode:
		GameSettings.AssassinAggression.BAMBINO:
			stalk_trigger_chance_per_sec = 0.06
			rush_chance_per_sec = 0.14
			post_abort_cooldown = 6.5
			detect_range = 5.2
			player_target_priority_multiplier = 0.8
		GameSettings.AssassinAggression.MEDUNA:
			stalk_trigger_chance_per_sec = 0.70
			rush_chance_per_sec = 1.40
			post_abort_cooldown = 1.2
			detect_range = 10.5
			player_target_priority_multiplier = 3.2
		_:
			stalk_trigger_chance_per_sec = 0.14
			rush_chance_per_sec = 0.35
			post_abort_cooldown = 4.0
			detect_range = 6.5
			player_target_priority_multiplier = 1.0


func apply_character_data(data: CharacterData) -> void:
	character_data = data
	if not data:
		return
	display_name = data.display_name
	is_assassin = data.is_assassin
	has_balloon = data.quest_stage >= CharacterData.QuestStage.HAS_BALLOON
	if data.appearance:
		appearance = data.appearance
	if is_assassin:
		add_to_group(&"assassins")
	elif is_in_group(&"assassins"):
		remove_from_group(&"assassins")


func set_intro_frozen(frozen: bool) -> void:
	_intro_frozen = frozen
	if frozen:
		velocity.x = 0.0
		if visuals:
			visuals.look_forward()
			visuals.play_state(&"idle")


## Po konci úvodního countdownu se quest assassini rozprchnou do nejbližšího napojeného levelu.
func scatter_to_next_level() -> void:
	_intro_frozen = false
	_flee_speed_factor = randf_range(0.82, 1.08)
	_enter_flee()


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	if _intro_frozen:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		if visuals:
			visuals.look_forward()
			visuals.play_state(&"idle")
		return

	if _attack_cooldown > 0.0:
		_attack_cooldown = maxf(0.0, _attack_cooldown - delta)
	if _avoidance_cooldown > 0.0:
		_avoidance_cooldown = maxf(0.0, _avoidance_cooldown - delta)

	if _crit_stun_timer > 0.0:
		_crit_stun_timer -= delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		_update_visuals()
		if _crit_stun_timer <= 0.0:
			_enter_flee()
		return

	match state:
		State.WANDER:
			_process_wander(delta)
			if is_assassin:
				_try_acquire_stalk_target(delta)
		State.LEAN:
			_process_lean(delta)
		State.STALK:
			_process_stalk(delta)
		State.ATTACK:
			_process_attack(delta)
		State.RUSH:
			_process_rush(delta)
		State.EVADE:
			_process_evade(delta)
		State.FLEE:
			_process_flee(delta)

	velocity.z = 0.0
	move_and_slide()
	if not is_exiting_level():
		# Povolíme plynulý příchod zpoza okraje obrazovky; jakmile je NPC uvnitř, držíme ho v hranicích levelu
		if global_position.x < level_min_x and velocity.x <= 0.0:
			global_position.x = level_min_x
		elif global_position.x > level_max_x and velocity.x >= 0.0:
			global_position.x = level_max_x
	_update_crowd_chatter(delta)
	_update_head_look_variety(delta)
	_update_visuals()


func _update_crowd_chatter(delta: float) -> void:
	if not voice_chatter or not _voice_player:
		return
	if state != State.WANDER and state != State.LEAN:
		return
	_chatter_timer -= delta
	if _chatter_timer <= 0.0:
		_chatter_timer = randf_range(10.0, 24.0)
		_voice_player.volume_db = -8.0
		AudioManager.try_play_crowd_voice_3d(_voice_player, voice_chatter, 5.5)


func _exit_tree() -> void:
	if _is_leaning:
		_exit_lean()
	if lane_system:
		lane_system.release_slot(self)


#region Wander & Lean

func _process_wander(delta: float) -> void:
	if _target_safe_object and is_instance_valid(_target_safe_object):
		if _target_safe_object.global_position.x < level_min_x or _target_safe_object.global_position.x > level_max_x:
			_target_safe_object = null
		else:
			if _target_safe_object.lane_index != current_lane:
				move_to_lane(_target_safe_object.lane_index)
			var dist_to_safe := _target_safe_object.global_position.x - global_position.x
			if absf(dist_to_safe) <= 0.45:
				if _target_safe_object.can_lean(self):
					_enter_lean(_target_safe_object)
					return
				else:
					_target_safe_object = null
			else:
				_move_horizontally(signf(dist_to_safe), walk_speed * _wander_speed_factor)
				return

	if _idle_timer > 0.0:
		velocity.x = 0.0
		_idle_timer -= delta
		if _idle_timer > 0.35 and _is_spot_occupied_for_stop(global_position.x, min_stop_spacing * 0.7):
			_idle_timer = 0.35
		_process_periodic_glance(delta)
		if _idle_timer <= 0.0:
			if randf() < lean_chance:
				_target_safe_object = _find_nearby_safe_object()
			if not _target_safe_object:
				_pick_new_wander_target()
		return

	var dist := _wander_target_x - global_position.x
	if _pending_level_exit != 0:
		if _has_finished_level_exit(_pending_level_exit):
			var exit_side := _pending_level_exit
			_pending_level_exit = 0
			fled_level.emit(self, exit_side)
			queue_free()
			return
		var exit_dir := float(_pending_level_exit)
		var still_inside := global_position.x >= level_min_x and global_position.x <= level_max_x
		if still_inside and _avoidance_cooldown <= 0.0 and _handle_raycast_avoidance(exit_dir):
			_pending_level_exit = 0
			return
		_move_horizontally(exit_dir, walk_speed * _wander_speed_factor)
		return

	if absf(dist) <= 0.25:
		if _reposition_attempts < 3 and _is_spot_occupied_for_stop(global_position.x):
			_reposition_attempts += 1
			_pick_new_wander_target()
			return
		_reposition_attempts = 0
		velocity.x = 0.0
		_idle_timer = randf_range(idle_time_range.x, idle_time_range.y)
		_reset_glance_timer()
	else:
		var move_dir := signf(dist)
		if _avoidance_cooldown <= 0.0 and _handle_raycast_avoidance(move_dir):
			return
		_move_horizontally(move_dir, walk_speed * _wander_speed_factor)


func _handle_raycast_avoidance(move_dir: float) -> bool:
	var forward_ray := _ray_right if move_dir > 0.0 else _ray_left
	var back_ray := _ray_left if move_dir > 0.0 else _ray_right
	if not forward_ray or not forward_ray.is_colliding():
		return false

	_avoidance_cooldown = 0.85
	var blocked_behind := back_ray != null and back_ray.is_colliding()

	if blocked_behind:
		# Překážka vepředu i vzadu -> zkusíme přejít do volného sousedního pruhu
		var free_lane := _find_clear_adjacent_lane()
		if free_lane >= 0:
			move_to_lane(free_lane)
			return false
		velocity.x = 0.0
		_idle_timer = randf_range(0.4, 0.9)
		return true

	# Překážka jen vepředu -> buď přejdeme do volného sousedního pruhu, nebo se otočíme a vrátíme
	var adj_lane := _find_clear_adjacent_lane()
	if adj_lane >= 0 and randf() < 0.55:
		move_to_lane(adj_lane)
		return false

	_wander_target_x = clampf(global_position.x - move_dir * randf_range(2.5, 6.0), level_min_x, level_max_x)
	_move_horizontally(-move_dir, walk_speed * _wander_speed_factor)
	return true


func _find_clear_adjacent_lane() -> int:
	if not lane_system:
		return -1
	var candidates: Array[int] = []
	if current_lane > 0:
		candidates.append(current_lane - 1)
	if current_lane < LaneSystem.LANE_COUNT - 1:
		candidates.append(current_lane + 1)
	candidates.shuffle()

	for lane in candidates:
		if _is_lane_clear_near_me(lane):
			return lane
	return -1


func _is_lane_clear_near_me(lane_idx: int) -> bool:
	var space := get_world_3d().direct_space_state
	if not space:
		return true
	var mask := lane_system.get_lane_collision_layer(lane_idx)
	var from := Vector3(global_position.x - 0.9, global_position.y + 1.0, 0.0)
	var to := Vector3(global_position.x + 0.9, global_position.y + 1.0, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to, mask)
	query.exclude = [get_rid()]
	return space.intersect_ray(query).is_empty()


func _enter_lean(safe_obj: SafeObject) -> void:
	state = State.LEAN
	_is_leaning = true
	velocity.x = 0.0
	safe_obj.register_occupant(self)
	if _lean_align_tween and _lean_align_tween.is_valid():
		_lean_align_tween.kill()
	_lean_align_tween = create_tween()
	_lean_align_tween.set_trans(Tween.TRANS_QUAD)
	_lean_align_tween.set_ease(Tween.EASE_OUT)
	_lean_align_tween.tween_property(self, "global_position:x", safe_obj.global_position.x, 0.18)
	_lean_timer = randf_range(lean_duration_range.x, lean_duration_range.y)
	_reset_glance_timer()


func _process_lean(delta: float) -> void:
	velocity.x = 0.0
	_lean_timer -= delta
	_process_periodic_glance(delta)
	if _lean_timer <= 0.0:
		_exit_lean()
		state = State.WANDER
		_pick_new_wander_target()


func _exit_lean() -> void:
	_is_leaning = false
	if _lean_align_tween and _lean_align_tween.is_valid():
		_lean_align_tween.kill()
	if _target_safe_object and is_instance_valid(_target_safe_object):
		_target_safe_object.unregister_occupant(self)
	_target_safe_object = null


func _pick_new_wander_target() -> void:
	_pending_level_exit = 0
	var x := global_position.x
	if can_wander_between_levels:
		if x - level_min_x < 4.5 and can_flee_left and randf() < level_cross_chance:
			_pending_level_exit = -1
			_wander_target_x = level_min_x
			_wander_speed_factor = randf_range(0.8, 1.15)
			return
		if level_max_x - x < 4.5 and can_flee_right and randf() < level_cross_chance:
			_pending_level_exit = 1
			_wander_target_x = level_max_x
			_wander_speed_factor = randf_range(0.8, 1.15)
			return

	var forced_dir := 0.0
	if x - level_min_x < 1.5:
		forced_dir = 1.0
	elif level_max_x - x < 1.5:
		forced_dir = -1.0

	var best_target := x
	var best_clearance := -1.0
	for _attempt in range(8):
		var direction := forced_dir if forced_dir != 0.0 else (1.0 if randf() < 0.5 else -1.0)
		var candidate := clampf(x + direction * randf_range(2.5, 7.5), level_min_x, level_max_x)
		if absf(candidate - x) < 0.6:
			continue
		var clearance := _min_distance_to_crowded_spot(candidate)
		if clearance > best_clearance:
			best_clearance = clearance
			best_target = candidate
		if clearance >= min_stop_spacing * 1.15:
			break

	_wander_target_x = best_target
	_wander_speed_factor = randf_range(0.72, 1.15)
	if lane_system and randf() < 0.35:
		var step := -1 if randf() < 0.5 else 1
		move_to_lane(current_lane + step)


func _is_spot_occupied_for_stop(test_x: float, spacing: float = -1.0) -> bool:
	var min_dist := min_stop_spacing if spacing < 0.0 else spacing
	var tree := get_tree()
	if not tree:
		return false
	for node in tree.get_nodes_in_group(&"npcs"):
		var other := node as NpcBase
		if not other or other == self or other.is_queued_for_deletion() or other.state == State.DEAD:
			continue
		var other_stopped := absf(other.velocity.x) <= 0.15 or other._idle_timer > 0.0 or other._is_leaning
		if other_stopped and absf(other.global_position.x - test_x) < min_dist:
			return true
	for node in tree.get_nodes_in_group(&"quest_npcs"):
		var qnpc := node as Node3D
		if qnpc and not qnpc.is_queued_for_deletion() and absf(qnpc.global_position.x - test_x) < min_dist:
			return true
	return false


func _min_distance_to_crowded_spot(test_x: float) -> float:
	var tree := get_tree()
	if not tree:
		return INF
	var nearest := INF
	for node in tree.get_nodes_in_group(&"npcs"):
		var other := node as NpcBase
		if not other or other == self or other.is_queued_for_deletion() or other.state == State.DEAD:
			continue
		var other_stopped := absf(other.velocity.x) <= 0.15 or other._idle_timer > 0.0 or other._is_leaning
		if other_stopped:
			nearest = minf(nearest, absf(other.global_position.x - test_x))
		elif other.state == State.WANDER and other._pending_level_exit == 0:
			nearest = minf(nearest, absf(other._wander_target_x - test_x))
	for node in tree.get_nodes_in_group(&"quest_npcs"):
		var qnpc := node as Node3D
		if qnpc and not qnpc.is_queued_for_deletion():
			nearest = minf(nearest, absf(qnpc.global_position.x - test_x))
	return nearest


func _find_nearby_safe_object() -> SafeObject:
	var candidates: Array[SafeObject] = []
	for node in get_tree().get_nodes_in_group(&"safe_objects"):
		var obj := node as SafeObject
		if not obj or obj.is_passive_immunity:
			continue
		if obj.global_position.x < level_min_x or obj.global_position.x > level_max_x:
			continue
		if obj._occupants.size() >= obj.max_occupants and self not in obj._occupants:
			continue
		if absf(obj.global_position.x - global_position.x) <= 7.0:
			candidates.append(obj)
	if candidates.is_empty():
		return null
	return candidates.pick_random()


func _process_periodic_glance(delta: float) -> void:
	_glance_timer -= delta
	if _glance_timer <= 0.0:
		_looking_right = not _looking_right
		_reset_glance_timer()


func _reset_glance_timer() -> void:
	_glance_timer = randf_range(glance_interval_range.x, glance_interval_range.y)

#endregion


#region Assassin AI (Stalk, Attack, Flee)

func alert_to_stalk(target: Node3D) -> bool:
	if not is_assassin or state in [State.DEAD, State.FLEE, State.ATTACK, State.RUSH] or _attack_cooldown > 0.0 or _is_in_passive_immunity_zone():
		return false
	if not _is_valid_attack_target(target) or _target_is_safe(target):
		return false
	_exit_lean()
	_stalk_target = target
	_stalk_pause_timer = 0.0
	_stalk_time_left = STALK_TIME_LIMIT
	state = State.STALK
	return true


func _try_acquire_stalk_target(delta: float) -> void:
	if _attack_cooldown > 0.0 or detect_range <= 0.0 or _is_in_passive_immunity_zone():
		return

	var best_target: Node3D
	var best_rate := 0.0
	for group in [&"player", &"assassins"]:
		for node in get_tree().get_nodes_in_group(group):
			var target := node as Node3D
			if target == self or not _is_valid_attack_target(target):
				continue
			var distance := absf(target.global_position.x - global_position.x)
			if distance > detect_range or _target_is_safe(target):
				continue
			var rate := stalk_trigger_chance_per_sec * lerpf(1.0, 0.4, distance / detect_range)
			if target is Player:
				rate *= player_target_priority_multiplier
			if target.get(&"has_balloon") == true:
				rate *= balloon_detect_multiplier
			if rate > best_rate:
				best_target = target
				best_rate = rate
	if best_target and randf() < 1.0 - exp(-best_rate * delta):
		alert_to_stalk(best_target)


func _process_stalk(delta: float) -> void:
	if not _is_valid_attack_target(_stalk_target):
		_abort_attack()
		return

	var dist_x := _stalk_target.global_position.x - global_position.x
	var abs_dist := absf(dist_x)
	var target_lane_val: Variant = _stalk_target.get(&"current_lane")
	var target_lane: int = int(target_lane_val) if target_lane_val != null else current_lane
	_stalk_time_left -= delta
	if _stalk_time_left <= 0.0 or abs_dist > detect_range * 1.6 or _target_is_safe(_stalk_target):
		_abort_attack()
		return

	if _target_is_looking_at_me(_stalk_target):
		velocity.x = 0.0
		_looking_right = dist_x < 0.0
		if abs_dist < attack_range * 0.8:
			_move_horizontally(1.0 if _looking_right else -1.0, walk_speed * 0.55)
		return

	# Hráč je otočený zády a stopař stojí u kraje obrazovky -> rozběhne se na něj
	if (
		_stalk_target is Player
		and abs_dist >= rush_min_distance
		and not _is_in_passive_immunity_zone()
		and randf() < 1.0 - exp(-rush_chance_per_sec * delta)
	):
		state = State.RUSH
		return

	if target_lane != current_lane and abs_dist <= 4.0:
		move_to_lane(target_lane)

	if target_lane == current_lane and abs_dist <= attack_range and not _is_in_passive_immunity_zone():
		velocity.x = 0.0
		_looking_right = dist_x >= 0.0
		_attack_elapsed = 0.0
		state = State.ATTACK
		return

	# Simuluje nenápadnou chůzi (občas krátce zastaví), ale postupně se přibližuje
	if _stalk_pause_timer > 0.0:
		velocity.x = 0.0
		_stalk_pause_timer -= delta
		return

	if abs_dist > attack_range * 0.75:
		_move_horizontally(signf(dist_x), walk_speed * 0.95)
		if randf() < 0.25 * delta:
			_stalk_pause_timer = randf_range(0.4, 1.0)
	else:
		# Čeká kousek za cílem na vhodný okamžik
		velocity.x = 0.0
		_looking_right = dist_x >= 0.0


func _process_attack(delta: float) -> void:
	if not _is_valid_attack_target(_stalk_target):
		_abort_attack()
		return

	var dist_x := _stalk_target.global_position.x - global_position.x
	var target_lane_val: Variant = _stalk_target.get(&"current_lane")
	var target_lane: int = int(target_lane_val) if target_lane_val != null else current_lane
	if absf(dist_x) > attack_range * 1.15 or target_lane != current_lane:
		if visuals:
			visuals.cancel_attack_windup()
		state = State.STALK
		return

	# Hráč (nebo jiný assassin) se na nás podíval, opřel se, nebo je někdo v zóně imunity -> přerušíme útok
	if _is_in_passive_immunity_zone() or _target_is_safe(_stalk_target) or _target_is_looking_at_me(_stalk_target):
		_abort_attack()
		return

	velocity.x = 0.0
	_looking_right = dist_x >= 0.0
	_attack_elapsed += delta
	if visuals:
		var charge := clampf(_attack_elapsed / maxf(0.05, attack_duration), 0.0, 1.0)
		visuals.prepare_attack(_stalk_target, charge * 0.84)

	if _attack_elapsed >= attack_duration:
		var target := _stalk_target
		_abort_attack(true)
		if target is Player:
			target.defense_requested.emit(self)
		elif target is NpcBase:
			if visuals:
				visuals.play_attack(target)
			target.on_interaction_completed(self, InteractableNpc.InteractionKind.ASSASSINATE)


func _process_rush(_delta: float) -> void:
	if not _is_valid_attack_target(_stalk_target):
		_abort_attack()
		return
	# Hráč se otočil, opřel se nebo je v bezpečí -> výpad zmaří
	if _is_in_passive_immunity_zone() or _target_is_safe(_stalk_target) or _target_is_looking_at_me(_stalk_target):
		_abort_attack()
		return

	var target_lane_val: Variant = _stalk_target.get(&"current_lane")
	if target_lane_val != null:
		move_to_lane(int(target_lane_val))
	var dist_x := _stalk_target.global_position.x - global_position.x
	if absf(dist_x) > attack_range:
		_move_horizontally(signf(dist_x), rush_speed)
		return

	var target := _stalk_target
	_abort_attack(true)
	is_rush_attack = true
	target.defense_requested.emit(self)
	is_rush_attack = false


func _abort_attack(keep_attack_pose: bool = false) -> void:
	if visuals and not keep_attack_pose:
		visuals.cancel_attack_windup()
	velocity.x = 0.0
	_attack_elapsed = 0.0
	_stalk_target = null
	_attack_cooldown = post_abort_cooldown
	state = State.WANDER
	_pick_new_wander_target()


func _evade_danger(danger_x: float) -> void:
	if is_assassin or state == State.DEAD:
		return
	_pending_level_exit = 0
	_exit_lean()
	state = State.EVADE
	var direction := 1.0 if global_position.x >= danger_x else -1.0
	_evade_target_x = clampf(global_position.x + direction * randf_range(3.0, 5.0), level_min_x, level_max_x)
	_evade_timer = randf_range(1.4, 2.1)
	_idle_timer = 0.0


func _process_evade(delta: float) -> void:
	_evade_timer -= delta
	var distance := _evade_target_x - global_position.x
	if absf(distance) > 0.25 and _evade_timer > 0.0:
		_move_horizontally(signf(distance), walk_speed * 1.8)
		return
	velocity.x = 0.0
	state = State.WANDER
	_idle_timer = randf_range(0.6, 1.2)
	_reset_glance_timer()


func _enter_flee() -> void:
	if visuals:
		visuals.cancel_attack_windup()
	if _is_leaning:
		_exit_lean()
	_stalk_target = null
	_attack_elapsed = 0.0
	state = State.FLEE

	if voice_flee and _voice_player:
		_voice_player.volume_db = 0.0
		AudioManager.try_play_crowd_voice_3d(_voice_player, voice_flee, 1.5)

	# Vybere nejbližší platný okraj levelu, ze kterého vede cesta do sousedního levelu
	if can_flee_left and can_flee_right:
		var dist_left := absf(global_position.x - level_min_x)
		var dist_right := absf(level_max_x - global_position.x)
		_flee_exit_side = -1 if dist_left < dist_right else 1
	elif can_flee_right:
		_flee_exit_side = 1
	elif can_flee_left:
		_flee_exit_side = -1
	else:
		_flee_exit_side = 1


func _process_flee(_delta: float) -> void:
	_move_horizontally(float(_flee_exit_side), flee_speed * _flee_speed_factor)
	if _has_finished_level_exit(_flee_exit_side):
		fled_level.emit(self, _flee_exit_side)
		queue_free()


func is_exiting_level() -> bool:
	return state == State.FLEE or _pending_level_exit != 0


func get_exit_side() -> int:
	if state == State.FLEE:
		return _flee_exit_side
	return _pending_level_exit


func _has_finished_level_exit(exit_side: int) -> bool:
	var reached_border := (
		(exit_side < 0 and global_position.x <= level_min_x + 0.3)
		or (exit_side > 0 and global_position.x >= level_max_x - 0.3)
	)
	if not reached_border:
		return false
	# Pojistka proti nekonečné chůzi mimo podlahu
	if (exit_side < 0 and global_position.x <= level_min_x - 14.0) or (exit_side > 0 and global_position.x >= level_max_x + 14.0):
		return true
	return _is_off_screen_on_side(exit_side, 1.6)


func _is_off_screen_on_side(exit_side: int, margin: float = 1.6) -> bool:
	var vp := get_viewport()
	if not vp:
		return true
	var cam := vp.get_camera_3d()
	if not cam:
		return true
	var vp_size := vp.get_visible_rect().size
	var aspect := vp_size.x / maxf(1.0, vp_size.y)
	var half_w := cam.size * aspect * 0.5
	if exit_side < 0:
		return global_position.x <= cam.global_position.x - half_w - margin
	return global_position.x >= cam.global_position.x + half_w + margin

#endregion


#region InteractableNpc Callbacks & Helpers

func _is_in_passive_immunity_zone() -> bool:
	for obj in _overlapping_immunity_zones:
		if is_instance_valid(obj) and obj.is_passive_immunity:
			return true
	return false


func _on_safe_area_entered(area: Area3D) -> void:
	var safe_obj := area as SafeObject
	if safe_obj and safe_obj.is_passive_immunity and safe_obj not in _overlapping_immunity_zones:
		_overlapping_immunity_zones.append(safe_obj)


func _on_safe_area_exited(area: Area3D) -> void:
	var safe_obj := area as SafeObject
	if safe_obj:
		_overlapping_immunity_zones.erase(safe_obj)


func is_safe_from_attack() -> bool:
	return _is_leaning or _is_in_passive_immunity_zone() or state == State.DEAD


func can_be_interacted_by(actor: Node3D) -> bool:
	if is_don:
		if not (actor is Player):
			return false
		if is_player_family_don:
			return bool(don_can_contract_callback.call()) if don_can_contract_callback.is_valid() else true
		return not is_safe_from_attack()
	return not is_safe_from_attack()


func get_interaction_prompt(touch_mode: bool) -> String:
	if is_don and is_player_family_don:
		var action := "Drž prst" if touch_mode else "Drž levé tlačítko"
		return "%s | Úkladná vražda (400 A$)" % action
	return ""


func get_unavailable_prompt() -> String:
	if is_don and is_player_family_don and don_unavailable_reason_callback.is_valid():
		return str(don_unavailable_reason_callback.call())
	return ""


func is_looking_at(target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false
	var target_is_right := target.global_position.x >= global_position.x
	return target_is_right == _looking_right


func on_caught_assassination_attempt(attacker: Node3D) -> void:
	if state == State.DEAD:
		return
	if is_assassin:
		_enter_flee()
	elif is_instance_valid(attacker):
		_evade_danger(attacker.global_position.x)


func on_attack_defended(stun_delay: float = 0.0) -> void:
	if state == State.DEAD:
		return
	_flee_speed_factor = 1.0
	if stun_delay > 0.0:
		if visuals:
			visuals.cancel_attack_windup()
		if _is_leaning:
			_exit_lean()
		_stalk_target = null
		_attack_elapsed = 0.0
		_attack_cooldown = stun_delay + post_abort_cooldown
		velocity.x = 0.0
		state = State.WANDER
		_crit_stun_timer = stun_delay
	else:
		_enter_flee()


func on_interaction_completed(actor: Node3D, kind: InteractableNpc.InteractionKind) -> void:
	if state == State.DEAD:
		return
	if is_don:
		if is_player_family_don and kind == InteractableNpc.InteractionKind.QUEST:
			don_interacted.emit(self, actor)
			return
		if not is_player_family_don and kind == InteractableNpc.InteractionKind.ASSASSINATE:
			rival_don_attacked.emit(self, actor)
			if is_instance_valid(actor):
				_evade_danger(actor.global_position.x)
			return
	if kind == InteractableNpc.InteractionKind.ASSASSINATE:
		_crit_stun_timer = 0.0
		if _is_leaning:
			_exit_lean()
		state = State.DEAD
		collision_layer = 0
		velocity = Vector3.ZERO
		if has_balloon:
			_release_balloon_to_sky()
		has_balloon = false
		if interactable:
			interactable.monitorable = false
			interactable.collision_layer = 0
		if lane_system:
			lane_system.release_slot(self)
			if visuals:
				visuals.position.z = lane_system.get_corpse_z(current_lane)
		if visuals:
			visuals.play_death(actor)
		if voice_death:
			AudioManager.play_sfx(voice_death, 0.0, 0.06)
		died.emit(self, actor)
		_startle_nearby_civilians()
		if not is_assassin and actor and actor.is_in_group(&"player"):
			_alert_nearby_assassins(actor)
		_schedule_corpse_despawn()


func _schedule_corpse_despawn() -> void:
	if corpse_lifetime < 0.0:
		return
	var tween := create_tween()
	if corpse_lifetime > 0.0:
		tween.tween_interval(corpse_lifetime)
	if visuals and corpse_despawn_duration > 0.0:
		tween.set_trans(Tween.TRANS_BACK)
		tween.set_ease(Tween.EASE_IN)
		tween.tween_property(visuals, "scale", Vector3.ZERO, corpse_despawn_duration)
	tween.tween_callback(queue_free)


func _startle_nearby_civilians() -> void:
	for node in get_tree().get_nodes_in_group(&"npcs"):
		var witness := node as NpcBase
		if witness and not witness.is_queued_for_deletion() and absf(witness.global_position.x - global_position.x) <= WITNESS_RANGE:
			witness._evade_danger(global_position.x)


func _alert_nearby_assassins(player_node: Node3D) -> void:
	var assassins: Array[NpcBase] = []
	for node in get_tree().get_nodes_in_group(&"assassins"):
		var npc := node as NpcBase
		if npc and not npc.is_queued_for_deletion() and absf(npc.global_position.x - global_position.x) <= WITNESS_RANGE:
			assassins.append(npc)

	assassins.sort_custom(func(a: NpcBase, b: NpcBase) -> bool:
		return absf(a.global_position.x - global_position.x) < absf(b.global_position.x - global_position.x)
	)

	var alerted := 0
	for npc in assassins:
		if npc.alert_to_stalk(player_node):
			alerted += 1
			if alerted == 2:
				return


func _is_valid_attack_target(target: Variant) -> bool:
	if not is_instance_valid(target) or not (target is Node3D) or target.is_queued_for_deletion():
		return false
	if target is Player:
		return target.is_alive
	if target is NpcBase:
		return target.state != State.DEAD and target.state != State.FLEE
	return false


func _target_is_safe(target: Variant) -> bool:
	if not is_instance_valid(target):
		return false
	if target.has_method(&"is_safe_from_attack"):
		return target.call(&"is_safe_from_attack")
	return false


func _target_is_looking_at_me(target: Variant) -> bool:
	if not is_instance_valid(target):
		return false
	if target.has_method(&"is_looking_at"):
		return target.call(&"is_looking_at", self)
	return false


func _move_horizontally(dir: float, speed: float) -> void:
	velocity.x = dir * speed
	if absf(dir) > 0.01:
		_looking_right = dir > 0.0


func _update_head_look_variety(delta: float) -> void:
	if state in [State.ATTACK, State.RUSH, State.EVADE, State.FLEE, State.DEAD]:
		_camera_glance_time_left = 0.0
		_vertical_look_offset = 0.0
		return

	if _camera_glance_time_left > 0.0:
		_camera_glance_time_left -= delta
		if _camera_glance_time_left <= 0.0:
			_camera_glance_cooldown = randf_range(
				camera_glance_interval_range.x,
				camera_glance_interval_range.y
			)
	else:
		_camera_glance_cooldown -= delta
		if _camera_glance_cooldown <= 0.0:
			_camera_glance_time_left = randf_range(
				camera_glance_duration_range.x,
				camera_glance_duration_range.y
			)

	_vertical_look_timer -= delta
	if _vertical_look_timer <= 0.0:
		# Občas se podívá rovně, občas nahoru nebo dolů
		_vertical_look_offset = 0.0 if randf() < 0.4 else randf_range(-vertical_look_range, vertical_look_range)
		_vertical_look_timer = randf_range(
			vertical_look_interval_range.x,
			vertical_look_interval_range.y
		)


func _update_visuals() -> void:
	if not visuals:
		return

	var origin := visuals.global_position
	var look_point: Vector3
	if _camera_glance_time_left > 0.0:
		# Přirozený pohled směrem do kamery, aby byl obličej dobře čitelný
		var subtle_x := 0.35 if _looking_right else -0.35
		look_point = origin + Vector3(subtle_x, 1.25 + _vertical_look_offset * 0.5, 4.0)
	else:
		var look_offset_x := 3.0 if _looking_right else -3.0
		look_point = origin + Vector3(look_offset_x, 1.25 + _vertical_look_offset, 0.8)

	visuals.look_at_world_point(look_point)

	if _is_leaning:
		visuals.play_state(&"lean")
	elif absf(velocity.x) > 0.1:
		visuals.set_facing_right(velocity.x > 0.0)
		visuals.play_state(&"run", velocity.x)
	else:
		visuals.set_facing_right(_looking_right)
		visuals.play_state(&"idle")

#endregion
