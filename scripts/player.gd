class_name Player
extends CharacterBody2D

## Owns player movement and its alive/destroyed/respawning state transitions.
## Visuals and effects are child components so they can be replaced independently.

signal destroyed
signal state_changed(new_state: State)

enum State {
	ALIVE,
	DESTROYED,
	RESPAWNING,
}

enum DestructionCause {
	COLLISION,
	FUEL_DEPLETION,
}

@export_range(0.0, 2000.0, 10.0, "or_greater") var lateral_speed: float = 700.0
@export_range(0.0, 100.0, 1.0) var edge_clearance: float = 4.0
@export_range(0.0, 50.0, 1.0) var respawn_clearance: float = 10.0

@onready var visual: Node2D = $Visual
@onready var animated_sprite: AnimatedSprite2D = $Visual/Plane
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var explosion_effect: ExplosionEffect = $ExplosionEffect

var current_state: State = State.ALIVE
var last_destruction_cause: DestructionCause = DestructionCause.COLLISION

var _fixed_y: float


func _ready() -> void:
	_apply_viewport_layout(true)
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func _physics_process(_delta: float) -> void:
	if current_state != State.ALIVE:
		velocity = Vector2.ZERO
		global_position.y = _fixed_y
		return

	var previous_x: float = global_position.x
	var direction: float = Input.get_axis("move_left", "move_right")
	velocity = Vector2(direction * lateral_speed, 0.0)
	move_and_slide()

	var viewport_width: float = GameDimensions.viewport_size(self).x
	var horizontal_margin: float = get_collision_half_width() + edge_clearance
	global_position.x = clampf(global_position.x, horizontal_margin, viewport_width - horizontal_margin)
	global_position.y = _fixed_y
	_update_visual_state(global_position.x - previous_x)


func destroy(cause: DestructionCause = DestructionCause.COLLISION) -> void:
	if current_state != State.ALIVE:
		return

	last_destruction_cause = cause
	_set_state(State.DESTROYED)
	velocity = Vector2.ZERO
	visual.hide()
	collision_shape.set_deferred("disabled", true)
	explosion_effect.play()
	destroyed.emit()


func begin_respawn() -> void:
	if current_state != State.DESTROYED:
		return

	explosion_effect.stop()
	_set_state(State.RESPAWNING)


func place_for_respawn(safe_x: float) -> void:
	if current_state != State.RESPAWNING:
		return

	global_position = Vector2(safe_x, _fixed_y)
	visual.show()
	animated_sprite.play(&"idle")
	collision_shape.set_deferred("disabled", false)


func complete_respawn() -> void:
	if current_state != State.RESPAWNING:
		return

	_set_state(State.ALIVE)


func reset_for_new_game(safe_x: float) -> void:
	explosion_effect.stop()
	velocity = Vector2.ZERO
	global_position = Vector2(safe_x, _fixed_y)
	visual.show()
	animated_sprite.play(&"idle")
	collision_shape.set_deferred("disabled", false)
	_set_state(State.ALIVE)


func get_collision_half_width() -> float:
	return get_collision_half_size().x


func get_collision_half_size() -> Vector2:
	var rectangle: RectangleShape2D = collision_shape.shape as RectangleShape2D
	if rectangle == null:
		return Vector2(28.0, 28.0)
	return rectangle.size * 0.5


func get_state_name() -> String:
	return State.keys()[current_state]


func get_destruction_cause_name() -> String:
	return DestructionCause.keys()[last_destruction_cause]


func set_collision_enabled(enabled: bool) -> void:
	collision_shape.set_deferred("disabled", not enabled)


func get_visual_state() -> StringName:
	return animated_sprite.animation


func _update_visual_state(horizontal_displacement: float) -> void:
	if horizontal_displacement < -0.01:
		animated_sprite.play(&"bank_left")
	elif horizontal_displacement > 0.01:
		animated_sprite.play(&"bank_right")
	else:
		animated_sprite.play(&"idle")


func _set_state(new_state: State) -> void:
	if current_state == new_state:
		return
	current_state = new_state
	state_changed.emit(current_state)


func _on_viewport_size_changed() -> void:
	_apply_viewport_layout(false)


func _apply_viewport_layout(center_horizontally: bool) -> void:
	var current_viewport_size: Vector2 = GameDimensions.viewport_size(self)
	_fixed_y = GameDimensions.player_vertical_position(current_viewport_size)
	global_position.y = _fixed_y
	var horizontal_margin: float = get_collision_half_width() + edge_clearance
	if center_horizontally:
		global_position.x = current_viewport_size.x * 0.5
	else:
		global_position.x = clampf(
			global_position.x,
			horizontal_margin,
			current_viewport_size.x - horizontal_margin
		)
