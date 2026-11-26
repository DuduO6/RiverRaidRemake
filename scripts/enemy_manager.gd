class_name EnemyManager
extends Node2D

## Generates, advances and tracks enemies independently from recycled river nodes.

signal enemy_destroyed(event_id: StringName, enemy_type: StringName, future_score: int)

@export var boat_scene: PackedScene = preload("res://scenes/boat.tscn")
@export var helicopter_scene: PackedScene = preload("res://scenes/helicopter.tscn")
@export var plane_scene: PackedScene = preload("res://scenes/enemy_plane.tscn")
@export var river_generator_path: NodePath
@export var speed_controller_path: NodePath
@export var player_path: NodePath
@export var coordinator_path: NodePath

@export_range(0.1, 20.0, 0.1) var minimum_spawn_interval: float = 1.5
@export_range(0.1, 20.0, 0.1) var maximum_spawn_interval: float = 3.5
@export_range(1, 64, 1) var maximum_active_enemies: int = 8
@export_range(0.0, 1.0, 0.01) var boat_probability: float = 0.5
@export_range(0.0, 1.0, 0.01) var helicopter_probability: float = 0.3
@export_range(0.0, 1.0, 0.01) var plane_probability: float = 0.2
@export_range(0.0, 5000.0, 10.0) var initial_enemy_free_distance: float = 500.0
@export_range(0.0, 300.0, 1.0) var spawn_separation: float = 48.0
@export_range(0.0, 600.0, 1.0) var player_spawn_clearance: float = 260.0
@export_range(0.0, 600.0, 1.0) var respawn_clear_radius: float = 240.0
@export_range(1, 64, 1) var maximum_spawn_attempts: int = 12
@export var generation_seed: int = 0

var active_enemy_count: int:
	get:
		return _active_enemies.size()

var boat_count: int:
	get:
		return _count_type(Enemy.Type.BOAT)

var helicopter_count: int:
	get:
		return _count_type(Enemy.Type.HELICOPTER)

var plane_count: int:
	get:
		return _count_type(Enemy.Type.PLANE)

var total_destroyed: int = 0
var simulation_enabled: bool = true
var enemy_speed_multiplier: float = 1.0

@onready var river_generator: RiverGenerator = get_node(river_generator_path) as RiverGenerator
@onready var speed_controller: SpeedController = get_node(speed_controller_path) as SpeedController
@onready var player: Player = get_node(player_path) as Player
@onready var coordinator: ProceduralCoordinator = get_node(coordinator_path) as ProceduralCoordinator

var _active_enemies: Array[Enemy] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _distance_without_enemies: float = 0.0
var _spawn_timer: float = 0.0
var _next_enemy_index: int = 1


func _ready() -> void:
	if generation_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = generation_seed
	_schedule_next_spawn()
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func _physics_process(delta: float) -> void:
	if not simulation_enabled or player.current_state != Player.State.ALIVE:
		return

	var scroll_speed: float = speed_controller.current_speed
	var enemies_snapshot: Array[Enemy] = _active_enemies.duplicate()
	for enemy: Enemy in enemies_snapshot:
		if not is_instance_valid(enemy) or enemy.is_destroyed:
			continue
		enemy.advance(scroll_speed, delta)
		if enemy.should_be_discarded():
			enemy.remove_from_play()
		if not simulation_enabled:
			return

	if _distance_without_enemies < initial_enemy_free_distance:
		_distance_without_enemies += scroll_speed * delta
		return

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if active_enemy_count < maximum_active_enemies:
			spawn_enemy_type(_choose_enemy_type())
		_schedule_next_spawn()


func spawn_enemy_type(enemy_type: Enemy.Type) -> Enemy:
	if active_enemy_count >= maximum_active_enemies:
		return null

	var scene: PackedScene = _scene_for_type(enemy_type)
	var enemy: Enemy = scene.instantiate() as Enemy
	if enemy == null:
		return null

	var spawn_data: Dictionary = _find_spawn_data(enemy)
	if spawn_data.is_empty():
		enemy.free()
		return null

	enemy.global_position = Vector2(spawn_data["position"])
	add_child(enemy)
	var stable_id: StringName = StringName("enemy_%08d" % _next_enemy_index)
	_next_enemy_index += 1
	enemy.initialize(river_generator, float(spawn_data["direction"]), stable_id)
	enemy.set_difficulty_speed_multiplier(enemy_speed_multiplier)
	enemy.destroyed.connect(_on_enemy_destroyed)
	enemy.removed.connect(_on_enemy_removed)
	_active_enemies.append(enemy)
	coordinator.register_occupant(enemy)
	return enemy


func set_simulation_enabled(enabled: bool) -> void:
	simulation_enabled = enabled


func clear_enemies_near(global_point: Vector2, radius: float = -1.0) -> void:
	var effective_radius: float = respawn_clear_radius if radius < 0.0 else radius
	var enemies_snapshot: Array[Enemy] = _active_enemies.duplicate()
	for enemy: Enemy in enemies_snapshot:
		if enemy.global_position.distance_to(global_point) <= effective_radius:
			enemy.remove_from_play()


func clear_all_enemies() -> void:
	var enemies_snapshot: Array[Enemy] = _active_enemies.duplicate()
	for enemy: Enemy in enemies_snapshot:
		enemy.remove_from_play()
	_active_enemies.clear()


func get_active_enemies() -> Array[Enemy]:
	return _active_enemies.duplicate()


func capture_checkpoint_state() -> Dictionary:
	return {
		"rng_state": _rng.state,
		"distance_without_enemies": _distance_without_enemies,
		"spawn_timer": _spawn_timer,
		"next_enemy_index": _next_enemy_index,
	}


func restore_checkpoint_state(state: Dictionary) -> void:
	clear_all_enemies()
	_rng.state = int(state.get("rng_state", _rng.state))
	_distance_without_enemies = float(state.get("distance_without_enemies", 0.0))
	_spawn_timer = float(state.get("spawn_timer", minimum_spawn_interval))
	_next_enemy_index = int(state.get("next_enemy_index", 1))


func set_difficulty_parameters(
	new_maximum: int,
	new_minimum_interval: float,
	new_maximum_interval: float,
	speed_multiplier: float
) -> void:
	maximum_active_enemies = maxi(new_maximum, 1)
	minimum_spawn_interval = maxf(new_minimum_interval, 0.1)
	maximum_spawn_interval = maxf(new_maximum_interval, minimum_spawn_interval)
	enemy_speed_multiplier = maxf(speed_multiplier, 0.0)
	for enemy: Enemy in _active_enemies:
		enemy.set_difficulty_speed_multiplier(enemy_speed_multiplier)


func reset_for_new_game() -> void:
	total_destroyed = 0


func revalidate_after_resize() -> void:
	for enemy: Enemy in _active_enemies:
		enemy.revalidate_after_resize()


func _choose_enemy_type() -> Enemy.Type:
	var total_probability: float = boat_probability + helicopter_probability + plane_probability
	if total_probability <= 0.0:
		return Enemy.Type.BOAT
	var roll: float = _rng.randf() * total_probability
	if roll < boat_probability:
		return Enemy.Type.BOAT
	if roll < boat_probability + helicopter_probability:
		return Enemy.Type.HELICOPTER
	return Enemy.Type.PLANE


func _scene_for_type(enemy_type: Enemy.Type) -> PackedScene:
	match enemy_type:
		Enemy.Type.BOAT:
			return boat_scene
		Enemy.Type.HELICOPTER:
			return helicopter_scene
		Enemy.Type.PLANE:
			return plane_scene
	return boat_scene


func _find_spawn_data(enemy: Enemy) -> Dictionary:
	var half_size: Vector2 = enemy.get_collision_half_size()
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var offscreen_margin: float = GameDimensions.scale_reference_width(32.0, viewport_size)

	for attempt: int in range(maximum_spawn_attempts):
		var candidate_position: Vector2
		var candidate_direction: float
		match enemy.enemy_type:
			Enemy.Type.BOAT:
				candidate_position.y = -half_size.y - offscreen_margin
				var boat_enemy: Boat = enemy as Boat
				var bank_clearance: float = boat_enemy.bank_clearance if boat_enemy != null else 0.0
				var intervals: Array[Vector2] = river_generator.get_navigable_x_intervals(
					candidate_position.y,
					half_size,
					bank_clearance
				)
				if intervals.is_empty():
					continue
				var interval: Vector2 = intervals[_rng.randi_range(0, intervals.size() - 1)]
				if interval.x > interval.y:
					continue
				candidate_position.x = _rng.randf_range(interval.x, interval.y)
				candidate_direction = -1.0 if _rng.randf() < 0.5 else 1.0
			Enemy.Type.HELICOPTER:
				var from_left: bool = _rng.randf() < 0.5
				candidate_position.x = -half_size.x - offscreen_margin if from_left else viewport_size.x + half_size.x + offscreen_margin
				candidate_position.y = _rng.randf_range(viewport_size.y * 0.12, viewport_size.y * 0.55)
				candidate_direction = 1.0 if from_left else -1.0
			Enemy.Type.PLANE:
				candidate_position = Vector2(
					_rng.randf_range(half_size.x + spawn_separation, viewport_size.x - half_size.x - spawn_separation),
					-half_size.y - offscreen_margin
				)
				if _rng.randf() < 0.35:
					candidate_direction = 0.0
				else:
					candidate_direction = 1.0 if candidate_position.x < viewport_size.x * 0.5 else -1.0

		if _is_spawn_position_valid(candidate_position, half_size):
			return {
				"position": candidate_position,
				"direction": candidate_direction,
			}
	return {}


func _is_spawn_position_valid(candidate: Vector2, half_size: Vector2) -> bool:
	if candidate.distance_to(player.global_position) < player_spawn_clearance:
		return false

	var expanded_half_size: Vector2 = half_size + Vector2.ONE * spawn_separation
	var candidate_rect: Rect2 = Rect2(candidate - expanded_half_size, expanded_half_size * 2.0)
	return coordinator.is_area_free(candidate_rect)


func _schedule_next_spawn() -> void:
	var minimum_interval: float = minf(minimum_spawn_interval, maximum_spawn_interval)
	var maximum_interval: float = maxf(minimum_spawn_interval, maximum_spawn_interval)
	_spawn_timer = _rng.randf_range(minimum_interval, maximum_interval)


func _count_type(enemy_type: Enemy.Type) -> int:
	var count: int = 0
	for enemy: Enemy in _active_enemies:
		if enemy.enemy_type == enemy_type:
			count += 1
	return count


func _on_enemy_destroyed(
	enemy: Enemy,
	event_id: StringName,
	enemy_type: StringName,
	future_score: int
) -> void:
	if not _active_enemies.has(enemy):
		return
	_active_enemies.erase(enemy)
	coordinator.unregister_occupant(enemy)
	total_destroyed += 1
	enemy_destroyed.emit(event_id, enemy_type, future_score)


func _on_enemy_removed(enemy: Enemy) -> void:
	_active_enemies.erase(enemy)
	coordinator.unregister_occupant(enemy)


func _on_viewport_size_changed() -> void:
	call_deferred("revalidate_after_resize")
