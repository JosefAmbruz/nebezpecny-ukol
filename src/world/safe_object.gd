class_name SafeObject
extends Area3D

## Pokud je true (např. zóna kolem Padrina Pacata), postava je v bezpečí automaticky bez nutnosti mačkat opření.
@export var is_passive_immunity: bool = false
## Pruh, ve kterém se objekt nachází (0 = přední, 1 = střední, 2 = zadní).
@export_range(0, 2) var lane_index: int = 2
## Jak dlouho se může hráč o objekt opírat (v sekundách). 0 = bez omezení.
@export var max_lean_duration: float = 4.0
## Kolik postav se může o objekt opírat najednou (využijí i NPC).
@export var max_occupants: int = 2

var _occupants: Array[Node3D] = []
var _base_y: float = 0.0
var _base_y_recorded: bool = false


func _ready() -> void:
	add_to_group(&"safe_objects")
	collision_layer = 1 << 2 # Layer 3: SafeObjects
	collision_mask = 0
	monitoring = false
	monitorable = true
	_base_y = position.y
	_base_y_recorded = true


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
			child.position.z = target_z
			child.scale = Vector3(s, s, 1.0)


func can_lean(actor: Node3D) -> bool:
	if is_passive_immunity:
		return false
	if actor and actor.get(&"current_lane") != null and int(actor.get(&"current_lane")) != lane_index:
		return false
	if actor in _occupants:
		return true
	return _occupants.size() < max_occupants


func register_occupant(actor: Node3D) -> void:
	if actor not in _occupants:
		_occupants.append(actor)


func unregister_occupant(actor: Node3D) -> void:
	_occupants.erase(actor)
