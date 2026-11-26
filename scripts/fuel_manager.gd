class_name FuelManager
extends Node2D

## Generates fuel stations by traveled distance and advances each station once.

signal station_destroyed(event_id: StringName, future_score: int)

@export var fuel_station_scene: PackedScene = preload("res://scenes/fuel.tscn")
@export var river_generator_path: NodePath
@export var speed_controller_path: NodePath
@export var player_path: NodePath
@export var fuel_controller_path: NodePath
@export var coordinator_path: NodePath

@export_range(100.0, 20000.0, 10.0) var minimum_spawn_distance: float = 3000.0
@export_range(100.0, 20000.0, 10.0) var maximum_spawn_distance: float = 5000.0
@export_range(100.0, 10000.0, 10.0) var first_station_distance: float = 1200.0
@export_range(1, 16, 1) var maximum_active_stations: int = 3
@export_range(0.0, 300.0, 1.0) var spawn_separation: float = 64.0
@export_range(10.0, 1000.0, 10.0) var failed_spawn_retry_distance: float = 250.0
@export_range(1, 64, 1) var maximum_spawn_attempts: int = 12
@export var generation_seed: int = 0

var active_station_count: int:
	get:
		return _active_stations.size()

var distance_until_next_generation: float = 0.0
var total_destroyed: int = 0
var simulation_enabled: bool = true

@onready var river_generator: RiverGenerator = get_node(river_generator_path) as RiverGenerator
@onready var speed_controller: SpeedController = get_node(speed_controller_path) as SpeedController
@onready var player: Player = get_node(player_path) as Player
@onready var fuel_controller: FuelController = get_node(fuel_controller_path) as FuelController
@onready var coordinator: ProceduralCoordinator = get_node(coordinator_path) as ProceduralCoordinator

var _active_stations: Array[FuelStation] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_station_index: int = 1


func _ready() -> void:
	if generation_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = generation_seed
	distance_until_next_generation = first_station_distance
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func _physics_process(delta: float) -> void:
	if not simulation_enabled or player.current_state != Player.State.ALIVE:
		return

	var scroll_speed: float = speed_controller.current_speed
	var stations_snapshot: Array[FuelStation] = _active_stations.duplicate()
	for station: FuelStation in stations_snapshot:
		if not is_instance_valid(station) or station.is_destroyed:
			continue
		station.advance(scroll_speed, delta)
		if station.should_be_discarded():
			station.remove_from_play()

	distance_until_next_generation = maxf(distance_until_next_generation - scroll_speed * delta, 0.0)
	if distance_until_next_generation > 0.0 or active_station_count >= maximum_active_stations:
		return

	if spawn_station() != null:
		_schedule_next_station()
	else:
		distance_until_next_generation = failed_spawn_retry_distance


func spawn_station() -> FuelStation:
	if active_station_count >= maximum_active_stations:
		return null

	var station: FuelStation = fuel_station_scene.instantiate() as FuelStation
	if station == null:
		return null
	var half_size: Vector2 = station.get_collision_half_size()
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var offscreen_margin: float = GameDimensions.scale_reference_width(32.0, viewport_size)
	var candidate_y: float = -half_size.y - offscreen_margin
	var intervals: Array[Vector2] = river_generator.get_navigable_x_intervals(
		candidate_y,
		half_size,
		station.bank_clearance
	)

	for attempt: int in range(maximum_spawn_attempts):
		if intervals.is_empty():
			break
		var interval: Vector2 = intervals[_rng.randi_range(0, intervals.size() - 1)]
		if interval.x > interval.y:
			break
		var candidate: Vector2 = Vector2(_rng.randf_range(interval.x, interval.y), candidate_y)
		if not _is_spawn_position_valid(candidate, half_size):
			continue
		station.global_position = candidate
		add_child(station)
		var stable_id: StringName = StringName("fuel_%08d" % _next_station_index)
		_next_station_index += 1
		station.initialize(river_generator, fuel_controller, stable_id)
		station.destroyed.connect(_on_station_destroyed)
		station.removed.connect(_on_station_removed)
		_active_stations.append(station)
		coordinator.register_occupant(station)
		return station

	station.free()
	return null


func set_simulation_enabled(enabled: bool) -> void:
	simulation_enabled = enabled
	if not enabled:
		for station: FuelStation in _active_stations:
			station.clear_refueling_overlap()


func clear_all_stations() -> void:
	var stations_snapshot: Array[FuelStation] = _active_stations.duplicate()
	for station: FuelStation in stations_snapshot:
		station.remove_from_play()
	_active_stations.clear()


func get_active_stations() -> Array[FuelStation]:
	return _active_stations.duplicate()


func capture_checkpoint_state() -> Dictionary:
	return {
		"rng_state": _rng.state,
		"distance_until_next_generation": distance_until_next_generation,
		"next_station_index": _next_station_index,
	}


func restore_checkpoint_state(state: Dictionary) -> void:
	clear_all_stations()
	_rng.state = int(state.get("rng_state", _rng.state))
	distance_until_next_generation = float(state.get(
		"distance_until_next_generation", first_station_distance
	))
	_next_station_index = int(state.get("next_station_index", 1))


func reset_for_new_game() -> void:
	total_destroyed = 0


func revalidate_after_resize() -> void:
	for station: FuelStation in _active_stations:
		station.revalidate_after_resize()


func _is_spawn_position_valid(candidate: Vector2, half_size: Vector2) -> bool:
	var expanded_half_size: Vector2 = half_size + Vector2.ONE * spawn_separation
	var candidate_rect: Rect2 = Rect2(candidate - expanded_half_size, expanded_half_size * 2.0)
	return coordinator.is_area_free(candidate_rect)


func _schedule_next_station() -> void:
	var minimum_distance: float = minf(minimum_spawn_distance, maximum_spawn_distance)
	var maximum_distance: float = maxf(minimum_spawn_distance, maximum_spawn_distance)
	distance_until_next_generation = _rng.randf_range(minimum_distance, maximum_distance)


func _on_station_destroyed(
	station: FuelStation,
	event_id: StringName,
	future_score: int
) -> void:
	if not _active_stations.has(station):
		return
	_active_stations.erase(station)
	coordinator.unregister_occupant(station)
	total_destroyed += 1
	station_destroyed.emit(event_id, future_score)


func _on_station_removed(station: FuelStation) -> void:
	_active_stations.erase(station)
	coordinator.unregister_occupant(station)


func _on_viewport_size_changed() -> void:
	call_deferred("revalidate_after_resize")
