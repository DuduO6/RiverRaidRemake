class_name Helicopter
extends Enemy

## Crosses the viewport laterally while inheriting the scenario scroll once.

@onready var animated_sprite: AnimatedSprite2D = $Visual/Sprite


func initialize(river: RiverGenerator, initial_direction: float, new_event_id: StringName = &"") -> void:
	super.initialize(river, initial_direction, new_event_id)
	_update_visual_direction()


func advance(scroll_speed: float, delta: float) -> void:
	if is_destroyed:
		return
	global_position += Vector2(
		horizontal_direction * movement_speed,
		scroll_speed + additional_vertical_speed
	) * delta
	_update_visual_direction()


func _update_visual_direction() -> void:
	if horizontal_direction > 0.0:
		animated_sprite.flip_h = true
	elif horizontal_direction < 0.0:
		animated_sprite.flip_h = false
