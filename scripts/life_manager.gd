class_name LifeManager
extends Node

## Owns finite lives and score milestones independently from respawn flow.

signal lives_changed(remaining_lives: int)
signal extra_life_awarded(remaining_lives: int, milestone: int)
signal lives_depleted

@export var score_manager_path: NodePath
@export_range(1, 20, 1) var initial_lives: int = 3
@export_range(1, 20, 1) var maximum_lives: int = 5
@export_range(100, 100000, 100) var extra_life_interval: int = 10000

var remaining_lives: int = 3

@onready var score_manager: ScoreManager = get_node(score_manager_path) as ScoreManager

var _next_extra_life_milestone: int = 10000


func _ready() -> void:
	remaining_lives = mini(initial_lives, maximum_lives)
	_next_extra_life_milestone = extra_life_interval
	score_manager.score_changed.connect(_on_score_changed)


func lose_life() -> bool:
	if remaining_lives <= 0:
		return false
	remaining_lives -= 1
	lives_changed.emit(remaining_lives)
	if remaining_lives == 0:
		lives_depleted.emit()
	return true


func reset_for_new_game() -> void:
	remaining_lives = mini(initial_lives, maximum_lives)
	_next_extra_life_milestone = extra_life_interval
	lives_changed.emit(remaining_lives)


func get_next_extra_life_milestone() -> int:
	return _next_extra_life_milestone


func _on_score_changed(new_score: int, _awarded_points: int) -> void:
	if extra_life_interval <= 0:
		return
	while new_score >= _next_extra_life_milestone:
		var processed_milestone: int = _next_extra_life_milestone
		_next_extra_life_milestone += extra_life_interval
		if remaining_lives >= maximum_lives:
			continue
		remaining_lives += 1
		lives_changed.emit(remaining_lives)
		extra_life_awarded.emit(remaining_lives, processed_milestone)
