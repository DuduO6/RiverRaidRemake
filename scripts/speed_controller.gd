class_name SpeedController
extends Node

## Owns the forward flight speed and responds to the acceleration input actions.

@export_range(0.0, 1000.0, 1.0) var normal_speed: float = 210.0
@export_range(0.0, 1000.0, 1.0) var minimum_speed: float = 110.0
@export_range(0.0, 1000.0, 1.0) var maximum_speed: float = 420.0
@export_range(0.0, 2000.0, 1.0) var acceleration: float = 280.0
@export_range(0.0, 2000.0, 1.0) var deceleration: float = 280.0

var current_speed: float
var input_enabled: bool = true


func _ready() -> void:
	current_speed = clampf(normal_speed, minimum_speed, maximum_speed)


func _physics_process(delta: float) -> void:
	if not input_enabled:
		return

	var target_speed: float = _get_target_speed()
	var change_rate: float = acceleration if target_speed > current_speed else deceleration
	current_speed = move_toward(current_speed, target_speed, change_rate * delta)


func _get_target_speed() -> float:
	var accelerating: bool = Input.is_action_pressed("accelerate")
	var decelerating: bool = Input.is_action_pressed("decelerate")

	if accelerating == decelerating:
		return clampf(normal_speed, minimum_speed, maximum_speed)
	if accelerating:
		return maximum_speed
	return minimum_speed


func set_input_enabled(is_enabled: bool) -> void:
	input_enabled = is_enabled


func reset_to_normal() -> void:
	current_speed = clampf(normal_speed, minimum_speed, maximum_speed)
