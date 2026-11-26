class_name CheckpointManager
extends Node

## Keeps one bounded procedural snapshot and restores transient gameplay from it.

signal checkpoint_reached(checkpoint_id: StringName)

@export var river_generator_path: NodePath
@export var enemy_manager_path: NodePath
@export var fuel_manager_path: NodePath
@export var bridge_manager_path: NodePath
@export var island_manager_path: NodePath
@export var projectile_manager_path: NodePath

var current_checkpoint_id: StringName = &"START"
var checkpoint_distance: float = 0.0
var checkpoints_reached: int = 0

@onready var river_generator: RiverGenerator = get_node(river_generator_path) as RiverGenerator
@onready var enemy_manager: EnemyManager = get_node(enemy_manager_path) as EnemyManager
@onready var fuel_manager: FuelManager = get_node(fuel_manager_path) as FuelManager
@onready var bridge_manager: BridgeManager = get_node(bridge_manager_path) as BridgeManager
@onready var island_manager: IslandManager = get_node(island_manager_path) as IslandManager
@onready var projectile_manager: ProjectileManager = get_node(projectile_manager_path) as ProjectileManager

var _snapshot: Dictionary = {}
var _initial_snapshot: Dictionary = {}
var _registered_bridge_ids: Dictionary = {}


func _ready() -> void:
	bridge_manager.destroyed_bridge_crossed.connect(_on_destroyed_bridge_crossed)
	call_deferred("_capture_initial_checkpoint")


func register_checkpoint(bridge_id: StringName, progress_distance: float) -> bool:
	if _registered_bridge_ids.has(bridge_id):
		return false
	_registered_bridge_ids[bridge_id] = true
	current_checkpoint_id = bridge_id
	checkpoint_distance = progress_distance
	checkpoints_reached += 1
	_capture_snapshot()
	checkpoint_reached.emit(current_checkpoint_id)
	return true


func restore_last_checkpoint() -> float:
	projectile_manager.clear_projectiles()
	if _snapshot.is_empty():
		_capture_snapshot()
	# Managers unregister their transient objects before river geometry is rebuilt.
	enemy_manager.restore_checkpoint_state(_snapshot.get("enemies", {}))
	fuel_manager.restore_checkpoint_state(_snapshot.get("fuel", {}))
	bridge_manager.restore_checkpoint_state(_snapshot.get("bridges", {}))
	island_manager.restore_checkpoint_state(_snapshot.get("islands", {}))
	river_generator.restore_checkpoint_state(_snapshot.get("river", {}))
	return checkpoint_distance


func reset_for_new_game() -> float:
	_registered_bridge_ids.clear()
	current_checkpoint_id = &"START"
	checkpoint_distance = 0.0
	checkpoints_reached = 0
	if _initial_snapshot.is_empty():
		_capture_snapshot()
		_initial_snapshot = _snapshot.duplicate(true)
	_snapshot = _initial_snapshot.duplicate(true)
	return restore_last_checkpoint()


func distance_from_checkpoint(current_distance: float) -> float:
	return maxf(current_distance - checkpoint_distance, 0.0)


func _capture_initial_checkpoint() -> void:
	if _snapshot.is_empty():
		_capture_snapshot()
		_initial_snapshot = _snapshot.duplicate(true)


func _capture_snapshot() -> void:
	_snapshot = {
		"river": river_generator.capture_checkpoint_state(),
		"enemies": enemy_manager.capture_checkpoint_state(),
		"fuel": fuel_manager.capture_checkpoint_state(),
		"bridges": bridge_manager.capture_checkpoint_state(),
		"islands": island_manager.capture_checkpoint_state(),
	}


func _on_destroyed_bridge_crossed(bridge_id: StringName, progress_distance: float) -> void:
	register_checkpoint(bridge_id, progress_distance)
