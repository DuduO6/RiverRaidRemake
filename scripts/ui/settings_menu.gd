class_name SettingsMenu
extends Control

## Four real-time audio controls backed by AudioManager buses and persistence.

signal closed

const BUS_ORDER: Array[StringName] = [&"Master", &"Shots", &"Engine", &"Alerts"]
const UNMUTE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/processed/ui/settings/unmute_normal.png"),
	preload("res://assets/processed/ui/settings/unmute_hover.png"),
	preload("res://assets/processed/ui/settings/unmute_pressed.png"),
	preload("res://assets/processed/ui/settings/unmute_focus.png"),
]
const MUTE_TEXTURES: Array[Texture2D] = [
	preload("res://assets/processed/ui/settings/mute_normal.png"),
	preload("res://assets/processed/ui/settings/mute_hover.png"),
	preload("res://assets/processed/ui/settings/mute_pressed.png"),
	preload("res://assets/processed/ui/settings/mute_focus.png"),
]

@onready var panel: PanelContainer = $Center/Panel
@onready var master_slider: HSlider = $Center/Panel/Margin/Content/Rows/Master/Margin/Row/Slider
@onready var shots_slider: HSlider = $Center/Panel/Margin/Content/Rows/Shots/Margin/Row/Slider
@onready var engine_slider: HSlider = $Center/Panel/Margin/Content/Rows/Engine/Margin/Row/Slider
@onready var alerts_slider: HSlider = $Center/Panel/Margin/Content/Rows/Alerts/Margin/Row/Slider
@onready var master_percent: Label = $Center/Panel/Margin/Content/Rows/Master/Margin/Row/Percent
@onready var shots_percent: Label = $Center/Panel/Margin/Content/Rows/Shots/Margin/Row/Percent
@onready var engine_percent: Label = $Center/Panel/Margin/Content/Rows/Engine/Margin/Row/Percent
@onready var alerts_percent: Label = $Center/Panel/Margin/Content/Rows/Alerts/Margin/Row/Percent
@onready var master_mute: MenuTextureButton = $Center/Panel/Margin/Content/Rows/Master/Margin/Row/Mute
@onready var shots_mute: MenuTextureButton = $Center/Panel/Margin/Content/Rows/Shots/Margin/Row/Mute
@onready var engine_mute: MenuTextureButton = $Center/Panel/Margin/Content/Rows/Engine/Margin/Row/Mute
@onready var alerts_mute: MenuTextureButton = $Center/Panel/Margin/Content/Rows/Alerts/Margin/Row/Mute
@onready var restore_button: MenuTextureButton = $Center/Panel/Margin/Content/Actions/Restore
@onready var back_button: MenuTextureButton = $Center/Panel/Margin/Content/Actions/Back

var audio_manager: Variant
var _sliders: Dictionary = {}
var _percent_labels: Dictionary = {}
var _mute_buttons: Dictionary = {}
var _transitioning: bool = false
var _panel_tween: Tween


func _ready() -> void:
	audio_manager = get_node_or_null("/root/AudioManager")
	_sliders = {
		&"Master": master_slider,
		&"Shots": shots_slider,
		&"Engine": engine_slider,
		&"Alerts": alerts_slider,
	}
	_percent_labels = {
		&"Master": master_percent,
		&"Shots": shots_percent,
		&"Engine": engine_percent,
		&"Alerts": alerts_percent,
	}
	_mute_buttons = {
		&"Master": master_mute,
		&"Shots": shots_mute,
		&"Engine": engine_mute,
		&"Alerts": alerts_mute,
	}
	for bus_name: StringName in BUS_ORDER:
		var slider: HSlider = _sliders[bus_name]
		var mute_button: MenuTextureButton = _mute_buttons[bus_name]
		slider.value_changed.connect(_on_slider_value_changed.bind(bus_name))
		slider.drag_ended.connect(_on_slider_drag_ended.bind(bus_name))
		mute_button.pressed.connect(_play_click)
		mute_button.pressed.connect(_on_mute_pressed.bind(bus_name))
	restore_button.pressed.connect(_play_click)
	back_button.pressed.connect(_play_click)
	restore_button.pressed.connect(_on_restore_pressed)
	back_button.pressed.connect(close)
	hide()


func _play_click() -> void:
	if audio_manager != null:
		audio_manager.play_menu_confirm()


func open() -> void:
	if _transitioning or visible:
		return
	_transitioning = true
	_refresh_all()
	show()
	panel.modulate.a = 0.0
	panel.scale = Vector2.ONE * 0.96
	panel.pivot_offset = panel.size * 0.5
	if _panel_tween != null:
		_panel_tween.kill()
	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.tween_property(panel, "modulate:a", 1.0, 0.18)
	_panel_tween.tween_property(panel, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await _panel_tween.finished
	_transitioning = false
	master_slider.grab_focus()


func close() -> void:
	if _transitioning or not visible:
		return
	_transitioning = true
	if audio_manager != null:
		audio_manager.save_settings()
	if _panel_tween != null:
		_panel_tween.kill()
	_panel_tween = create_tween().set_parallel(true)
	_panel_tween.tween_property(panel, "modulate:a", 0.0, 0.15)
	_panel_tween.tween_property(panel, "scale", Vector2.ONE * 0.97, 0.15)
	await _panel_tween.finished
	hide()
	panel.scale = Vector2.ONE
	panel.modulate.a = 1.0
	_transitioning = false
	closed.emit()


func get_displayed_percentage(bus_name: StringName) -> int:
	var label: Label = _percent_labels.get(bus_name) as Label
	return int(label.text.trim_suffix("%")) if label != null else -1


func is_bus_muted(bus_name: StringName) -> bool:
	return audio_manager != null and audio_manager.is_bus_muted(bus_name)


func _refresh_all() -> void:
	if audio_manager == null:
		return
	for bus_name: StringName in BUS_ORDER:
		var slider: HSlider = _sliders[bus_name]
		slider.set_value_no_signal(roundf(audio_manager.get_bus_volume_linear(bus_name) * 100.0))
		_update_percent(bus_name, slider.value)
		_update_mute_button(bus_name)


func _on_slider_value_changed(value: float, bus_name: StringName) -> void:
	_update_percent(bus_name, value)
	if audio_manager != null:
		audio_manager.set_bus_volume_linear(bus_name, value / 100.0, false)


func _on_slider_drag_ended(value_changed: bool, _bus_name: StringName) -> void:
	if value_changed and audio_manager != null:
		audio_manager.save_settings()


func _on_mute_pressed(bus_name: StringName) -> void:
	if audio_manager == null:
		return
	audio_manager.set_bus_muted(bus_name, not audio_manager.is_bus_muted(bus_name), false)
	_update_mute_button(bus_name)
	audio_manager.save_settings()


func _on_restore_pressed() -> void:
	if audio_manager == null:
		return
	audio_manager.restore_default_settings()
	_refresh_all()


func _update_percent(bus_name: StringName, value: float) -> void:
	var label: Label = _percent_labels[bus_name]
	label.text = "%d%%" % roundi(value)


func _update_mute_button(bus_name: StringName) -> void:
	var mute_button: MenuTextureButton = _mute_buttons[bus_name]
	var textures: Array[Texture2D] = MUTE_TEXTURES if audio_manager.is_bus_muted(bus_name) else UNMUTE_TEXTURES
	mute_button.set_state_textures(textures[0], textures[1], textures[2], textures[3])
