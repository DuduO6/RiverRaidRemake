class_name GameDimensions
extends RefCounted

## Central reference dimensions and helpers for adaptive logical viewports.

const REFERENCE_SIZE: Vector2 = Vector2(1600.0, 900.0)
const PLAYER_VERTICAL_RATIO: float = 0.875


static func viewport_size(context: Node) -> Vector2:
	return context.get_viewport().get_visible_rect().size


static func viewport_rect(context: Node) -> Rect2:
	return Rect2(Vector2.ZERO, viewport_size(context))


static func width_scale(current_viewport_size: Vector2) -> float:
	return current_viewport_size.x / REFERENCE_SIZE.x


static func scale_reference_width(value: float, current_viewport_size: Vector2) -> float:
	return value * width_scale(current_viewport_size)


static func player_vertical_position(current_viewport_size: Vector2) -> float:
	return current_viewport_size.y * PLAYER_VERTICAL_RATIO
