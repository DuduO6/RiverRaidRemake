class_name EnemyPlane
extends Enemy

## Flies downward with an optional simple diagonal component.

@onready var animated_sprite: AnimatedSprite2D = $Visual/Sprite


func advance(scroll_speed: float, delta: float) -> void:
	if is_destroyed:
		return
	var previous_x: float = global_position.x
	global_position += Vector2(
		horizontal_direction * movement_speed,
		scroll_speed + additional_vertical_speed
	) * delta
	_update_visual_state(global_position.x - previous_x)


func get_visual_state() -> StringName:
	return animated_sprite.animation


func _update_visual_state(horizontal_displacement: float) -> void:
	if horizontal_displacement < -0.01:
		animated_sprite.animation = &"bank_left"
	elif horizontal_displacement > 0.01:
		animated_sprite.animation = &"bank_right"
	else:
		animated_sprite.animation = &"idle"
