class_name FuelController
extends Node

## Owns fuel quantity, speed-dependent consumption and flat-rate refueling.

signal fuel_changed(current_fuel: float, fuel_ratio: float)
signal low_fuel_entered
signal critical_fuel_entered
signal fuel_depleted
signal refueling_started
signal refueling_ended

enum FuelLevel {
	NORMAL,
	LOW,
	CRITICAL,
	EMPTY,
}

@export var speed_controller_path: NodePath
@export_range(1.0, 1000.0, 1.0) var maximum_fuel: float = 100.0
@export_range(0.0, 1000.0, 1.0) var initial_fuel: float = 100.0
@export_range(0.0, 20.0, 0.1) var minimum_speed_consumption: float = 0.6
@export_range(0.0, 20.0, 0.1) var normal_speed_consumption: float = 1.0
@export_range(0.0, 20.0, 0.1) var maximum_speed_consumption: float = 1.8
@export_range(0.0, 500.0, 1.0) var refueling_rate: float = 60.0
@export_range(0.0, 1.0, 0.01) var low_fuel_ratio: float = 0.25
@export_range(0.0, 1.0, 0.01) var critical_fuel_ratio: float = 0.10

var current_fuel: float
var current_consumption_rate: float = 0.0
var simulation_enabled: bool = true
var is_refueling: bool:
	get:
		return not _refueling_sources.is_empty()

@onready var speed_controller: SpeedController = get_node(speed_controller_path) as SpeedController

var _fuel_level: FuelLevel = FuelLevel.NORMAL
var _refueling_sources: Dictionary = {}


func _ready() -> void:
	current_fuel = clampf(initial_fuel, 0.0, maximum_fuel)
	current_consumption_rate = get_consumption_rate_for_speed(speed_controller.current_speed)
	_fuel_level = _get_fuel_level()
	fuel_changed.emit(current_fuel, get_fuel_ratio())


func _physics_process(delta: float) -> void:
	if not simulation_enabled:
		return

	_cleanup_invalid_sources()
	current_consumption_rate = get_consumption_rate_for_speed(speed_controller.current_speed)
	var fuel_delta: float = -current_consumption_rate * delta
	if is_refueling:
		fuel_delta += refueling_rate * delta
	set_fuel(current_fuel + fuel_delta)


func get_consumption_rate_for_speed(speed: float) -> float:
	if speed <= speed_controller.normal_speed:
		var lower_weight: float = inverse_lerp(
			speed_controller.minimum_speed,
			speed_controller.normal_speed,
			clampf(speed, speed_controller.minimum_speed, speed_controller.normal_speed)
		)
		return lerpf(minimum_speed_consumption, normal_speed_consumption, lower_weight)

	var upper_weight: float = inverse_lerp(
		speed_controller.normal_speed,
		speed_controller.maximum_speed,
		clampf(speed, speed_controller.normal_speed, speed_controller.maximum_speed)
	)
	return lerpf(normal_speed_consumption, maximum_speed_consumption, upper_weight)


func set_fuel(value: float) -> void:
	var previous_fuel: float = current_fuel
	current_fuel = clampf(value, 0.0, maximum_fuel)
	if not is_equal_approx(previous_fuel, current_fuel):
		fuel_changed.emit(current_fuel, get_fuel_ratio())
	_update_fuel_level()


func reset_fuel() -> void:
	clear_refueling_sources()
	set_fuel(maximum_fuel)


func get_fuel_ratio() -> float:
	if maximum_fuel <= 0.0:
		return 0.0
	return current_fuel / maximum_fuel


func begin_refueling(source: Object) -> void:
	if not simulation_enabled or source == null:
		return
	var source_id: int = source.get_instance_id()
	if _refueling_sources.has(source_id):
		return
	var was_refueling: bool = is_refueling
	_refueling_sources[source_id] = weakref(source)
	if not was_refueling:
		refueling_started.emit()


func end_refueling(source: Object) -> void:
	if source == null:
		return
	var was_refueling: bool = is_refueling
	_refueling_sources.erase(source.get_instance_id())
	if was_refueling and not is_refueling:
		refueling_ended.emit()


func clear_refueling_sources() -> void:
	var was_refueling: bool = is_refueling
	_refueling_sources.clear()
	if was_refueling:
		refueling_ended.emit()


func set_simulation_enabled(enabled: bool) -> void:
	simulation_enabled = enabled
	if not enabled:
		clear_refueling_sources()


func _cleanup_invalid_sources() -> void:
	var invalid_ids: Array[int] = []
	for source_id: int in _refueling_sources:
		var source_reference: WeakRef = _refueling_sources[source_id] as WeakRef
		if source_reference.get_ref() == null:
			invalid_ids.append(source_id)
	if invalid_ids.is_empty():
		return
	var was_refueling: bool = is_refueling
	for source_id: int in invalid_ids:
		_refueling_sources.erase(source_id)
	if was_refueling and not is_refueling:
		refueling_ended.emit()


func _update_fuel_level() -> void:
	var new_level: FuelLevel = _get_fuel_level()
	if new_level == _fuel_level:
		return
	_fuel_level = new_level
	match _fuel_level:
		FuelLevel.LOW:
			low_fuel_entered.emit()
		FuelLevel.CRITICAL:
			critical_fuel_entered.emit()
		FuelLevel.EMPTY:
			fuel_depleted.emit()


func _get_fuel_level() -> FuelLevel:
	var ratio: float = get_fuel_ratio()
	if current_fuel <= 0.0:
		return FuelLevel.EMPTY
	if ratio <= critical_fuel_ratio:
		return FuelLevel.CRITICAL
	if ratio <= low_fuel_ratio:
		return FuelLevel.LOW
	return FuelLevel.NORMAL
