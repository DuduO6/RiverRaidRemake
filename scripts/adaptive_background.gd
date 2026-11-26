class_name AdaptiveBackground
extends ColorRect

## Keeps the temporary background aligned with the adaptive logical viewport.


func _ready() -> void:
	_update_rect()
	get_viewport().size_changed.connect(_update_rect)


func _update_rect() -> void:
	position = Vector2.ZERO
	size = GameDimensions.viewport_size(self)
