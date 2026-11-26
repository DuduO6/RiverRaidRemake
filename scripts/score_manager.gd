class_name ScoreManager
extends Node

## Owns score and awards each stable procedural event at most once per run.

signal score_changed(new_score: int, awarded_points: int)
signal score_reset

@export var enemy_manager_path: NodePath
@export var fuel_manager_path: NodePath
@export var bridge_manager_path: NodePath
@export var checkpoint_manager_path: NodePath

var current_score: int = 0

@onready var enemy_manager: EnemyManager = get_node(enemy_manager_path) as EnemyManager
@onready var fuel_manager: FuelManager = get_node(fuel_manager_path) as FuelManager
@onready var bridge_manager: BridgeManager = get_node(bridge_manager_path) as BridgeManager
@onready var checkpoint_manager: CheckpointManager = get_node(checkpoint_manager_path) as CheckpointManager

var _scored_event_ids: Dictionary = {}


func _ready() -> void:
	enemy_manager.enemy_destroyed.connect(_on_enemy_destroyed)
	fuel_manager.station_destroyed.connect(_on_station_destroyed)
	bridge_manager.bridge_destroyed.connect(_on_bridge_destroyed)
	checkpoint_manager.checkpoint_reached.connect(_on_checkpoint_reached)


func reset_for_new_game() -> void:
	current_score = 0
	_scored_event_ids.clear()
	score_reset.emit()
	score_changed.emit(current_score, 0)


func award_event(event_id: StringName, points: int) -> bool:
	if event_id.is_empty() or points <= 0 or _scored_event_ids.has(event_id):
		return false
	_scored_event_ids[event_id] = true
	current_score += points
	score_changed.emit(current_score, points)
	return true


func get_tracked_event_count() -> int:
	return _scored_event_ids.size()


func _on_enemy_destroyed(
	event_id: StringName,
	_enemy_type: StringName,
	future_score: int
) -> void:
	award_event(event_id, future_score)


func _on_station_destroyed(event_id: StringName, future_score: int) -> void:
	award_event(event_id, future_score)


func _on_bridge_destroyed(event_id: StringName, future_score: int) -> void:
	award_event(event_id, future_score)


func _on_checkpoint_reached(_checkpoint_id: StringName) -> void:
	# Only the latest checkpoint can be restored; older events cannot reappear.
	_scored_event_ids.clear()
