class_name DifficultyManager
extends Node

## Advances once per new checkpoint and applies non-cumulative enemy tuning.

signal difficulty_changed(level: int)

@export var checkpoint_manager_path: NodePath
@export var enemy_manager_path: NodePath
@export var progression_enabled: bool = true
@export_range(1, 20, 1) var maximum_level: int = 10

@export_group("Level 1")
@export_range(1, 32, 1) var level_1_maximum_enemies: int = 8
@export_range(0.1, 10.0, 0.1) var level_1_minimum_interval: float = 1.5
@export_range(0.1, 10.0, 0.1) var level_1_maximum_interval: float = 3.5
@export_range(0.1, 3.0, 0.05) var level_1_speed_multiplier: float = 1.0

@export_group("Level 5")
@export_range(1, 32, 1) var level_5_maximum_enemies: int = 10
@export_range(0.1, 10.0, 0.1) var level_5_minimum_interval: float = 1.2
@export_range(0.1, 10.0, 0.1) var level_5_maximum_interval: float = 2.8
@export_range(0.1, 3.0, 0.05) var level_5_speed_multiplier: float = 1.2

@export_group("Level 10")
@export_range(1, 32, 1) var level_10_maximum_enemies: int = 12
@export_range(0.1, 10.0, 0.1) var level_10_minimum_interval: float = 0.9
@export_range(0.1, 10.0, 0.1) var level_10_maximum_interval: float = 2.0
@export_range(0.1, 3.0, 0.05) var level_10_speed_multiplier: float = 1.5

var current_level: int = 1

@onready var checkpoint_manager: CheckpointManager = get_node(checkpoint_manager_path) as CheckpointManager
@onready var enemy_manager: EnemyManager = get_node(enemy_manager_path) as EnemyManager


func _ready() -> void:
	checkpoint_manager.checkpoint_reached.connect(_on_checkpoint_reached)
	_apply_current_level()


func reset_for_new_game() -> void:
	set_level(1)


func set_level(new_level: int) -> void:
	current_level = clampi(new_level, 1, maximum_level)
	_apply_current_level()
	difficulty_changed.emit(current_level)


func get_current_parameters() -> Dictionary:
	if current_level <= 5:
		var weight_to_five: float = float(current_level - 1) / 4.0
		return _interpolate_parameters(
			level_1_maximum_enemies,
			level_1_minimum_interval,
			level_1_maximum_interval,
			level_1_speed_multiplier,
			level_5_maximum_enemies,
			level_5_minimum_interval,
			level_5_maximum_interval,
			level_5_speed_multiplier,
			weight_to_five
		)
	var weight_to_ten: float = float(current_level - 5) / 5.0
	return _interpolate_parameters(
		level_5_maximum_enemies,
		level_5_minimum_interval,
		level_5_maximum_interval,
		level_5_speed_multiplier,
		level_10_maximum_enemies,
		level_10_minimum_interval,
		level_10_maximum_interval,
		level_10_speed_multiplier,
		weight_to_ten
	)


func _apply_current_level() -> void:
	var parameters: Dictionary = get_current_parameters()
	enemy_manager.set_difficulty_parameters(
		int(parameters["maximum_enemies"]),
		float(parameters["minimum_interval"]),
		float(parameters["maximum_interval"]),
		float(parameters["speed_multiplier"])
	)


func _interpolate_parameters(
	start_maximum: int,
	start_minimum_interval: float,
	start_maximum_interval: float,
	start_speed: float,
	end_maximum: int,
	end_minimum_interval: float,
	end_maximum_interval: float,
	end_speed: float,
	weight: float
) -> Dictionary:
	return {
		"maximum_enemies": roundi(lerpf(float(start_maximum), float(end_maximum), weight)),
		"minimum_interval": lerpf(start_minimum_interval, end_minimum_interval, weight),
		"maximum_interval": lerpf(start_maximum_interval, end_maximum_interval, weight),
		"speed_multiplier": lerpf(start_speed, end_speed, weight),
	}


func _on_checkpoint_reached(_checkpoint_id: StringName) -> void:
	if progression_enabled and current_level < maximum_level:
		set_level(current_level + 1)
