class_name WindowController
extends Node

## Owns fullscreen/windowed transitions while leaving windowed Escape available
## for a future pause menu.

var _fullscreen_active: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fullscreen_active = _display_is_fullscreen() or _project_starts_fullscreen()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause") and is_fullscreen_active():
		set_fullscreen(false)
		get_viewport().set_input_as_handled()


func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen_active())


func set_fullscreen(enabled: bool) -> void:
	_fullscreen_active = enabled
	if DisplayServer.get_name() == "headless":
		return

	if enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		call_deferred("_restore_windowed_geometry")


func is_fullscreen_active() -> bool:
	if DisplayServer.get_name() == "headless":
		return _fullscreen_active
	return _display_is_fullscreen()


func _display_is_fullscreen() -> bool:
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _project_starts_fullscreen() -> bool:
	var configured_mode: int = ProjectSettings.get_setting("display/window/size/mode", 0)
	return configured_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or configured_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func _restore_windowed_geometry() -> void:
	var usable_rect: Rect2i = DisplayServer.screen_get_usable_rect()
	var desired_size: Vector2 = GameDimensions.REFERENCE_SIZE
	var maximum_size: Vector2 = Vector2(usable_rect.size) * 0.9
	var fit_scale: float = minf(1.0, minf(
		maximum_size.x / desired_size.x,
		maximum_size.y / desired_size.y
	))
	var window_size: Vector2i = Vector2i((desired_size * fit_scale).round())
	DisplayServer.window_set_size(window_size)
	var centered_position: Vector2i = usable_rect.position + (usable_rect.size - window_size) / 2
	DisplayServer.window_set_position(centered_position)
