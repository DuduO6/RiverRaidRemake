class_name Boat
extends Enemy

## Follows the scrolling river while reversing before either navigable bank.

@export_range(0.0, 100.0, 1.0) var bank_clearance: float = 8.0

@onready var animated_sprite: AnimatedSprite2D = $Visual/Sprite


func initialize(river: RiverGenerator, initial_direction: float, new_event_id: StringName = &"") -> void:
	super.initialize(river, initial_direction, new_event_id)
	_update_visual_direction()


func advance(scroll_speed: float, delta: float) -> void:
	if is_destroyed:
		return

	global_position.y += scroll_speed * delta
	var navigable_interval: Vector2 = _get_navigable_interval()
	var proposed_x: float = global_position.x + horizontal_direction * movement_speed * delta
	if proposed_x <= navigable_interval.x:
		global_position.x = navigable_interval.x
		horizontal_direction = 1.0
	elif proposed_x >= navigable_interval.y:
		global_position.x = navigable_interval.y
		horizontal_direction = -1.0
	else:
		global_position.x = proposed_x
	_update_visual_direction()


func revalidate_after_resize() -> void:
	if river_generator == null or is_destroyed:
		return
	var interval: Vector2 = _get_navigable_interval()
	global_position.x = clampf(global_position.x, interval.x, interval.y)


func _get_navigable_interval() -> Vector2:
	var intervals: Array[Vector2] = river_generator.get_navigable_x_intervals(
		global_position.y,
		get_collision_half_size(),
		bank_clearance
	)
	if intervals.is_empty():
		return river_generator.get_base_navigable_x_interval(
			global_position.y, get_collision_half_size(), bank_clearance
		)
	for interval: Vector2 in intervals:
		if global_position.x >= interval.x and global_position.x <= interval.y:
			return interval
	var nearest: Vector2 = intervals[0]
	var nearest_distance: float = minf(
		absf(global_position.x - nearest.x), absf(global_position.x - nearest.y)
	)
	for interval: Vector2 in intervals:
		var distance: float = minf(
			absf(global_position.x - interval.x), absf(global_position.x - interval.y)
		)
		if distance < nearest_distance:
			nearest = interval
			nearest_distance = distance
	return nearest


func get_visual_direction() -> StringName:
	return animated_sprite.animation


func _update_visual_direction() -> void:
	if horizontal_direction < 0.0:
		animated_sprite.animation = &"left"
		collision_shape.position.x = 3.0
	elif horizontal_direction > 0.0:
		animated_sprite.animation = &"right"
		collision_shape.position.x = -3.0
