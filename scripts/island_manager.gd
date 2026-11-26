class_name IslandManager
extends Node2D

## Generates bounded seeded islands only where both river passages stay navigable.

@export var island_scene: PackedScene = preload("res://scenes/island.tscn")
@export var river_generator_path: NodePath
@export var speed_controller_path: NodePath
@export var player_path: NodePath
@export var coordinator_path: NodePath
@export_range(50.0, 600.0, 1.0) var minimum_island_width: float = 140.0
@export_range(50.0, 600.0, 1.0) var maximum_island_width: float = 300.0
@export_range(100.0, 1200.0, 1.0) var minimum_island_length: float = 350.0
@export_range(100.0, 1200.0, 1.0) var maximum_island_length: float = 700.0
@export_range(50.0, 500.0, 1.0) var minimum_passage_width: float = 200.0
@export_range(100.0, 20000.0, 10.0) var first_island_distance: float = 3500.0
@export_range(100.0, 20000.0, 10.0) var minimum_island_interval: float = 4000.0
@export_range(100.0, 20000.0, 10.0) var maximum_island_interval: float = 7000.0
@export_range(1, 4, 1) var maximum_active_islands: int = 1
@export_range(1, 64, 1) var maximum_generation_attempts: int = 12
@export_range(10.0, 1000.0, 10.0) var failed_spawn_retry_distance: float = 250.0
@export var generation_seed: int = 7201

var active_island_count: int:
	get: return _active_islands.size()
var distance_until_next_generation: float = 0.0
var simulation_enabled: bool = true

@onready var river_generator: RiverGenerator = get_node(river_generator_path) as RiverGenerator
@onready var speed_controller: SpeedController = get_node(speed_controller_path) as SpeedController
@onready var player: Player = get_node(player_path) as Player
@onready var coordinator: ProceduralCoordinator = get_node(coordinator_path) as ProceduralCoordinator

var _active_islands: Array[Island] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = generation_seed
	distance_until_next_generation = first_island_distance
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func _physics_process(delta: float) -> void:
	if not simulation_enabled or player.current_state != Player.State.ALIVE:
		return
	var scroll_speed: float = speed_controller.current_speed
	var displacement: float = scroll_speed * delta
	distance_until_next_generation = maxf(distance_until_next_generation - displacement, 0.0)
	for island: Island in _active_islands.duplicate():
		island.advance(scroll_speed, delta)
		if island.should_be_discarded():
			island.remove_from_play()
	if distance_until_next_generation <= 0.0 and active_island_count < maximum_active_islands:
		if spawn_island() != null:
			_schedule_next_island()
		else:
			distance_until_next_generation = failed_spawn_retry_distance


func spawn_island() -> Island:
	if active_island_count >= maximum_active_islands:
		return null
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var scale_factor: float = GameDimensions.width_scale(viewport_size)
	for attempt: int in range(maximum_generation_attempts):
		var reference_width: float = _rng.randf_range(minimum_island_width, maximum_island_width)
		var reference_length: float = _rng.randf_range(minimum_island_length, maximum_island_length)
		var actual_width: float = reference_width * scale_factor
		var actual_length: float = reference_length * scale_factor
		var candidate_y: float = -actual_length * 0.5
		var center_range: Vector2 = _find_valid_center_range(candidate_y, actual_width, actual_length, scale_factor)
		if center_range.x > center_range.y:
			continue
		var candidate: Vector2 = Vector2(_rng.randf_range(center_range.x, center_range.y), candidate_y)
		var candidate_rect: Rect2 = Rect2(
			candidate - Vector2(actual_width, actual_length) * 0.5,
			Vector2(actual_width, actual_length)
		).grow(24.0 * scale_factor)
		if not coordinator.is_area_free(candidate_rect):
			continue
		var island: Island = island_scene.instantiate() as Island
		if island == null:
			return null
		island.global_position = candidate
		add_child(island)
		island.configure(reference_width, reference_length, _rng.randi(), scale_factor)
		island.removed.connect(_on_island_removed)
		_active_islands.append(island)
		river_generator.register_navigation_obstacle(island)
		coordinator.register_occupant(island)
		return island
	return null


func set_simulation_enabled(enabled: bool) -> void:
	simulation_enabled = enabled


func clear_all_islands() -> void:
	for island: Island in _active_islands.duplicate():
		river_generator.unregister_navigation_obstacle(island)
		coordinator.unregister_occupant(island)
		island.remove_from_play()
	_active_islands.clear()


func capture_checkpoint_state() -> Dictionary:
	return {
		"rng_state": _rng.state,
		"distance_until_next_generation": distance_until_next_generation,
	}


func restore_checkpoint_state(state: Dictionary) -> void:
	clear_all_islands()
	_rng.state = int(state.get("rng_state", _rng.state))
	distance_until_next_generation = float(state.get("distance_until_next_generation", first_island_distance))


func revalidate_after_resize() -> void:
	var scale_factor: float = GameDimensions.width_scale(GameDimensions.viewport_size(self))
	for island: Island in _active_islands.duplicate():
		var actual_width: float = island.reference_width * scale_factor
		var actual_length: float = island.reference_length * scale_factor
		var center_range: Vector2 = _find_valid_center_range(
			island.global_position.y, actual_width, actual_length, scale_factor
		)
		if center_range.x > center_range.y:
			island.remove_from_play()
			continue
		island.global_position.x = clampf(island.global_position.x, center_range.x, center_range.y)
		island.configure(island.reference_width, island.reference_length, island.shape_seed, scale_factor)


func _find_valid_center_range(
	center_y: float,
	actual_width: float,
	actual_length: float,
	scale_factor: float
) -> Vector2:
	var minimum_center: float = -INF
	var maximum_center: float = INF
	var passage: float = minimum_passage_width * scale_factor
	for sample_index: int in range(9):
		var ratio: float = float(sample_index) / 8.0
		var sample_y: float = center_y + lerpf(-actual_length * 0.5, actual_length * 0.5, ratio)
		var bounds: Vector2 = river_generator.get_river_bounds_at_y(sample_y)
		minimum_center = maxf(minimum_center, bounds.x + passage + actual_width * 0.5)
		maximum_center = minf(maximum_center, bounds.y - passage - actual_width * 0.5)
	return Vector2(minimum_center, maximum_center)


func _schedule_next_island() -> void:
	distance_until_next_generation = _rng.randf_range(
		minf(minimum_island_interval, maximum_island_interval),
		maxf(minimum_island_interval, maximum_island_interval)
	)


func _on_island_removed(island: Island) -> void:
	_active_islands.erase(island)
	river_generator.unregister_navigation_obstacle(island)
	coordinator.unregister_occupant(island)


func _on_viewport_size_changed() -> void:
	call_deferred("revalidate_after_resize")
