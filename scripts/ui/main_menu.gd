class_name MainMenu
extends Control

## Initial scene and owner of menu/settings transitions; gameplay stays independent.

@export_file("*.tscn") var gameplay_scene_path: String = "res://scenes/main.tscn"
@export_range(0.05, 1.0, 0.05) var transition_duration: float = 0.20

@onready var main_content: Control = $MainContent
@onready var logo: TextureRect = $MainContent/Logo
@onready var buttons: VBoxContainer = $MainContent/Buttons
@onready var start_button: MenuTextureButton = $MainContent/Buttons/Start
@onready var settings_button: MenuTextureButton = $MainContent/Buttons/Settings
@onready var settings_menu: SettingsMenu = $SettingsMenu
@onready var fade_overlay: ColorRect = $FadeOverlay
@onready var window_controller: WindowController = $WindowController

var _transitioning: bool = false


func _ready() -> void:
	var audio_manager: Variant = get_node_or_null("/root/AudioManager")
	if audio_manager != null:
		audio_manager.stop_gameplay_audio()
	start_button.pressed.connect(_play_click)
	settings_button.pressed.connect(_play_click)
	start_button.pressed.connect(start_game)
	settings_button.pressed.connect(open_settings)
	settings_menu.closed.connect(_on_settings_closed)
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	fade_overlay.modulate.a = 1.0
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var fade_in: Tween = create_tween()
	fade_in.tween_property(fade_overlay, "modulate:a", 0.0, transition_duration)
	await fade_in.finished
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	start_button.grab_focus()


func _play_click() -> void:
	var audio_manager: Variant = get_node_or_null("/root/AudioManager")
	if audio_manager != null:
		audio_manager.play_menu_confirm()


func _unhandled_input(event: InputEvent) -> void:
	if not settings_menu.visible or not event.is_action_pressed("pause"):
		return
	if window_controller.is_fullscreen_active():
		window_controller.set_fullscreen(false)
	else:
		settings_menu.close()
	get_viewport().set_input_as_handled()


func start_game() -> void:
	if _transitioning or settings_menu.visible:
		return
	_transitioning = true
	start_button.disabled = true
	settings_button.disabled = true
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	while Input.is_action_pressed("shoot"):
		await get_tree().process_frame
	var fade_out: Tween = create_tween()
	fade_out.tween_property(fade_overlay, "modulate:a", 1.0, transition_duration)
	await fade_out.finished
	get_tree().change_scene_to_file(gameplay_scene_path)


func open_settings() -> void:
	if _transitioning or settings_menu.visible:
		return
	main_content.hide()
	settings_menu.open()


func _on_settings_closed() -> void:
	main_content.show()
	settings_button.grab_focus()


func _apply_responsive_layout() -> void:
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	var reference_scale: float = clampf(
		minf(viewport_size.x / 1600.0, viewport_size.y / 900.0),
		0.78,
		1.15
	)
	var logo_size: Vector2 = Vector2(760.0, 418.0) * reference_scale
	logo.custom_minimum_size = logo_size
	logo.offset_left = -logo_size.x * 0.5
	logo.offset_right = logo_size.x * 0.5
	logo.offset_top = viewport_size.y * 0.035
	logo.offset_bottom = logo.offset_top + logo_size.y
	var button_size: Vector2 = Vector2(500.0, 105.0) * reference_scale
	start_button.custom_minimum_size = button_size
	settings_button.custom_minimum_size = button_size
	buttons.custom_minimum_size = Vector2(button_size.x, button_size.y * 2.0 + 20.0 * reference_scale)
	buttons.offset_left = -button_size.x * 0.5
	buttons.offset_right = button_size.x * 0.5
	buttons.offset_top = 0.0
	buttons.offset_bottom = buttons.custom_minimum_size.y
	buttons.add_theme_constant_override("separation", roundi(20.0 * reference_scale))
