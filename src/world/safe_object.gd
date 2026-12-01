@tool
class_name SafeObject
extends Area3D

## Pokud je true (např. zóna kolem Padrina Pacata), postava je v bezpečí automaticky bez nutnosti mačkat opření.
@export var is_passive_immunity: bool = false
## Pokud je true a jde o pasivní zónu, podřízený Sprite3D automaticky přebírá šířku a výšku z CollisionShape3D (BoxShape3D).
@export var sync_visual_to_shape: bool = true
## Pruh, ve kterém se objekt nachází (0 = přední, 1 = střední, 2 = zadní).
@export_range(0, 2) var lane_index: int = 2
## Jak dlouho se může hráč o objekt opírat (v sekundách). 0 = bez omezení.
@export var max_lean_duration: float = 4.0
## Kolik postav se může o objekt opírat najednou (využijí i NPC).
@export var max_occupants: int = 1

var _occupants: Array[Node3D] = []
var _base_y: float = 0.0
var _base_y_recorded: bool = false
var _zone_visual: Sprite3D = null
var _base_visual_alpha: float = 1.0
var _visual_tween: Tween = null


func _ready() -> void:
	_zone_visual = _find_zone_visual()
	if _zone_visual:
		_base_visual_alpha = _zone_visual.modulate.a
	_sync_zone_visual()
	if Engine.is_editor_hint():
		return
	set_process(false)
	add_to_group(&"safe_objects")
	collision_layer = 1 << 2 # Layer 3: SafeObjects
	collision_mask = 0
	monitoring = false
	monitorable = true
	_base_y = position.y
	_base_y_recorded = true
	if is_passive_immunity and _zone_visual:
		_zone_visual.modulate.a = 0.0
		_zone_visual.visible = false


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		_sync_zone_visual()


func set_player_inside(inside: bool) -> void:
	if not is_passive_immunity or not _zone_visual:
		return
	if _visual_tween and _visual_tween.is_valid():
		_visual_tween.kill()
	if inside:
		_zone_visual.visible = true
	_visual_tween = create_tween()
	_visual_tween.tween_property(
		_zone_visual,
		"modulate:a",
		_base_visual_alpha if inside else 0.0,
		0.18
	)
	if not inside:
		_visual_tween.tween_callback(func() -> void: _zone_visual.visible = false)


func _find_zone_visual() -> Sprite3D:
	for child in get_children():
		if child is Sprite3D:
			return child as Sprite3D
	return null


func _sync_zone_visual() -> void:
	if not is_passive_immunity or not sync_visual_to_shape:
		return
	var col: CollisionShape3D = null
	var sprite := _find_zone_visual()
	for child in get_children():
		if child is CollisionShape3D:
			col = child as CollisionShape3D
			break
	if not col or not sprite or not (col.shape is BoxShape3D) or not sprite.texture:
		return
	var box := col.shape as BoxShape3D
	var tex_size := sprite.texture.get_size() * sprite.pixel_size
	if tex_size.x <= 0.0001 or tex_size.y <= 0.0001:
		return
	sprite.position.x = col.position.x
	sprite.position.y = col.position.y
	sprite.scale = Vector3(box.size.x / tex_size.x, box.size.y / tex_size.y, 1.0)


func set_prompt_visible(show_prompt: bool) -> void:
	var prompt := get_node_or_null("LeanPrompt") as Node3D
	if prompt:
		var touch_mode := false
		if not Engine.is_editor_hint():
			var platform_input := get_node_or_null("/root/PlatformInput")
			if platform_input and platform_input.has_method("is_touch_controls_active"):
				touch_mode = bool(platform_input.is_touch_controls_active())
		prompt.visible = show_prompt and not is_passive_immunity and not touch_mode


func align_to_lane_system(lane_system: LaneSystem) -> void:
	if is_passive_immunity or not lane_system:
		return
	if not _base_y_recorded:
		_base_y = position.y
		_base_y_recorded = true
	# Fyzická detekční zóna zůstává na z = 0 (pro SafeDetector postav), vizuál se posune za pruh
	global_position.z = 0.0
	var target_z := lane_system.get_safe_object_z(lane_index)
	var s := lane_system.get_lane_scale(lane_index)
	var y_off := lane_system.get_lane_y_offset(lane_index)
	position.y = _base_y + y_off
	for child in get_children():
		if child is Node3D and not (child is CollisionShape3D):
			if child.name == &"LeanPrompt":
				child.position.z = target_z + 0.35
			else:
				child.position.z = target_z
			child.scale = Vector3(s, s, 1.0)


func can_lean(actor: Node3D) -> bool:
	_prune_invalid_occupants()
	if is_passive_immunity:
		return false
	if actor and actor.get(&"current_lane") != null and int(actor.get(&"current_lane")) != lane_index:
		return false
	if actor in _occupants:
		return true
	return _occupants.size() < max_occupants


func register_occupant(actor: Node3D) -> void:
	_prune_invalid_occupants()
	if actor not in _occupants:
		_occupants.append(actor)


func unregister_occupant(actor: Node3D) -> void:
	_occupants.erase(actor)
	_prune_invalid_occupants()


func _prune_invalid_occupants() -> void:
	for i in range(_occupants.size() - 1, -1, -1):
		if not is_instance_valid(_occupants[i]):
			_occupants.remove_at(i)
