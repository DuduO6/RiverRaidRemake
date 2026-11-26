extends SceneTree

var failures: Array[String] = []
var audio: Variant


func _init() -> void:
	root.size = Vector2i(1600, 900)
	audio = root.get_node_or_null("AudioManager")
	if audio == null:
		audio = (load("res://scenes/audio_manager.tscn") as PackedScene).instantiate()
		root.add_child(audio)
	_check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/ui/main_menu.tscn", "main menu is initial scene")
	_validate_processed_assets()

	var menu: MainMenu = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate() as MainMenu
	root.add_child(menu)
	current_scene = menu
	await create_timer(0.28).timeout
	_validate_button_states(menu)
	_check(not _contains_gameplay_node(menu), "menu has no gameplay processing")
	_check(menu.start_button.has_focus(), "initial focus on start")
	await _press_action(&"ui_down")
	_check(menu.settings_button.has_focus(), "keyboard moves to settings")
	await _press_action(&"ui_up")
	_check(menu.start_button.has_focus(), "keyboard returns to start")

	var initial_node_count: int = _count_nodes(menu)
	audio.reset_play_telemetry()
	menu.settings_button.pressed.emit()
	await create_timer(0.24).timeout
	_check(audio.get_play_count(&"menu_confirm") == 1, "settings button plays one click")
	var settings: SettingsMenu = menu.settings_menu
	_check(settings.visible and not menu.main_content.visible, "settings opens over preserved background")
	_check(settings.master_slider.has_focus(), "settings transfers focus")
	var master_before_keyboard: float = settings.master_slider.value
	await _press_action(&"ui_left")
	_check(settings.master_slider.value == master_before_keyboard - 1.0, "keyboard adjusts selected slider")
	_validate_audio_controls(settings)
	await _press_action(&"ui_down")
	_check(settings.shots_slider.has_focus(), "keyboard navigates sliders")
	settings.back_button.pressed.emit()
	await create_timer(0.20).timeout
	_check(not settings.visible and menu.main_content.visible, "back button closes settings")
	_check(menu.settings_button.has_focus(), "focus returns to settings button")

	menu.settings_button.pressed.emit()
	await create_timer(0.24).timeout
	menu.window_controller.set_fullscreen(false)
	await _press_action(&"toggle_fullscreen")
	_check(menu.window_controller.is_fullscreen_active(), "F11 action enters fullscreen")
	await _press_action(&"pause")
	_check(not menu.window_controller.is_fullscreen_active() and settings.visible, "first Escape exits fullscreen")
	await _press_action(&"pause")
	await create_timer(0.20).timeout
	_check(not settings.visible, "windowed Escape returns to main menu")

	for cycle: int in range(8):
		menu.open_settings()
		await create_timer(0.20).timeout
		settings.close()
		await create_timer(0.18).timeout
	_check(_count_nodes(menu) == initial_node_count, "stable nodes after settings cycles")
	await _validate_responsive_layout(menu)

	audio.reset_play_telemetry()
	menu.start_button.pressed.emit()
	menu.start_game()
	await create_timer(0.35).timeout
	await process_frame
	var game: GameManager = current_scene as GameManager
	_check(game != null, "start loads gameplay")
	_check(_count_game_instances() == 1, "single gameplay instance")
	if game != null:
		_check(game.projectile_manager.active_projectile_count == 0, "menu confirmation does not shoot")
		_check(
			audio.engine_player.playing,
			"engine starts automatically with gameplay: player=%s game=%s enabled=%s stream=%s" % [
				game.player.get_state_name(),
				game.get_game_state_name(),
				audio._gameplay_audio_enabled,
				audio.engine_player.stream != null,
			]
		)
		_check(audio.get_play_count(&"engine") == 1, "engine starts exactly once")
		_check(not audio.is_bus_muted(&"Engine"), "engine bus is audible")
		var game_over: GameOverScreen = game.get_node("UI/GameOverScreen") as GameOverScreen
		game_over._on_game_over_started(1200, 2400, 1, 900.0)
		game_over._quit()
		await create_timer(0.28).timeout
		await process_frame
		_check(current_scene is MainMenu, "game over exit returns to menu")
	_check(audio.get_play_count(&"menu_move") == 0, "hover and navigation remain silent")
	_check(audio.get_play_count(&"menu_confirm") == 2, "start and game over exit play one click each")
	_check(audio.get_play_count(&"shoot") == 0, "menus add no shot audio")

	audio.restore_default_settings()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	audio.queue_free()
	await process_frame
	await process_frame
	_finish()


func _validate_processed_assets() -> void:
	for path: String in [
		"res://assets/processed/ui/menu/logo.png",
		"res://assets/processed/ui/menu/start_normal.png",
		"res://assets/processed/ui/menu/start_hover.png",
		"res://assets/processed/ui/menu/start_pressed.png",
		"res://assets/processed/ui/menu/start_focus.png",
		"res://assets/processed/ui/menu/settings_normal.png",
		"res://assets/processed/ui/menu/settings_hover.png",
		"res://assets/processed/ui/menu/settings_pressed.png",
		"res://assets/processed/ui/menu/settings_focus.png",
		"res://assets/processed/ui/settings/panel.png",
		"res://assets/processed/ui/settings/header.png",
		"res://assets/processed/ui/settings/slider_track.png",
		"res://assets/processed/ui/settings/slider_fill.png",
		"res://assets/processed/ui/settings/slider_thumb_normal.png",
		"res://assets/processed/ui/settings/mute_normal.png",
		"res://assets/processed/ui/settings/unmute_normal.png",
	]:
		_check(ResourceLoader.exists(path), "processed asset: %s" % path)
		_check(load(path) is Texture2D, "texture loads: %s" % path)


func _validate_button_states(menu: MainMenu) -> void:
	for button: MenuTextureButton in [menu.start_button, menu.settings_button]:
		_check(button.texture_normal != null, "button normal texture")
		_check(button.texture_hover != null and button.texture_hover != button.texture_normal, "button hover texture")
		_check(button.texture_pressed != null and button.texture_pressed != button.texture_normal, "button pressed texture")
		_check(button.texture_focused != null and button.texture_focused != button.texture_normal, "button focus texture")
		var stable_size: Vector2 = button.size
		for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
			button.set_preview_state(state)
			_check(button.size.is_equal_approx(stable_size), "state keeps logical size: %s" % state)
		button.restore_authored_states()


func _validate_audio_controls(settings: SettingsMenu) -> void:
	audio.restore_default_settings()
	settings._refresh_all()
	var master_before: float = audio.get_bus_volume_linear(&"Master")
	var alerts_before: float = audio.get_bus_volume_linear(&"Alerts")
	settings.shots_slider.value = 37.0
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Shots"), 0.37), "independent shots volume")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Master"), master_before), "shots preserve master volume")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Alerts"), alerts_before), "shots preserve alerts volume")
	_check(settings.get_displayed_percentage(&"Shots") == 37, "dynamic percentage")
	settings.engine_slider.value = 63.0
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Engine"), 0.63), "independent engine volume")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Master"), master_before), "engine preserves master volume")
	_check(settings.get_displayed_percentage(&"Engine") == 63, "dynamic engine percentage")
	var engine_before_mute: float = audio.get_bus_volume_linear(&"Engine")
	settings._on_mute_pressed(&"Engine")
	_check(settings.is_bus_muted(&"Engine"), "individual engine mute")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Engine"), engine_before_mute), "engine mute preserves volume")
	settings._on_mute_pressed(&"Engine")
	_check(not settings.is_bus_muted(&"Engine"), "individual engine unmute")
	var shots_before_mute: float = audio.get_bus_volume_linear(&"Shots")
	settings._on_mute_pressed(&"Shots")
	_check(settings.is_bus_muted(&"Shots"), "individual mute")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Shots"), shots_before_mute), "mute preserves volume")
	settings._on_mute_pressed(&"Shots")
	_check(not settings.is_bus_muted(&"Shots"), "individual unmute")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Shots"), shots_before_mute), "unmute restores previous volume")
	audio.set_bus_volume_linear(&"Shots", 0.41, false)
	audio.set_bus_muted(&"Alerts", true, false)
	_check(audio.save_settings() == OK, "settings persistence save")
	audio.set_bus_volume_linear(&"Shots", 0.12, false)
	audio.set_bus_volume_linear(&"Engine", 0.12, false)
	audio.set_bus_muted(&"Alerts", false, false)
	audio.load_settings()
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Shots"), 0.41), "settings persistence load")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Engine"), 0.63), "engine persistence load")
	_check(audio.is_bus_muted(&"Alerts"), "mute persistence")
	settings.restore_button.pressed.emit()
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Master"), 0.80), "restore master default")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Shots"), 0.70), "restore shots default")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Engine"), 0.45), "restore engine default")
	_check(is_equal_approx(audio.get_bus_volume_linear(&"Alerts"), 0.60), "restore alerts default")
	_check(not audio.is_bus_muted(&"Master") and not audio.is_bus_muted(&"Shots") and not audio.is_bus_muted(&"Engine") and not audio.is_bus_muted(&"Alerts"), "restore mute defaults")
	_check(settings.get_displayed_percentage(&"Master") == 80, "restore refreshes percentages")
	_check(settings.get_displayed_percentage(&"Engine") == 45, "restore refreshes engine percentage")


func _validate_responsive_layout(menu: MainMenu) -> void:
	for viewport_size: Vector2i in [
		Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
		Vector2i(1920, 1200), Vector2i(2560, 1440), Vector2i(4096, 2560),
	]:
		root.size = viewport_size
		await process_frame
		await process_frame
		var logical_size: Vector2 = GameDimensions.viewport_size(menu)
		var viewport_rect: Rect2 = Rect2(Vector2.ZERO, logical_size)
		_check(viewport_rect.encloses(menu.logo.get_global_rect()), "logo inside viewport: %s" % viewport_size)
		_check(viewport_rect.encloses(menu.buttons.get_global_rect()), "buttons inside viewport: %s" % viewport_size)
		menu.open_settings()
		await create_timer(0.20).timeout
		var panel_rect: Rect2 = _control_screen_rect(menu.settings_menu.panel)
		_check(
			viewport_rect.encloses(panel_rect),
			"settings inside viewport: physical=%s logical=%s panel=%s" % [viewport_size, logical_size, panel_rect]
		)
		menu.settings_menu.close()
		await create_timer(0.18).timeout
	root.size = Vector2i(1600, 900)
	await process_frame


func _control_screen_rect(control: Control) -> Rect2:
	var transform: Transform2D = control.get_global_transform_with_canvas()
	var corners: Array[Vector2] = [
		transform * Vector2.ZERO,
		transform * Vector2(control.size.x, 0.0),
		transform * control.size,
		transform * Vector2(0.0, control.size.y),
	]
	var rect: Rect2 = Rect2(corners[0], Vector2.ZERO)
	for corner: Vector2 in corners.slice(1):
		rect = rect.expand(corner)
	return rect


func _contains_gameplay_node(node: Node) -> bool:
	if node is GameManager or node is ProjectileManager or node is FuelManager or node is CheckpointManager:
		return true
	for child: Node in node.get_children():
		if _contains_gameplay_node(child):
			return true
	return false


func _count_game_instances() -> int:
	var count: int = 0
	for child: Node in root.get_children():
		if child is GameManager:
			count += 1
	return count


func _press_action(action_name: StringName) -> void:
	var pressed_event: InputEventAction = InputEventAction.new()
	pressed_event.action = action_name
	pressed_event.pressed = true
	Input.parse_input_event(pressed_event)
	await process_frame
	var released_event: InputEventAction = InputEventAction.new()
	released_event.action = action_name
	released_event.pressed = false
	Input.parse_input_event(released_event)
	await process_frame


func _count_nodes(node: Node) -> int:
	var count: int = 1
	for child: Node in node.get_children():
		count += _count_nodes(child)
	return count


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("MENU_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
