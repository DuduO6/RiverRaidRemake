class_name Enemy
extends Area2D

## Common enemy lifecycle, damage, collision and replaceable presentation.

signal destroyed(enemy: Enemy, event_id: StringName, enemy_type: StringName, future_score: int)
signal removed(enemy: Enemy)

enum Type {
	BOAT,
	HELICOPTER,
	PLANE,
}

@export var enemy_type: Type = Type.BOAT
@export_range(1, 100, 1) var maximum_health: int = 1
@export_range(0.0, 2000.0, 1.0) var movement_speed: float = 100.0
@export_range(0.0, 1000.0, 1.0) var additional_vertical_speed: float = 0.0
@export_range(0, 10000, 1) var future_score_value: int = 30
@export_range(0.0, 400.0, 1.0) var discard_margin: float = 160.0

@onready var visual: Node2D = $Visual
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var explosion_effect: ExplosionEffect = $ExplosionEffect

var current_health: int
var horizontal_direction: float = 1.0
var river_generator: RiverGenerator
var is_destroyed: bool = false
var event_id: StringName = &""
var base_movement_speed: float = 0.0

var _removal_requested: bool = false


func _ready() -> void:
	current_health = maximum_health
	base_movement_speed = movement_speed
	body_entered.connect(_on_body_entered)


func initialize(river: RiverGenerator, initial_direction: float, new_event_id: StringName = &"") -> void:
	river_generator = river
	event_id = new_event_id
	horizontal_direction = signf(initial_direction) if not is_zero_approx(initial_direction) else 0.0


func set_difficulty_speed_multiplier(multiplier: float) -> void:
	movement_speed = base_movement_speed * maxf(multiplier, 0.0)


func advance(scroll_speed: float, delta: float) -> void:
	if is_destroyed:
		return
	global_position.y += (scroll_speed + additional_vertical_speed) * delta


func take_damage(amount: int) -> bool:
	if is_destroyed or amount <= 0:
		return false

	current_health = maxi(current_health - amount, 0)
	if current_health == 0:
		_destroy()
	return true


func remove_from_play() -> void:
	if _removal_requested:
		return
	_removal_requested = true
	removed.emit(self)
	queue_free()


func should_be_discarded() -> bool:
	if is_destroyed:
		return false
	var current_viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var scaled_margin: float = GameDimensions.scale_reference_width(discard_margin, current_viewport_size)
	var half_size: Vector2 = get_collision_half_size()
	var enemy_rect: Rect2 = Rect2(global_position - half_size, half_size * 2.0)
	return not GameDimensions.viewport_rect(self).grow(scaled_margin).intersects(enemy_rect)


func get_collision_half_size() -> Vector2:
	var shape_node: CollisionShape2D = collision_shape if is_instance_valid(collision_shape) else get_node("CollisionShape2D") as CollisionShape2D
	var rectangle: RectangleShape2D = shape_node.shape as RectangleShape2D
	if rectangle == null:
		return Vector2.ZERO
	return rectangle.size * 0.5


func get_occupancy_rect() -> Rect2:
	var half_size: Vector2 = get_collision_half_size()
	return Rect2(global_position - half_size, half_size * 2.0)


func get_type_name() -> StringName:
	match enemy_type:
		Type.BOAT:
			return &"BOAT"
		Type.HELICOPTER:
			return &"HELICOPTER"
		Type.PLANE:
			return &"PLANE"
	return &"UNKNOWN"


func revalidate_after_resize() -> void:
	pass


func _destroy() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	monitoring = false
	collision_shape.set_deferred("disabled", true)
	visual.hide()
	explosion_effect.play()
	destroyed.emit(self, event_id, get_type_name(), future_score_value)
	await get_tree().create_timer(explosion_effect.duration).timeout
	queue_free()


func _on_body_entered(body: Node2D) -> void:
	if is_destroyed:
		return
	var player: Player = body as Player
	if player != null:
		player.destroy()
