class_name CheckpointMessage
extends Control

## Bounded, non-overlapping queue for checkpoint, life and record banners.

signal notification_shown(kind: StringName)

@export var checkpoint_manager_path: NodePath
@export var life_manager_path: NodePath
@export var score_manager_path: NodePath
@export var high_score_manager_path: NodePath
@export var game_manager_path: NodePath
@export var checkpoint_texture: Texture2D
@export var extra_life_texture: Texture2D
@export var new_record_texture: Texture2D
@export_range(0.2, 5.0, 0.1) var display_duration: float = 1.7

@onready var checkpoint_manager: CheckpointManager = get_node(checkpoint_manager_path) as CheckpointManager
@onready var life_manager: LifeManager = get_node(life_manager_path) as LifeManager
@onready var score_manager: ScoreManager = get_node(score_manager_path) as ScoreManager
@onready var high_score_manager: HighScoreManager = get_node(high_score_manager_path) as HighScoreManager
@onready var game_manager: GameManager = get_node(game_manager_path) as GameManager
@onready var banner: TextureRect = $Banner

var _queue: Array[StringName] = []
var _current_notification: StringName = &""
var _record_threshold: int = 0
var _new_record_shown: bool = false
var _active_tween: Tween


func _ready() -> void:
	hide()
	_record_threshold = high_score_manager.high_score
	checkpoint_manager.checkpoint_reached.connect(_on_checkpoint_reached)
	life_manager.extra_life_awarded.connect(_on_extra_life_awarded)
	score_manager.score_changed.connect(_on_score_changed)
	game_manager.new_game_started.connect(_on_new_game_started)


func get_current_notification() -> StringName:
	return _current_notification


func get_queued_notification_count() -> int:
	return _queue.size()


func _on_checkpoint_reached(_checkpoint_id: StringName) -> void:
	_enqueue_notification(&"checkpoint")


func _on_extra_life_awarded(_remaining_lives: int, _milestone: int) -> void:
	_enqueue_notification(&"extra_life")


func _on_score_changed(new_score: int, _awarded_points: int) -> void:
	if not _new_record_shown and new_score > _record_threshold:
		_new_record_shown = true
		_enqueue_notification(&"new_record")


func _on_new_game_started() -> void:
	_queue.clear()
	_current_notification = &""
	_new_record_shown = false
	_record_threshold = high_score_manager.high_score
	if _active_tween != null:
		_active_tween.kill()
	hide()


func _enqueue_notification(kind: StringName) -> void:
	if kind == _current_notification or _queue.has(kind):
		return
	if _queue.size() >= 3:
		return
	_queue.append(kind)
	if _current_notification.is_empty():
		_show_next_notification()


func _show_next_notification() -> void:
	if _queue.is_empty():
		_current_notification = &""
		hide()
		return
	_current_notification = _queue.pop_front()
	match _current_notification:
		&"checkpoint": banner.texture = checkpoint_texture
		&"extra_life": banner.texture = extra_life_texture
		&"new_record": banner.texture = new_record_texture
	notification_shown.emit(_current_notification)
	show()
	modulate.a = 0.0
	var target_y: float = position.y
	position.y = target_y - 10.0
	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(self, "modulate:a", 1.0, 0.2)
	_active_tween.tween_property(self, "position:y", target_y, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _active_tween.finished
	await get_tree().create_timer(display_duration).timeout
	if not is_inside_tree() or _current_notification.is_empty():
		return
	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(self, "modulate:a", 0.0, 0.22)
	_active_tween.tween_property(self, "position:y", target_y - 8.0, 0.22)
	await _active_tween.finished
	position.y = target_y
	_current_notification = &""
	_show_next_notification()
