class_name FuelHUD
extends PanelContainer

## Compact signal-driven fuel presentation; positioning belongs to the HUD row.

const COLOR_NORMAL := Color("73c83d")
const COLOR_LOW := Color("f3c344")
const COLOR_CRITICAL := Color("e54835")

@export var fuel_controller_path: NodePath

@onready var fuel_controller: FuelController = get_node(fuel_controller_path) as FuelController
@onready var fuel_bar: ProgressBar = $Margin/Content/Readout/Bar/FuelBar
@onready var percentage_label: Label = $Margin/Content/Readout/Header/Percentage
@onready var refueling_label: Label = $Margin/Content/Readout/Header/Refueling

var _color_state: StringName = &"normal"
var _current_color: Color = Color.TRANSPARENT
var _critical_tween: Tween
var _refueling_tween: Tween


func _ready() -> void:
	fuel_bar.max_value = 100.0
	fuel_controller.fuel_changed.connect(_on_fuel_changed)
	fuel_controller.refueling_started.connect(_on_refueling_started)
	fuel_controller.refueling_ended.connect(_on_refueling_ended)
	_on_fuel_changed(fuel_controller.current_fuel, fuel_controller.get_fuel_ratio())
	refueling_label.visible = fuel_controller.is_refueling
	if refueling_label.visible:
		_start_refueling_animation()


func get_fuel_color_state() -> StringName:
	return _color_state


func _on_fuel_changed(_current_fuel: float, fuel_ratio: float) -> void:
	var percentage: float = clampf(fuel_ratio, 0.0, 1.0) * 100.0
	fuel_bar.value = percentage
	var percentage_text: String = "%d%%" % roundi(percentage)
	if percentage_label.text != percentage_text:
		percentage_label.text = percentage_text
	if fuel_ratio > fuel_controller.low_fuel_ratio:
		_set_color_state(&"normal", COLOR_NORMAL)
	elif fuel_ratio > fuel_controller.critical_fuel_ratio:
		_set_color_state(&"low", COLOR_LOW)
	else:
		_set_color_state(&"critical", COLOR_CRITICAL)


func _set_color_state(state: StringName, color: Color) -> void:
	if _color_state == state and _current_color == color:
		return
	_color_state = state
	_current_color = color
	if _critical_tween != null:
		_critical_tween.kill()
	fuel_bar.modulate = color
	percentage_label.add_theme_color_override("font_color", color)
	if state == &"critical":
		_critical_tween = create_tween().set_loops()
		_critical_tween.tween_property(fuel_bar, "modulate:a", 0.72, 0.55)
		_critical_tween.tween_property(fuel_bar, "modulate:a", 1.0, 0.55)


func _on_refueling_started() -> void:
	refueling_label.show()
	_start_refueling_animation()


func _on_refueling_ended() -> void:
	if _refueling_tween != null:
		_refueling_tween.kill()
	refueling_label.modulate.a = 1.0
	refueling_label.hide()


func _start_refueling_animation() -> void:
	if _refueling_tween != null:
		_refueling_tween.kill()
	_refueling_tween = create_tween().set_loops()
	_refueling_tween.tween_property(refueling_label, "modulate:a", 0.5, 0.45)
	_refueling_tween.tween_property(refueling_label, "modulate:a", 1.0, 0.45)
