class_name Player
extends CharacterBody3D

enum InteractionHint { NONE, APPROACH, TALK, QUEST_UNAVAILABLE, PROTECTED, ATTACK, WAIT, RELEASE }

signal interaction_started(target: InteractableNpc, kind: InteractableNpc.InteractionKind)
signal interaction_progress_changed(progress: float, kind: InteractableNpc.InteractionKind)
signal interaction_cancelled
signal interaction_completed(target: InteractableNpc, kind: InteractableNpc.InteractionKind)
signal interaction_hint_changed(hint: InteractionHint)
signal safe_state_changed(is_safe: bool, can_lean: bool)
signal lean_state_changed(is_leaning: bool)
signal defense_requested(attacker: Node3D)
signal killed_by_assassin(attacker: Node3D, death_animation: Tween)

const INTERACTABLE_NPC_MASK: int = 1 << 1 # Layer 2: InteractableNPC
const BALLOON_SCENE: PackedScene = preload("res://src/characters/balloon_visual.tscn")

@export var visuals: CharacterVisuals
@export var safe_detector: Area3D

@export_group("Movement")
@export var move_speed: float = 4.5
@export var gravity: float = 18.0

@export_group("Interaction (Kartáček & Quest)")
@export var interact_range: float = 2.0
## Krátké okno pro reakci hráče, aby stihl pustit tlačítko myši, když se NPC otočí.
@export var reaction_grace_time: float = 0.22
@export var raycast_length: float = 250.0

@export_group("Lean / Safe")
@export var lean_cooldown: float = 1.5

@export_group("Audio (SFX)")
@export var sfx_step_default: AudioStream = preload("res://assets/audio/step_asphalt.tres")
@export var step_interval: float = 0.32
@export var sfx_lane_switch: AudioStream = preload("res://assets/sfx/sfx/swing.mp3")
@export var sfx_lean_start: AudioStream = preload("res://assets/sfx/sfx/umbrella in.mp3")
@export var sfx_lean_stop: AudioStream = preload("res://assets/sfx/sfx/umbrella out.mp3")
@export var sfx_attack_swing: AudioStream = preload("res://assets/sfx/sfx/slap_swing_1.mp3")
@export var sfx_balloon_pop: AudioStream = preload("res://assets/sfx/sfx/balloonPop.mp3")

var has_balloon: bool = false:
	set(value):
		has_balloon = value
		_sync_balloon_visual()
var has_battery: bool = false
var has_combined_item: bool = false
var is_combining: bool = false
var can_finish_match_early: bool = false
var is_alive: bool = true
var movement_locked: bool = false
var current_lane: int = 0
var lane_system: LaneSystem = null

var _balloon_instance: Node3D = null
var _lane_tween: Tween = null
var _name_marker: Node3D = null
var _name_marker_base_y: float = 0.0
var _pending_lane_target: InteractableNpc = null

var _cursor_world_point: Vector3 = Vector3.ZERO
var _looking_right: bool = true

var _overlapping_safe_objects: Array[SafeObject] = []
var _current_lean_object: SafeObject = null
var _prompted_lean_object: SafeObject = null
var _lean_align_tween: Tween = null
var _is_leaning: bool = false
var _lean_time_left: float = 0.0
var _lean_cooldown_left: float = 0.0
var _last_reported_safe: bool = false
var _last_reported_can_lean: bool = false

var _active_target: InteractableNpc = null
var _hovered_glow_target: InteractableNpc = null
var _interaction_hint: InteractionHint = InteractionHint.NONE
var _interact_elapsed: float = 0.0
var _caught_grace_elapsed: float = 0.0
var _footstep_override: AudioStream = null
var _step_timer: float = 0.0


func _ready() -> void:
	add_to_group(&"player")
	collision_layer = 0
	collision_mask = 1 # Layer 1: WorldGeometry

	if visuals:
		visuals.hit_frame.connect(_on_attack_hit)

	if safe_detector:
		safe_detector.area_entered.connect(_on_safe_area_entered)
		safe_detector.area_exited.connect(_on_safe_area_exited)

	_name_marker = get_node_or_null("NameMarker") as Node3D
	if _name_marker:
		_name_marker_base_y = _name_marker.position.y

	_sync_balloon_visual()


func set_lane_system(sys: LaneSystem, initial_lane: int = 0) -> void:
	lane_system = sys
	move_to_lane(initial_lane, true)


func set_footstep_stream(stream: AudioStream) -> void:
	_footstep_override = stream


func set_intro_marker_visible(marker_visible: bool) -> void:
	var marker := get_node_or_null("%PlayerMarker") as Node3D
	if marker:
		marker.visible = marker_visible


func move_to_lane(target_lane: int, instant: bool = false) -> void:
	if not lane_system:
		current_lane = clampi(target_lane, 0, LaneSystem.LANE_COUNT - 1)
		return
	var clamped := lane_system.clamp_lane(target_lane)
	if clamped == current_lane and not instant:
		return
	if _is_leaning:
		_stop_leaning()
	current_lane = clamped

	# Fyzické tělo zůstává na z = 0 ve své kolizní vrstvě pruhu; posouvá se pouze vizuál
	global_position.z = 0.0
	collision_layer = lane_system.get_lane_collision_layer(clamped)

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
		if _name_marker:
			_name_marker.position.z = target_z
			_name_marker.position.y = _name_marker_base_y * target_scale + target_y
		return

	var dur := lane_system.transition_duration
	if sfx_lane_switch:
		AudioManager.play_sfx(sfx_lane_switch, -8.0, 0.08)
	_lane_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if visuals:
		# V ortografické kameře mění Z pouze pořadí vykreslení — přepneme hned, aby hlavy neprolétaly skrz ostatní
		visuals.position.z = target_z
		_lane_tween.tween_property(visuals, "scale", Vector3.ONE * target_scale, dur)
		_lane_tween.tween_property(visuals, "position:y", target_y, dur)
	if _name_marker:
		_name_marker.position.z = target_z
		_lane_tween.tween_property(_name_marker, "position:y", _name_marker_base_y * target_scale + target_y, dur)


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


func _physics_process(delta: float) -> void:
	if not is_alive:
		return

	_update_lean_timers(delta)
	_handle_lean_input()
	_handle_lane_input()
	_handle_movement(delta)
	_update_gaze_and_visuals()
	_handle_interaction(delta)
	_emit_safe_state_if_changed()


func _handle_lane_input() -> void:
	if movement_locked or is_instance_valid(_active_target):
		return
	if Input.is_action_just_pressed(&"move_up"):
		_pending_lane_target = null
		move_to_lane(current_lane + 1)
	elif Input.is_action_just_pressed(&"move_down"):
		_pending_lane_target = null
		move_to_lane(current_lane - 1)


func set_movement_locked(locked: bool) -> void:
	movement_locked = locked
	if locked:
		_cancel_interaction()
		_set_interaction_hint(InteractionHint.NONE)


func set_combining(combining: bool) -> void:
	is_combining = combining
	if combining:
		if _is_leaning:
			_stop_leaning()
		_cancel_interaction()
		_set_interaction_hint(InteractionHint.NONE)


func _handle_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	if movement_locked:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	var input_x := Input.get_axis(&"move_left", &"move_right")

	if _is_leaning:
		# Pohybem do strany se hráč může z opření plynule uvolnit
		if absf(input_x) > 0.1:
			_stop_leaning()
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			move_and_slide()
			return

	velocity.x = input_x * move_speed
	velocity.z = 0.0
	move_and_slide()
	_update_footsteps(delta)


func _update_footsteps(delta: float) -> void:
	if absf(velocity.x) > 0.1 and is_on_floor():
		_step_timer -= delta
		if _step_timer <= 0.0:
			var stream := _footstep_override if _footstep_override else sfx_step_default
			if stream:
				AudioManager.play_sfx(stream, -10.0, 0.08)
			_step_timer = step_interval
	else:
		_step_timer = minf(_step_timer, 0.08)


func _update_gaze_and_visuals() -> void:
	if not visuals:
		return

	if is_combining:
		visuals.look_down_at_hands()
		visuals.play_state(&"combine")
		return

	if _is_leaning:
		visuals.look_forward()
		visuals.play_state(&"lean")
		return

	_cursor_world_point = get_cursor_world_point()
	_looking_right = _cursor_world_point.x >= global_position.x
	visuals.look_at_world_point(_cursor_world_point)

	if absf(velocity.x) > 0.1:
		visuals.set_facing_right(velocity.x > 0.0)
		visuals.play_state(&"run", velocity.x)
	else:
		visuals.set_facing_right(_looking_right)
		visuals.play_state(&"idle")


func _update_lean_timers(delta: float) -> void:
	if _lean_cooldown_left > 0.0:
		_lean_cooldown_left = maxf(0.0, _lean_cooldown_left - delta)

	if _is_leaning and _current_lean_object and _current_lean_object.max_lean_duration > 0.0:
		_lean_time_left -= delta
		if _lean_time_left <= 0.0:
			_stop_leaning()


func _handle_lean_input() -> void:
	if movement_locked:
		return
	if not Input.is_action_just_pressed(&"lean"):
		return

	if _is_leaning:
		_stop_leaning()
		return

	var lean_obj := _get_available_lean_object()
	if lean_obj:
		_start_leaning(lean_obj)


func _start_leaning(safe_obj: SafeObject) -> void:
	_cancel_interaction()
	_is_leaning = true
	_current_lean_object = safe_obj
	_lean_time_left = safe_obj.max_lean_duration
	safe_obj.register_occupant(self)
	if _lean_align_tween and _lean_align_tween.is_valid():
		_lean_align_tween.kill()
	_lean_align_tween = create_tween()
	_lean_align_tween.set_trans(Tween.TRANS_QUAD)
	_lean_align_tween.set_ease(Tween.EASE_OUT)
	_lean_align_tween.tween_property(self, "global_position:x", safe_obj.global_position.x, 0.18)
	if sfx_lean_start:
		AudioManager.play_sfx(sfx_lean_start, -6.0, 0.05)
	lean_state_changed.emit(true)


func _stop_leaning() -> void:
	if not _is_leaning:
		return
	_is_leaning = false
	if _lean_align_tween and _lean_align_tween.is_valid():
		_lean_align_tween.kill()
	if _current_lean_object:
		_current_lean_object.unregister_occupant(self)
		_current_lean_object = null
	_lean_cooldown_left = lean_cooldown
	if sfx_lean_stop:
		AudioManager.play_sfx(sfx_lean_stop, -6.0, 0.05)
	lean_state_changed.emit(false)


func _get_available_lean_object() -> SafeObject:
	if _lean_cooldown_left > 0.0:
		return null
	for obj in _overlapping_safe_objects:
		if is_instance_valid(obj) and obj.can_lean(self):
			return obj
	return null


func _is_in_passive_immunity_zone() -> bool:
	for obj in _overlapping_safe_objects:
		if is_instance_valid(obj) and obj.is_passive_immunity:
			return true
	return false


func is_safe_from_attack() -> bool:
	return _is_leaning or _is_in_passive_immunity_zone()


func is_looking_right() -> bool:
	return _looking_right


## Vrací true, pokud se hráč dívá směrem k danému uzlu (odvrácení útoku NPC assassina).
func is_looking_at(target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false
	var target_is_right := target.global_position.x >= global_position.x
	return target_is_right == _looking_right


func _handle_interaction(delta: float) -> void:
	if _is_leaning or movement_locked:
		_cancel_interaction()
		_set_hovered_glow_target(null)
		_set_interaction_hint(InteractionHint.NONE)
		return

	var hovered := _pick_npc_under_cursor()
	var focus := _active_target if is_instance_valid(_active_target) else hovered
	_set_hovered_glow_target(focus)
	_set_interaction_hint(_get_interaction_hint(focus))

	if Input.is_action_just_pressed(&"interact"):
		_pending_lane_target = null
		if hovered and hovered.get_lane_index() != current_lane:
			move_to_lane(hovered.get_lane_index())
			_pending_lane_target = hovered
		else:
			_try_begin_interaction(hovered)

	if is_instance_valid(_pending_lane_target):
		if not Input.is_action_pressed(&"interact"):
			_pending_lane_target = null
		elif not (_lane_tween and _lane_tween.is_running()):
			var pending := _pending_lane_target
			_pending_lane_target = null
			_try_begin_interaction(pending)

	if not is_instance_valid(_active_target):
		_cancel_interaction()
		return

	if not Input.is_action_pressed(&"interact"):
		_cancel_interaction()
		return

	if (
		not is_instance_valid(_active_target)
		or _active_target.get_lane_index() != current_lane
		or not _is_within_interact_range(_active_target)
		or not _active_target.can_be_interacted_by(self)
		or (_active_target.interaction_kind == InteractableNpc.InteractionKind.ASSASSINATE and _is_in_passive_immunity_zone())
	):
		_cancel_interaction()
		return

	var real_delta := delta / maxf(Engine.time_scale, 0.01)

	# Kontrola, zda se cíl neotočil směrem k hráči
	if _active_target.is_looking_at(self):
		_caught_grace_elapsed += real_delta
		if _caught_grace_elapsed >= reaction_grace_time:
			_active_target.notify_caught_attempt(self)
			_cancel_interaction()
		return
	else:
		_caught_grace_elapsed = 0.0

	_interact_elapsed += real_delta
	var duration := maxf(0.05, _active_target.interaction_duration)
	var progress := clampf(_interact_elapsed / duration, 0.0, 1.0)
	if visuals and _active_target.interaction_kind == InteractableNpc.InteractionKind.ASSASSINATE:
		visuals.prepare_attack(_active_target.get_character_root(), progress)
	interaction_progress_changed.emit(progress, _active_target.interaction_kind)

	if _interact_elapsed >= duration:
		var completed_target := _active_target
		var completed_kind := completed_target.interaction_kind
		_set_quest_npc_name_visible(completed_target, false)
		_active_target = null
		_interact_elapsed = 0.0
		_caught_grace_elapsed = 0.0

		if completed_kind == InteractableNpc.InteractionKind.ASSASSINATE and visuals:
			visuals.play_attack(completed_target.get_character_root())

		completed_target.complete_interaction(self)
		interaction_completed.emit(completed_target, completed_kind)


func _try_begin_interaction(target: InteractableNpc) -> void:
	if not is_instance_valid(target):
		return
	if target.get_lane_index() != current_lane:
		return
	var blocked_by_immunity := (
		target.interaction_kind == InteractableNpc.InteractionKind.ASSASSINATE
		and _is_in_passive_immunity_zone()
	)
	if not blocked_by_immunity and _is_within_interact_range(target) and target.can_be_interacted_by(self):
		_active_target = target
		_interact_elapsed = 0.0
		_caught_grace_elapsed = 0.0
		_set_quest_npc_name_visible(_active_target, true)
		interaction_started.emit(_active_target, _active_target.interaction_kind)
		interaction_progress_changed.emit(0.0, _active_target.interaction_kind)


func _set_quest_npc_name_visible(target: InteractableNpc, show_name: bool) -> void:
	if not is_instance_valid(target):
		return
	var root := target.get_character_root()
	if root is QuestNpc:
		(root as QuestNpc).set_name_visible(show_name)


func _set_hovered_glow_target(target: InteractableNpc) -> void:
	var prev_valid := is_instance_valid(_hovered_glow_target)
	if prev_valid and target == _hovered_glow_target:
		return
	if prev_valid:
		_apply_npc_hover_glow(_hovered_glow_target, false)
	_hovered_glow_target = target if is_instance_valid(target) else null
	if _hovered_glow_target:
		_apply_npc_hover_glow(_hovered_glow_target, true)


func _apply_npc_hover_glow(target: Variant, enabled: bool) -> void:
	if not is_instance_valid(target) or not (target is InteractableNpc):
		return
	var root := (target as InteractableNpc).get_character_root()
	if not is_instance_valid(root):
		return
	var target_visuals := root.get(&"visuals") as CharacterVisuals
	if target_visuals:
		target_visuals.set_hover_glow(enabled)


func _get_interaction_hint(target: InteractableNpc) -> InteractionHint:
	if not target:
		return InteractionHint.NONE
	if not _is_within_interact_range(target):
		return InteractionHint.APPROACH
	if target.interaction_kind == InteractableNpc.InteractionKind.QUEST:
		return InteractionHint.TALK if target.can_be_interacted_by(self) else InteractionHint.QUEST_UNAVAILABLE
	if not target.can_be_interacted_by(self):
		return InteractionHint.PROTECTED
	if target.is_looking_at(self):
		return InteractionHint.RELEASE if target == _active_target else InteractionHint.WAIT
	return InteractionHint.ATTACK


func _set_interaction_hint(hint: InteractionHint) -> void:
	if hint != _interaction_hint:
		_interaction_hint = hint
		interaction_hint_changed.emit(hint)


func _cancel_interaction() -> void:
	if visuals:
		visuals.cancel_attack_windup()
	if not _active_target:
		return
	_set_quest_npc_name_visible(_active_target, false)
	_active_target = null
	_interact_elapsed = 0.0
	_caught_grace_elapsed = 0.0
	interaction_cancelled.emit()


func _is_within_interact_range(target: InteractableNpc) -> bool:
	var root := target.get_character_root()
	return absf(root.global_position.x - global_position.x) <= interact_range


func _pick_npc_under_cursor() -> InteractableNpc:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return null

	var mouse_pos := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_end := ray_origin + camera.project_ray_normal(mouse_pos) * raycast_length

	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end, INTERACTABLE_NPC_MASK)
	query.collide_with_areas = true
	query.collide_with_bodies = false

	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if result.is_empty():
		return null

	return result.get("collider") as InteractableNpc


func on_killed_by_assassin(attacker: Node3D) -> void:
	if not is_alive or is_safe_from_attack():
		return
	is_alive = false
	velocity = Vector3.ZERO
	_cancel_interaction()
	_stop_leaning()
	is_combining = false
	if has_balloon and sfx_balloon_pop:
		AudioManager.play_sfx(sfx_balloon_pop, -2.0, 0.06)
	has_balloon = false
	has_combined_item = false
	collision_layer = 0
	if lane_system:
		lane_system.release_slot(self)
		if visuals:
			visuals.position.z = lane_system.get_corpse_z(current_lane)
	var death_animation := visuals.play_death(attacker) if visuals else null
	killed_by_assassin.emit(attacker, death_animation)


func _on_attack_hit() -> void:
	if sfx_attack_swing:
		AudioManager.play_sfx(sfx_attack_swing, -3.0, 0.08)


func _on_safe_area_entered(area: Area3D) -> void:
	var safe_obj := area as SafeObject
	if safe_obj and safe_obj not in _overlapping_safe_objects:
		_overlapping_safe_objects.append(safe_obj)
		if safe_obj.is_passive_immunity:
			safe_obj.set_player_inside(true)


func _on_safe_area_exited(area: Area3D) -> void:
	var safe_obj := area as SafeObject
	if safe_obj:
		_overlapping_safe_objects.erase(safe_obj)
		if safe_obj.is_passive_immunity:
			safe_obj.set_player_inside(false)
		if safe_obj == _current_lean_object:
			_stop_leaning()


func _emit_safe_state_if_changed() -> void:
	var now_safe := is_safe_from_attack()
	var available_lean := null if _is_leaning or movement_locked else _get_available_lean_object()
	if available_lean != _prompted_lean_object:
		if is_instance_valid(_prompted_lean_object):
			_prompted_lean_object.set_prompt_visible(false)
		_prompted_lean_object = available_lean
		if is_instance_valid(_prompted_lean_object):
			_prompted_lean_object.set_prompt_visible(true)
	var now_can_lean := available_lean != null
	if now_safe != _last_reported_safe or now_can_lean != _last_reported_can_lean:
		_last_reported_safe = now_safe
		_last_reported_can_lean = now_can_lean
		safe_state_changed.emit(now_safe, now_can_lean)


## Vrátí pozici kurzoru promítnutou na rovinu postavy
func get_cursor_world_point(camera_z_offset: float = 1.5) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return global_position + Vector3.FORWARD

	var mouse_pos := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_dir := camera.project_ray_normal(mouse_pos)

	# Svislá rovina kolmá na osu Z před skutečným vizuálem postavy (funguje ve všech 3 pruzích)
	var base_z := visuals.global_position.z if visuals else global_position.z
	var target_z := base_z + camera_z_offset
	var plane := Plane(Vector3.BACK, target_z)

	var hit_point = plane.intersects_ray(ray_origin, ray_dir)
	if hit_point != null:
		return hit_point

	return Vector3(global_position.x, global_position.y, target_z)
