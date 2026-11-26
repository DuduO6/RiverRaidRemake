class_name Bullet
extends Area2D

## Moves one projectile using a swept physics shape so fast shots cannot tunnel.
## Visuals and collision remain independent child components.

signal finished(projectile: Bullet)
signal hit(collider: Object, impact_position: Vector2)

@export_range(0.0, 300.0, 1.0) var discard_margin: float = 64.0
@export_range(1, 100, 1) var damage: int = 1

@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var speed: float = 0.0
var direction: Vector2 = Vector2.UP
var active: bool = false


func launch(spawn_position: Vector2, initial_speed: float) -> void:
	global_position = spawn_position
	speed = initial_speed
	direction = Vector2.UP
	active = true
	visible = true
	set_physics_process(true)


func deactivate() -> void:
	if not active:
		return
	active = false
	set_physics_process(false)
	finished.emit(self)
	queue_free()


func _physics_process(delta: float) -> void:
	if not active:
		return

	var motion: Vector2 = direction * speed * delta
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = collision_shape.shape
	query.transform = Transform2D(global_rotation, global_position)
	query.motion = motion
	query.collision_mask = collision_mask
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.exclude = [get_rid()]

	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var travel_fractions: PackedFloat32Array = space_state.cast_motion(query)
	if not travel_fractions.is_empty() and travel_fractions[0] < 1.0:
		global_position += motion * travel_fractions[0]
		var collider: Object = _find_collider_at_impact(
			space_state,
			query,
			query.transform.origin + motion * travel_fractions[1]
		)
		if collider != null and collider.has_method("take_damage"):
			collider.call("take_damage", damage)
		hit.emit(collider, global_position)
		deactivate()
		return

	global_position += motion
	var current_viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var scaled_margin: float = GameDimensions.scale_reference_width(discard_margin, current_viewport_size)
	if not GameDimensions.viewport_rect(self).grow(scaled_margin).has_point(global_position):
		deactivate()


func _find_collider_at_impact(
	space_state: PhysicsDirectSpaceState2D,
	query: PhysicsShapeQueryParameters2D,
	impact_origin: Vector2
) -> Object:
	query.transform = Transform2D(global_rotation, impact_origin)
	query.motion = Vector2.ZERO
	var intersections: Array[Dictionary] = space_state.intersect_shape(query, 8)
	for intersection: Dictionary in intersections:
		var collider: Object = intersection.get("collider") as Object
		if collider != null:
			return collider
	return null
