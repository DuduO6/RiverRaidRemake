extends SceneTree

## Reproducible validation for the military arcade HUD and Game Over interface.

const TEST_SAVE_PATH := "user://ui_visual_validation.cfg"

var failures: Array[String] = []


func _init() -> void:
	root.size = Vector2i(1600, 900)
	_validate_resources()
	_validate_fonts()
	var absolute_save_path: String = ProjectSettings.globalize_path(TEST_SAVE_PATH)
	DirAccess.remove_absolute(absolute_save_path)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	(main.get_node("HighScoreManager") as HighScoreManager).save_path = TEST_SAVE_PATH
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	await _validate_live_interface(main)
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(absolute_save_path)
	_finish()


func _validate_resources() -> void:
	var paths: Array[String] = [
		"res://themes/military_arcade_theme.tres",
		"res://assets/processed/ui/panels/generic_panel.png",
		"res://assets/processed/ui/panels/game_over_panel.png",
		"res://assets/processed/ui/buttons/button_normal.png",
		"res://assets/processed/ui/buttons/button_hover.png",
		"res://assets/processed/ui/buttons/button_pressed.png",
		"res://assets/processed/ui/icons/fuel.png",
		"res://assets/processed/ui/icons/plane.png",
		"res://assets/processed/ui/icons/level_badge_empty.png",
		"res://assets/processed/ui/bars/fuel_frame.png",
		"res://assets/processed/ui/bars/fuel_fill.png",
		"res://assets/processed/ui/banners/checkpoint.png",
		"res://assets/processed/ui/banners/extra_life.png",
		"res://assets/processed/ui/banners/new_record.png",
		"res://assets/processed/ui/banners/pause.png",
	]
	for path: String in paths:
		_check(ResourceLoader.exists(path) and load(path) != null, "resource loads: %s" % path)


func _validate_fonts() -> void:
	var font_paths: Array[String] = [
		"res://assets/fonts/PressStart2P-Regular.ttf",
		"res://assets/fonts/VT323-Regular.ttf",
	]
	var portuguese: String = "ÁÀÃÂÉÊÍÓÔÕÚÇáàãâéêíóôõúç"
	for path: String in font_paths:
		var font: Font = load(path) as Font
		_check(font != null, "font loads: %s" % path)
		if font != null:
			for index: int in range(portuguese.length()):
				_check(font.has_char(portuguese.unicode_at(index)), "Portuguese glyph in %s" % path)


func _validate_live_interface(main: GameManager) -> void:
	var debug: DebugHUD = main.debug_hud
	var game_hud: GameHUD = main.get_node("UI/GameHUD") as GameHUD
	var fuel_hud: FuelHUD = main.get_node("UI/GameHUD/HUDRow/FuelHUD") as FuelHUD
	var messages: CheckpointMessage = main.get_node("UI/CheckpointMessage") as CheckpointMessage
	var game_over: GameOverScreen = main.get_node("UI/GameOverScreen") as GameOverScreen
	var score: ScoreManager = main.score_manager
	var high_score: HighScoreManager = main.high_score_manager
	var lives: LifeManager = main.life_manager
	var difficulty: DifficultyManager = main.difficulty_manager
	var fuel: FuelController = main.fuel_controller
	var ui: CanvasLayer = main.get_node("UI") as CanvasLayer
	var initial_node_count: int = _count_nodes(ui)

	_check(not debug.visible and not debug.debug_visible, "DebugHUD hidden by default")
	var debug_keys: Array[InputEvent] = InputMap.action_get_events(&"toggle_debug")
	_check(not debug_keys.is_empty() and (debug_keys[0] as InputEventKey).keycode == KEY_F3, "F3 mapped to debug toggle")
	var debug_event := InputEventAction.new()
	debug_event.action = &"toggle_debug"
	debug_event.pressed = true
	debug._unhandled_input(debug_event)
	_check(debug.visible == OS.is_debug_build(), "F3 development toggle")
	debug.set_debug_visible(false)

	_check(score.award_event(&"ui_score", 800), "test score event accepted")
	_check(game_hud.score_label.text == "0000800", "dynamic seven-digit score")
	_check(game_hud.high_score_label.text == "0000800" and high_score.high_score == 800, "dynamic high score")
	_check(lives.lose_life(), "life decrement")
	_check(game_hud.lives_label.text == "2", "dynamic lives")
	difficulty.set_level(4)
	_check(game_hud.level_label.text == "04", "dynamic level")

	fuel.set_fuel(80.0)
	_check(fuel_hud.get_fuel_color_state() == &"normal" and fuel_hud.percentage_label.text == "80%", "normal fuel presentation")
	fuel.set_fuel(20.0)
	_check(fuel_hud.get_fuel_color_state() == &"low" and fuel_hud.percentage_label.text == "20%", "low fuel presentation")
	fuel.set_fuel(5.0)
	_check(fuel_hud.get_fuel_color_state() == &"critical" and fuel_hud.percentage_label.text == "5%", "critical fuel presentation")
	var refuel_source := Node.new()
	main.add_child(refuel_source)
	fuel.set_simulation_enabled(true)
	fuel.begin_refueling(refuel_source)
	_check(fuel_hud.refueling_label.visible, "refueling indication")
	fuel.end_refueling(refuel_source)
	_check(not fuel_hud.refueling_label.visible, "refueling indication clears")
	refuel_source.queue_free()

	messages.display_duration = 0.05
	messages._on_new_game_started()
	_check(main.checkpoint_manager.register_checkpoint(&"ui_checkpoint", 100.0), "valid checkpoint registration")
	await process_frame
	_check(messages.get_current_notification() == &"checkpoint" and messages.visible, "checkpoint banner")
	var queue_before_duplicate: int = messages.get_queued_notification_count()
	messages._on_checkpoint_reached(&"ui_checkpoint")
	_check(messages.get_queued_notification_count() == queue_before_duplicate, "checkpoint banner not duplicated")
	await create_timer(0.55).timeout

	messages._on_extra_life_awarded(3, 10000)
	await process_frame
	_check(messages.get_current_notification() == &"extra_life", "extra-life banner")
	await create_timer(0.55).timeout

	messages._on_new_game_started()
	var record_threshold: int = high_score.high_score
	_check(score.award_event(&"ui_new_record", record_threshold + 50), "new-record score event")
	await process_frame
	_check(messages.get_current_notification() == &"new_record", "new-record banner")
	var queue_before_record_duplicate: int = messages.get_queued_notification_count()
	messages._on_score_changed(score.current_score + 100, 100)
	_check(messages.get_queued_notification_count() == queue_before_record_duplicate, "new-record banner appears once")
	await create_timer(0.55).timeout

	game_over._on_game_over_started(1234, 5678, 3, 13808.0)
	_check(game_over.visible, "Game Over visible")
	_check(game_over.final_score_label.text.contains("0001234"), "Game Over final score dynamic")
	_check(game_over.high_score_label.text.contains("0005678"), "Game Over record dynamic")
	_check(game_over.checkpoints_label.text.contains("3"), "Game Over checkpoints dynamic")
	_check(game_over.distance_label.text.contains("13808"), "Game Over distance dynamic")
	_check(game_over.restart_button.has_focus(), "restart button gets initial focus")
	_check(game_over.restart_button.focus_neighbor_right == NodePath("../Quit"), "keyboard focus navigation configured")
	game_over.restart_button.pressed.emit()
	await process_frame
	_check(not game_over.visible and main.game_state == GameManager.GameState.RUNNING, "restart button starts a new game")

	game_over._on_game_over_started(1, 2, 0, 3.0)
	var accept_event := InputEventAction.new()
	accept_event.action = &"ui_accept"
	accept_event.pressed = true
	game_over._unhandled_input(accept_event)
	await process_frame
	_check(not game_over.visible and main.game_state == GameManager.GameState.RUNNING, "Enter starts a new game")

	game_over.show()
	for test_size: Vector2i in [
		Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080),
		Vector2i(1920, 1200), Vector2i(2560, 1440), Vector2i(4096, 2560),
		Vector2i(2560, 1080), Vector2i(1200, 1000),
	]:
		root.size = test_size
		await process_frame
		await process_frame
		var viewport_rect := Rect2(Vector2.ZERO, GameDimensions.viewport_size(main))
		_check(viewport_rect.encloses(game_hud.get_global_rect()), "main HUD inside viewport %s" % test_size)
		_check(viewport_rect.encloses(fuel_hud.get_global_rect()), "fuel HUD inside viewport %s" % test_size)
		_check(game_over.get_rect().size.is_equal_approx(viewport_rect.size), "Game Over overlay adaptive %s" % test_size)
		var player_rect := Rect2(main.player.global_position - main.player.get_collision_half_size(), main.player.get_collision_half_size() * 2.0)
		_check(not fuel_hud.get_global_rect().intersects(player_rect), "fuel HUD avoids player %s" % test_size)
	game_over.hide()

	for index: int in range(30):
		fuel.set_fuel(float(index % 10) * 10.0)
		game_hud._refresh_all()
	_check(_count_nodes(ui) == initial_node_count, "UI node count remains bounded")
	_check(main.projectile_manager.projectile_speed == 900.0 and main.player.lateral_speed == 700.0, "gameplay settings preserved")
	_check(is_equal_approx(fuel.maximum_fuel, 100.0) and is_equal_approx(fuel.refueling_rate, 60.0), "fuel rules preserved")


func _count_nodes(node: Node) -> int:
	var total: int = 1
	for child: Node in node.get_children():
		total += _count_nodes(child)
	return total


func _check(condition: bool, label: String) -> void:
	if not condition and not failures.has(label):
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("UI_VISUAL_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
