class_name ProceduralCoordinator
extends Node

## Registry used by procedural managers to avoid overlapping occupied regions.

var _occupants: Dictionary = {}


func register_occupant(occupant: Node) -> void:
	if occupant != null:
		_occupants[occupant.get_instance_id()] = weakref(occupant)


func unregister_occupant(occupant: Node) -> void:
	if occupant != null:
		_occupants.erase(occupant.get_instance_id())


func is_area_free(area: Rect2, requester: Node = null) -> bool:
	_cleanup_invalid_occupants()
	for occupant_reference: WeakRef in _occupants.values():
		var occupant: Node = occupant_reference.get_ref() as Node
		if occupant == null or occupant == requester or not occupant.has_method("get_occupancy_rect"):
			continue
		var occupied_area: Rect2 = occupant.call("get_occupancy_rect") as Rect2
		if occupied_area.has_area() and area.intersects(occupied_area):
			return false
	return true


func _cleanup_invalid_occupants() -> void:
	var invalid_ids: Array[int] = []
	for occupant_id: int in _occupants:
		var reference: WeakRef = _occupants[occupant_id] as WeakRef
		if reference.get_ref() == null:
			invalid_ids.append(occupant_id)
	for occupant_id: int in invalid_ids:
		_occupants.erase(occupant_id)
