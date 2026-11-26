class_name GameOverScreen
extends Control

## Adaptive modal presentation; all statistics remain live Godot labels.

signal menu_navigation_requested
signal menu_confirmation_requested

@export var game_manager_path: NodePath

@onready var game_manager: GameManager = get_node(game_manager_path) as GameManager
@onready var panel: PanelContainer = $Center/Panel
@onready var shade: ColorRect = $Shade
@onready var final_score_label: Label = $Center/Panel/Margin/Content/FinalScore
@onready var high_score_label: Label = $Center/Panel/Margin/Content/HighScore
@onready var checkpoints_label: Label = $Center/Panel/Margin/Content/Checkpoints
@onready var distance_label: Label = $Center/Panel/Margin/Content/Distance
@onready var restart_button: Button = $Center/Panel/Margin/Content/Buttons/Restart
@onready var quit_button: Button = $Center/Panel/Margin/Content/Buttons/Quit

var _last_navigation_control: Control
var _last_navigation_msec: int = 0


func _ready() -> void:
	hide()
	game_manager.game_over_started.connect(_on_game_over_started)
	game_manager.new_game_started.connect(hide)
	restart_button.pressed.connect(_restart)
	quit_button.pressed.connect(_quit)
	for button: Button in [restart_button, quit_button]:
		button.focus_entered.connect(_on_button_entered.bind(button))
		button.mouse_entered.connect(_on_button_entered.bind(button))
	get_viewport().size_changed.connect(_apply_adaptive_layout)
	call_deferred("_apply_adaptive_layout")


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_accept"):
		_restart()
		get_viewport().set_input_as_handled()


func _on_game_over_started(
	final_score: int,
	high_score: int,
	checkpoints_reached: int,
	maximum_distance: float
) -> void:
	final_score_label.text = "PONTUAÇÃO FINAL  %07d" % final_score
	high_score_label.text = "RECORDE  %07d" % high_score
	checkpoints_label.text = "CHECKPOINTS ALCANÇADOS  %d" % checkpoints_reached
	distance_label.text = "DISTÂNCIA MÁXIMA  %.0f px" % maximum_distance
	show()
	restart_button.grab_focus()


func _restart() -> void:
	if not visible:
		return
	menu_confirmation_requested.emit()
	game_manager.start_new_game()


func _quit() -> void:
	if not visible:
		return
	menu_confirmation_requested.emit()
	restart_button.disabled = true
	quit_button.disabled = true
	var transition: Tween = create_tween().set_parallel(true)
	transition.tween_property(panel, "modulate:a", 0.0, 0.18)
	transition.tween_property(shade, "color", Color(0.005, 0.01, 0.02, 1.0), 0.18)
	await transition.finished
	game_manager.return_to_main_menu()


func _on_button_entered(button: Button) -> void:
	if not visible:
		return
	var now: int = Time.get_ticks_msec()
	if button == _last_navigation_control and now - _last_navigation_msec < 120:
		return
	_last_navigation_control = button
	_last_navigation_msec = now
	menu_navigation_requested.emit()


func _apply_adaptive_layout() -> void:
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	panel.custom_minimum_size = Vector2(
		minf(760.0, viewport_size.x * 0.68),
		minf(610.0, viewport_size.y * 0.82)
	)
