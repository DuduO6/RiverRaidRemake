class_name HighScoreManager
extends Node

## Loads and stores only the local high score using Godot's ConfigFile.

signal high_score_changed(new_high_score: int)

@export var score_manager_path: NodePath
@export var save_path: String = "user://river_raid_score.cfg"

var high_score: int = 0

@onready var score_manager: ScoreManager = get_node(score_manager_path) as ScoreManager


func _ready() -> void:
	load_high_score()
	score_manager.score_changed.connect(_on_score_changed)


func load_high_score() -> int:
	var config: ConfigFile = ConfigFile.new()
	var error: Error = config.load(save_path)
	if error != OK:
		high_score = 0
		return high_score
	var stored_value: Variant = config.get_value("score", "high_score", 0)
	if stored_value is int or stored_value is float:
		high_score = maxi(int(stored_value), 0)
	else:
		high_score = 0
	return high_score


func record_score(score: int) -> bool:
	if score <= high_score:
		return false
	high_score = score
	high_score_changed.emit(high_score)
	return true


func save_high_score() -> Error:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("score", "high_score", high_score)
	return config.save(save_path)


func _on_score_changed(new_score: int, _awarded_points: int) -> void:
	record_score(new_score)
