extends SceneTree

## Graphical Compatibility-renderer review for every new UI presentation state.

var main: GameManager
var fuel_hud: FuelHUD
var messages: CheckpointMessage
var game_over: GameOverScreen
var refuel_source: Node


func _init() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	(main.get_node("HighScoreManager") as HighScoreManager).save_path = "user://ui_capture_score.cfg"
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	main.debug_hud.set_debug_visible(false)
	fuel_hud = main.get_node("UI/GameHUD/HUDRow/FuelHUD") as FuelHUD
	messages = main.get_node("UI/CheckpointMessage") as CheckpointMessage
	game_over = main.get_node("UI/GameOverScreen") as GameOverScreen
	messages.display_duration = 8.0
	main.score_manager.award_event(&"capture_score", 800)
	messages._on_new_game_started()

	main.fuel_controller.set_fuel(100.0)
	await _save("res://tests/ui_hud_gameplay.png")
	await _save("res://tests/ui_compact_hud_preview.png")
	main.fuel_controller.set_fuel(20.0)
	await _save("res://tests/ui_fuel_low.png")
	main.fuel_controller.set_fuel(5.0)
	await _save("res://tests/ui_fuel_critical.png")

	refuel_source = Node.new()
	main.add_child(refuel_source)
	main.fuel_controller.set_simulation_enabled(true)
	main.fuel_controller.begin_refueling(refuel_source)
	await _save("res://tests/ui_fuel_refueling.png")
	main.fuel_controller.end_refueling(refuel_source)

	await _capture_banner(&"checkpoint", "res://tests/ui_banner_checkpoint.png")
	await _capture_banner(&"extra_life", "res://tests/ui_banner_extra_life.png")
	await _capture_banner(&"new_record", "res://tests/ui_banner_new_record.png")

	game_over._on_game_over_started(13800, 24600, 4, 38925.0)
	game_over.restart_button.release_focus()
	await _save("res://tests/ui_game_over_normal.png")
	game_over.restart_button.grab_focus()
	await _save("res://tests/ui_game_over_focus.png")
	game_over.restart_button.toggle_mode = true
	game_over.restart_button.button_pressed = true
	await _save("res://tests/ui_game_over_pressed.png")
	game_over.hide()
	messages._on_new_game_started()

	await _resize_and_capture(Vector2i(1280, 720), "res://tests/ui_layout_1280x720.png")
	await _resize_and_capture(Vector2i(1920, 1200), "res://tests/ui_layout_1920x1200.png")
	var window_controller: WindowController = main.get_node("WindowController") as WindowController
	window_controller.set_fullscreen(true)
	await create_timer(0.5).timeout
	window_controller.set_fullscreen(false)
	await create_timer(0.5).timeout
	await _save("res://tests/ui_compact_hud_windowed_after_toggle.png")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ui_capture_score.cfg"))
	print("UI_VISUAL_PREVIEWS_CAPTURED")
	quit(0)


func _capture_banner(kind: StringName, path: String) -> void:
	messages._on_new_game_started()
	messages._enqueue_notification(kind)
	await create_timer(0.28).timeout
	await _save(path)


func _resize_and_capture(size: Vector2i, path: String) -> void:
	DisplayServer.window_set_size(size)
	root.size = size
	await process_frame
	await process_frame
	await _save(path)


func _save(path: String) -> void:
	RenderingServer.force_draw(false)
	await process_frame
	root.get_texture().get_image().save_png(path)
