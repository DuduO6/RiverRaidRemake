extends SceneTree

## Graphical review captures for the definitive menu and audio settings screens.

var menu: MainMenu
var audio: Variant


func _init() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	await process_frame

	audio = root.get_node_or_null("AudioManager")
	if audio == null:
		audio = (load("res://scenes/audio_manager.tscn") as PackedScene).instantiate()
		root.add_child(audio)
	audio.restore_default_settings()

	menu = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	root.add_child(menu)
	current_scene = menu
	await create_timer(0.30).timeout
	await _save("res://tests/main_menu_preview.png")

	menu.start_button.set_preview_state(&"hover")
	await _save("res://tests/main_menu_start_hover.png")
	menu.start_button.restore_authored_states()
	menu.settings_button.set_preview_state(&"hover")
	await _save("res://tests/main_menu_settings_hover.png")
	menu.settings_button.restore_authored_states()

	menu.open_settings()
	await create_timer(0.24).timeout
	var settings: SettingsMenu = menu.settings_menu
	settings.master_slider.value = 82.0
	settings.shots_slider.value = 55.0
	settings.engine_slider.value = 65.0
	settings.alerts_slider.value = 35.0
	await _save("res://tests/settings_menu_preview.png")

	settings._on_mute_pressed(&"Shots")
	await _save("res://tests/settings_menu_muted.png")
	DisplayServer.window_set_size(Vector2i(1920, 1200))
	root.size = Vector2i(1920, 1200)
	await process_frame
	await process_frame
	settings.shots_mute.set_preview_state(&"hover")
	settings.back_button.set_preview_state(&"hover")
	await _save("res://tests/settings_menu_hover.png")
	settings.shots_mute.restore_authored_states()
	settings.back_button.restore_authored_states()
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	await process_frame
	await process_frame

	settings.close()
	await create_timer(0.20).timeout
	menu.settings_button.set_preview_state(&"normal")
	menu.start_button.set_preview_state(&"pressed")
	menu.start_game()
	await create_timer(menu.transition_duration * 0.55).timeout
	await _save("res://tests/menu_gameplay_transition_preview.png")
	await create_timer(menu.transition_duration + 0.10).timeout

	audio.restore_default_settings()
	print("MENU_VISUAL_PREVIEWS_CAPTURED")
	quit(0)


func _save(path: String) -> void:
	RenderingServer.force_draw(false)
	await process_frame
	var error: Error = root.get_texture().get_image().save_png(path)
	if error != OK:
		push_error("Could not save menu preview: %s" % path)
		quit(1)
