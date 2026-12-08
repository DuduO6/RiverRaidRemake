class_name Bridge
extends Area2D

## Destructible crossing with a tiled span and fixed-size bank supports.

signal destroyed(bridge: Bridge, event_id: StringName, future_score: int)
signal removed(bridge: Bridge)

@export_range(1, 100, 1) var maximum_health: int = 1
@export_range(8.0, 160.0, 1.0) var thickness: float = 48.0
@export_range(0, 10000, 1) var future_score_value: int = 500
@export_range(0.0, 160.0, 1.0) var bank_overlap: float = 40.0
@export_range(0.0, 500.0, 1.0) var discard_margin: float = 180.0

@onready var visual: Node2D = $Visual
@onready var intact_visual: Node2D = $Visual/Intact
@onready var intact_left_end: Sprite2D = $Visual/Intact/LeftEnd
@onready var intact_center: Polygon2D = $Visual/Intact/Center
@onready var intact_right_end: Sprite2D = $Visual/Intact/RightEnd
@onready var destroyed_visual: Node2D = $Visual/Destroyed
@onready var destroyed_left_end: Sprite2D = $Visual/Destroyed/LeftEnd
@onready var destroyed_right_end: Sprite2D = $Visual/Destroyed/RightEnd
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var explosion_effect: ExplosionEffect = $ExplosionEffect

var event_id: StringName = &""
var route_distance: float = 0.0
var current_health: int = 1
var is_destroyed: bool = false
var checkpoint_registered: bool = false
var bridge_width: float = 0.0
var visual_bridge_width: float = 0.0
var center_module_count: int = 0

var _removal_requested: bool = false


func _ready() -> void:
	current_health = maximum_health
	body_entered.connect(_on_body_entered)


func configure(
	river_bounds: Vector2,
	new_event_id: StringName,
	new_route_distance: float,
	dimension_scale: float
) -> void:
	event_id = new_event_id
	route_distance = new_route_distance
	var effective_thickness: float = thickness * dimension_scale
	var effective_overlap: float = bank_overlap * dimension_scale
	var left_edge: float = river_bounds.x - effective_overlap
	var right_edge: float = river_bounds.y + effective_overlap
	bridge_width = right_edge - left_edge
	global_position.x = (left_edge + right_edge) * 0.5
	var rectangle: RectangleShape2D = collision_shape.shape as RectangleShape2D
	rectangle.size = Vector2(bridge_width, effective_thickness)
	collision_shape.position.y = -7.0 * dimension_scale
	_configure_modular_visual()
	_sync_visual_state()
	monitoring = not is_destroyed
	collision_shape.set_deferred("disabled", is_destroyed)


func advance(scroll_speed: float, delta: float) -> void:
	global_position.y += maxf(scroll_speed, 0.0) * delta


func take_damage(amount: int) -> bool:
	if is_destroyed or amount <= 0:
		return false
	current_health = maxi(current_health - amount, 0)
	if current_health == 0:
		_destroy()
	return true


func is_fully_below(global_y: float) -> bool:
	var rectangle: RectangleShape2D = collision_shape.shape as RectangleShape2D
	return global_position.y - rectangle.size.y * 0.5 > global_y


func should_be_discarded() -> bool:
	var margin: float = GameDimensions.scale_reference_width(
		discard_margin, GameDimensions.viewport_size(self)
	)
	return global_position.y - get_collision_half_size().y > GameDimensions.viewport_size(self).y + margin


func get_collision_half_size() -> Vector2:
	var rectangle: RectangleShape2D = collision_shape.shape as RectangleShape2D
	return rectangle.size * 0.5


func get_occupancy_rect() -> Rect2:
	if is_destroyed:
		return Rect2()
	var half_size: Vector2 = get_collision_half_size()
	return Rect2(global_position - half_size, half_size * 2.0)


func get_visual_rect() -> Rect2:
	var visual_height: float = intact_center.texture.get_height()
	return Rect2(
		global_position - Vector2(visual_bridge_width, visual_height) * 0.5,
		Vector2(visual_bridge_width, visual_height)
	)


func get_open_passage_width() -> float:
	if not is_destroyed:
		return 0.0
	return maxf(
		visual_bridge_width
		- destroyed_left_end.texture.get_width()
		- destroyed_right_end.texture.get_width(),
		0.0
	)


func get_visual_state_name() -> StringName:
	return &"destroyed" if is_destroyed else &"intact"


func remove_from_play() -> void:
	if _removal_requested:
		return
	_removal_requested = true
	removed.emit(self)
	queue_free()


func _destroy() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	monitoring = false
	collision_shape.set_deferred("disabled", true)
	_sync_visual_state()
	explosion_effect.play()
	destroyed.emit(self, event_id, future_score_value)


func _configure_modular_visual() -> void:
	var left_size: Vector2 = intact_left_end.texture.get_size()
	var center_size: Vector2 = intact_center.texture.get_size()
	var right_size: Vector2 = intact_right_end.texture.get_size()
	var available_center_width: float = maxf(
		bridge_width - left_size.x - right_size.x,
		center_size.x
	)
	center_module_count = maxi(roundi(available_center_width / center_size.x), 1)
	var center_width: float = center_size.x * center_module_count
	visual_bridge_width = left_size.x + center_width + right_size.x
	var visual_left: float = -visual_bridge_width * 0.5
	var visual_right: float = visual_bridge_width * 0.5
	intact_left_end.position = Vector2(visual_left + left_size.x * 0.5, 0.0)
	intact_right_end.position = Vector2(visual_right - right_size.x * 0.5, 0.0)
	var center_left: float = visual_left + left_size.x
	var center_right: float = center_left + center_width
	var half_height: float = center_size.y * 0.5
	intact_center.polygon = PackedVector2Array([
		Vector2(center_left, -half_height),
		Vector2(center_right, -half_height),
		Vector2(center_right, half_height),
		Vector2(center_left, half_height),
	])
	intact_center.uv = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(center_width, 0.0),
		Vector2(center_width, center_size.y),
		Vector2(0.0, center_size.y),
	])
	var destroyed_left_width: float = destroyed_left_end.texture.get_width()
	var destroyed_right_width: float = destroyed_right_end.texture.get_width()
	destroyed_left_end.position = Vector2(
		visual_left + destroyed_left_width * 0.5,
		0.0
	)
	destroyed_right_end.position = Vector2(
		visual_right - destroyed_right_width * 0.5,
		0.0
	)


func _sync_visual_state() -> void:
	intact_visual.visible = not is_destroyed
	destroyed_visual.visible = is_destroyed


func _on_body_entered(body: Node2D) -> void:
	if is_destroyed:
		return
	var player: Player = body as Player
	if player != null:
		player.destroy()
