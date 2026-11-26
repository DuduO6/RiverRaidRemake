class_name FuelStation
extends Area2D

## Reusable fuel station with independent visual, projectile target and refill area.

signal destroyed(station: FuelStation, event_id: StringName, future_score: int)
signal removed(station: FuelStation)

@export_range(1, 100, 1) var maximum_health: int = 1
@export_range(0, 10000, 1) var future_score_value: int = 80
@export_range(0.0, 100.0, 1.0) var bank_clearance: float = 12.0
@export_range(0.0, 400.0, 1.0) var discard_margin: float = 180.0

@onready var visual: Node2D = $Visual
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var refill_area: Area2D = $RefillArea
@onready var refill_collision_shape: CollisionShape2D = $RefillArea/CollisionShape2D
@onready var explosion_effect: ExplosionEffect = $ExplosionEffect

var current_health: int
var is_destroyed: bool = false
var river_generator: RiverGenerator
var fuel_controller: FuelController
var event_id: StringName = &""

var _overlapping_player: Player
var _removal_requested: bool = false


func _ready() -> void:
	current_health = maximum_health
	refill_area.body_entered.connect(_on_refill_body_entered)
	refill_area.body_exited.connect(_on_refill_body_exited)


func initialize(
	river: RiverGenerator,
	controller: FuelController,
	new_event_id: StringName = &""
) -> void:
	river_generator = river
	fuel_controller = controller
	event_id = new_event_id


func advance(scroll_speed: float, delta: float) -> void:
	if not is_destroyed:
		global_position.y += scroll_speed * delta


func take_damage(amount: int) -> bool:
	if is_destroyed or amount <= 0:
		return false
	current_health = maxi(current_health - amount, 0)
	if current_health == 0:
		_destroy()
	return true


func clear_refueling_overlap() -> void:
	if _overlapping_player != null and fuel_controller != null:
		fuel_controller.end_refueling(self)
	_overlapping_player = null


func remove_from_play() -> void:
	if _removal_requested:
		return
	_removal_requested = true
	clear_refueling_overlap()
	removed.emit(self)
	queue_free()


func should_be_discarded() -> bool:
	if is_destroyed:
		return false
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var scaled_margin: float = GameDimensions.scale_reference_width(discard_margin, viewport_size)
	var half_size: Vector2 = get_collision_half_size()
	var station_rect: Rect2 = Rect2(global_position - half_size, half_size * 2.0)
	return not GameDimensions.viewport_rect(self).grow(scaled_margin).intersects(station_rect)


func get_collision_half_size() -> Vector2:
	var shape_node: CollisionShape2D = collision_shape if is_instance_valid(collision_shape) else get_node("CollisionShape2D") as CollisionShape2D
	var rectangle: RectangleShape2D = shape_node.shape as RectangleShape2D
	if rectangle == null:
		return Vector2.ZERO
	return rectangle.size * 0.5


func get_occupancy_rect() -> Rect2:
	var half_size: Vector2 = get_collision_half_size()
	return Rect2(global_position - half_size, half_size * 2.0)


func revalidate_after_resize() -> void:
	if river_generator == null or is_destroyed:
		return
	var interval: Vector2 = river_generator.get_navigable_x_interval(
		global_position.y,
		get_collision_half_size(),
		bank_clearance
	)
	global_position.x = clampf(global_position.x, interval.x, interval.y)


func _destroy() -> void:
	if is_destroyed:
		return
	is_destroyed = true
	clear_refueling_overlap()
	collision_shape.set_deferred("disabled", true)
	refill_collision_shape.set_deferred("disabled", true)
	refill_area.set_deferred("monitoring", false)
	visual.hide()
	explosion_effect.play()
	destroyed.emit(self, event_id, future_score_value)
	await get_tree().create_timer(explosion_effect.duration).timeout
	queue_free()


func _on_refill_body_entered(body: Node2D) -> void:
	if is_destroyed or fuel_controller == null:
		return
	var player: Player = body as Player
	if player == null or player.current_state != Player.State.ALIVE:
		return
	_overlapping_player = player
	fuel_controller.begin_refueling(self)


func _on_refill_body_exited(body: Node2D) -> void:
	if body != _overlapping_player:
		return
	clear_refueling_overlap()
