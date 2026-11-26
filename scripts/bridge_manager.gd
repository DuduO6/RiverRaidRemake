class_name BridgeManager
extends Node2D

## Generates stable, distance-addressed bridges and reports destroyed crossings.

signal bridge_destroyed(event_id: StringName, future_score: int)
signal destroyed_bridge_crossed(event_id: StringName, route_distance: float)

@export var bridge_scene: PackedScene = preload("res://scenes/bridge.tscn")
@export var river_generator_path: NodePath
@export var speed_controller_path: NodePath
@export var player_path: NodePath
@export var coordinator_path: NodePath
@export_range(100.0, 30000.0, 10.0) var first_bridge_distance: float = 6000.0
@export_range(100.0, 30000.0, 10.0) var minimum_bridge_interval: float = 8000.0
@export_range(100.0, 30000.0, 10.0) var maximum_bridge_interval: float = 12000.0
@export_range(1, 4, 1) var maximum_active_bridges: int = 1
@export_range(1.0, 500.0, 1.0) var maximum_bank_shift: float = 70.0
@export_range(10.0, 1000.0, 10.0) var failed_spawn_retry_distance: float = 300.0
@export var generation_seed: int = 7101

var active_bridge_count: int:
	get: return _active_bridges.size()
var total_destroyed: int = 0
var distance_until_next_generation: float = 0.0
var progress_distance: float = 0.0
var simulation_enabled: bool = true

@onready var river_generator: RiverGenerator = get_node(river_generator_path) as RiverGenerator
@onready var speed_controller: SpeedController = get_node(speed_controller_path) as SpeedController
@onready var player: Player = get_node(player_path) as Player
@onready var coordinator: ProceduralCoordinator = get_node(coordinator_path) as ProceduralCoordinator

var _active_bridges: Array[Bridge] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_bridge_index: int = 1
var _completed_event_ids: Dictionary = {}


func _ready() -> void:
	_rng.seed = generation_seed
	distance_until_next_generation = first_bridge_distance
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func _physics_process(delta: float) -> void:
	if not simulation_enabled or player.current_state != Player.State.ALIVE:
		return
	var scroll_speed: float = speed_controller.current_speed
	var displacement: float = scroll_speed * delta
	progress_distance += displacement
	distance_until_next_generation = maxf(distance_until_next_generation - displacement, 0.0)
	for bridge: Bridge in _active_bridges.duplicate():
		bridge.advance(scroll_speed, delta)
		if bridge.is_destroyed and not bridge.checkpoint_registered and bridge.is_fully_below(player.global_position.y):
			bridge.checkpoint_registered = true
			destroyed_bridge_crossed.emit(bridge.event_id, progress_distance)
		if bridge.should_be_discarded():
			bridge.remove_from_play()
	if distance_until_next_generation <= 0.0 and active_bridge_count < maximum_active_bridges:
		if spawn_bridge() != null:
			_schedule_next_bridge()
		else:
			distance_until_next_generation = failed_spawn_retry_distance


func spawn_bridge() -> Bridge:
	if active_bridge_count >= maximum_active_bridges:
		return null
	var bridge: Bridge = bridge_scene.instantiate() as Bridge
	if bridge == null:
		return null
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var scale_factor: float = GameDimensions.width_scale(viewport_size)
	var candidate_y: float = -bridge.thickness * scale_factor * 0.5
	var top_bounds: Vector2 = river_generator.get_river_bounds_at_y(candidate_y - bridge.thickness * scale_factor * 0.5)
	var bottom_bounds: Vector2 = river_generator.get_river_bounds_at_y(candidate_y + bridge.thickness * scale_factor * 0.5)
	var top_center: float = (top_bounds.x + top_bounds.y) * 0.5
	var bottom_center: float = (bottom_bounds.x + bottom_bounds.y) * 0.5
	if absf(top_center - bottom_center) > maximum_bank_shift * scale_factor:
		bridge.free()
		return null
	var bounds: Vector2 = river_generator.get_river_bounds_at_y(candidate_y)
	var half_size: Vector2 = Vector2(
		(bounds.y - bounds.x) * 0.5 + bridge.bank_overlap * scale_factor,
		bridge.thickness * scale_factor * 0.5
	)
	var center: Vector2 = Vector2((bounds.x + bounds.y) * 0.5, candidate_y)
	if not coordinator.is_area_free(Rect2(center - half_size, half_size * 2.0).grow(32.0 * scale_factor)):
		bridge.free()
		return null
	var stable_id: StringName = StringName("bridge_%04d" % _next_bridge_index)
	_next_bridge_index += 1
	bridge.global_position = Vector2(0.0, candidate_y)
	add_child(bridge)
	bridge.configure(bounds, stable_id, progress_distance + distance_until_next_generation, scale_factor)
	bridge.destroyed.connect(_on_bridge_destroyed)
	bridge.removed.connect(_on_bridge_removed)
	_active_bridges.append(bridge)
	coordinator.register_occupant(bridge)
	return bridge


func set_simulation_enabled(enabled: bool) -> void:
	simulation_enabled = enabled


func clear_all_bridges() -> void:
	for bridge: Bridge in _active_bridges.duplicate():
		coordinator.unregister_occupant(bridge)
		bridge.remove_from_play()
	_active_bridges.clear()


func capture_checkpoint_state() -> Dictionary:
	return {
		"rng_state": _rng.state,
		"distance_until_next_generation": distance_until_next_generation,
		"progress_distance": progress_distance,
		"next_bridge_index": _next_bridge_index,
	}


func restore_checkpoint_state(state: Dictionary) -> void:
	clear_all_bridges()
	_rng.state = int(state.get("rng_state", _rng.state))
	distance_until_next_generation = float(state.get("distance_until_next_generation", first_bridge_distance))
	progress_distance = float(state.get("progress_distance", 0.0))
	_next_bridge_index = int(state.get("next_bridge_index", 1))


func get_completed_event_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for event_id: StringName in _completed_event_ids:
		result.append(event_id)
	return result


func reset_for_new_game() -> void:
	total_destroyed = 0
	_completed_event_ids.clear()


func revalidate_after_resize() -> void:
	var scale_factor: float = GameDimensions.width_scale(GameDimensions.viewport_size(self))
	for bridge: Bridge in _active_bridges:
		var bounds: Vector2 = river_generator.get_river_bounds_at_y(bridge.global_position.y)
		bridge.configure(bounds, bridge.event_id, bridge.route_distance, scale_factor)


func _schedule_next_bridge() -> void:
	distance_until_next_generation = _rng.randf_range(
		minf(minimum_bridge_interval, maximum_bridge_interval),
		maxf(minimum_bridge_interval, maximum_bridge_interval)
	)


func _on_bridge_destroyed(bridge: Bridge, event_id: StringName, future_score: int) -> void:
	coordinator.unregister_occupant(bridge)
	if not _completed_event_ids.has(event_id):
		_completed_event_ids[event_id] = true
		total_destroyed += 1
		bridge_destroyed.emit(event_id, future_score)


func _on_bridge_removed(bridge: Bridge) -> void:
	_active_bridges.erase(bridge)
	coordinator.unregister_occupant(bridge)


func _on_viewport_size_changed() -> void:
	call_deferred("revalidate_after_resize")
