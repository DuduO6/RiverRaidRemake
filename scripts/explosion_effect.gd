class_name ExplosionEffect
extends Node2D

## Persistent controller for a non-looping replaceable explosion visual.
## The controller remains reusable by the player; the rendered effect is removed
## from view when animation_finished is emitted.

signal finished

@export_range(0.1, 3.0, 0.05) var duration: float = 8.0 / 12.0
@export_range(0.1, 3.0, 0.05) var effect_scale: float = 0.75

@onready var animation: AnimatedSprite2D = $Animation


func _ready() -> void:
	animation.animation_finished.connect(_on_animation_finished)
	_apply_scale()
	stop()


func play() -> void:
	_apply_scale()
	show()
	animation.play(&"explode")


func stop() -> void:
	animation.stop()
	animation.frame = 0
	hide()


func is_playing() -> bool:
	return visible and animation.is_playing()


func _apply_scale() -> void:
	animation.scale = Vector2.ONE * effect_scale


func _on_animation_finished() -> void:
	hide()
	finished.emit()
