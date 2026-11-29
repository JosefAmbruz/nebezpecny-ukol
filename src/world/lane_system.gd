class_name LaneSystem
extends Node

## Počet diskrétních pruhů: 0 = Přední (nejblíž kameře), 1 = Střední, 2 = Zadní (u zdi).
const LANE_COUNT: int = 3
## Fyzikální vrstvy pro jednotlivé pruhy: Layer 4 = Lane0, Layer 5 = Lane1, Layer 6 = Lane2.
const LANE_LAYER_FIRST_BIT: int = 3

@export var lane_scales: Array[float] = [1.0, 0.88, 0.78]
@export var lane_y_offsets: Array[float] = [0.0, 0.35, 0.70]
## Garantovaně oddělená vizuální Z pásma (každý pruh má 36 m = místo až pro 17 postav bez prolínání).
@export var lane_character_z_starts: Array[float] = [6.0, -30.0, -66.0]
## Vizuální Z pro SafeObject v daném pruhu: za všemi postavami v pruhu, ale před zadnějším pruhem.
@export var lane_safe_object_z: Array[float] = [4.0, -32.0, -68.0]
## Vizuální Z pro mrtvoly v daném pruhu: vždy před všemi živými postavami v pruhu, ale za bližším pruhem.
@export var lane_corpse_z: Array[float] = [38.0, 2.0, -34.0]
## Rozestup mezi sub-sloty v rámci stejného pruhu (větší než hloubka 3D hlavy + vlasů + obrysu + balónku).
@export var sub_slot_spacing: float = 1.8
@export var transition_duration: float = 0.22

## lane_index -> Dictionary(slot_idx: int -> instance_id: int)
var _occupied_slots: Array[Dictionary] = [{}, {}, {}]
## instance_id: int -> Vector2i(lane_index, slot_idx)
var _actor_slot: Dictionary = {}


func clamp_lane(lane_index: int) -> int:
	return clampi(lane_index, 0, LANE_COUNT - 1)


func get_lane_collision_layer(lane_index: int) -> int:
	return 1 << (LANE_LAYER_FIRST_BIT + clamp_lane(lane_index))


func get_lane_scale(lane_index: int) -> float:
	var idx := clamp_lane(lane_index)
	return lane_scales[idx] if idx < lane_scales.size() else 1.0


func get_lane_y_offset(lane_index: int) -> float:
	var idx := clamp_lane(lane_index)
	return lane_y_offsets[idx] if idx < lane_y_offsets.size() else 0.0


func get_safe_object_z(lane_index: int) -> float:
	var idx := clamp_lane(lane_index)
	return lane_safe_object_z[idx] if idx < lane_safe_object_z.size() else -68.0


func get_corpse_z(lane_index: int) -> float:
	var idx := clamp_lane(lane_index)
	return lane_corpse_z[idx] if idx < lane_corpse_z.size() else 38.0


## Přiřadí postavě unikátní volný vizuální Z sub-slot v cílovém pruhu a uvolní její předchozí slot.
func claim_slot(actor: Object, lane_index: int) -> float:
	var target_lane := clamp_lane(lane_index)
	var actor_id := actor.get_instance_id()

	if _actor_slot.has(actor_id):
		var prev: Vector2i = _actor_slot[actor_id]
		if prev.x == target_lane:
			return _slot_to_z(target_lane, prev.y)
		_occupied_slots[prev.x].erase(prev.y)
		_actor_slot.erase(actor_id)

	_prune_invalid_slots(target_lane)

	var slot_idx := 0
	while _occupied_slots[target_lane].has(slot_idx):
		slot_idx += 1

	_occupied_slots[target_lane][slot_idx] = actor_id
	_actor_slot[actor_id] = Vector2i(target_lane, slot_idx)
	return _slot_to_z(target_lane, slot_idx)


func release_slot(actor: Object) -> void:
	if not actor:
		return
	var actor_id := actor.get_instance_id()
	if not _actor_slot.has(actor_id):
		return
	var prev: Vector2i = _actor_slot[actor_id]
	_occupied_slots[prev.x].erase(prev.y)
	_actor_slot.erase(actor_id)


func clear_all_slots() -> void:
	for d in _occupied_slots:
		d.clear()
	_actor_slot.clear()


func _slot_to_z(lane_index: int, slot_idx: int) -> float:
	var base_z := lane_character_z_starts[lane_index] if lane_index < lane_character_z_starts.size() else 0.0
	return base_z + float(slot_idx) * sub_slot_spacing


func _prune_invalid_slots(lane_index: int) -> void:
	var stale: Array[int] = []
	for slot_idx in _occupied_slots[lane_index].keys():
		var aid: int = _occupied_slots[lane_index][slot_idx]
		if not is_instance_id_valid(aid):
			stale.append(slot_idx)
	for slot_idx in stale:
		var aid: int = _occupied_slots[lane_index][slot_idx]
		_occupied_slots[lane_index].erase(slot_idx)
		_actor_slot.erase(aid)
