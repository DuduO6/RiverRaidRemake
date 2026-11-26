extends SceneTree

var failures: Array[String] = []
var test_save_path: String = "user://stage8_persistence_test.cfg"


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var absolute_path: String = ProjectSettings.globalize_path(test_save_path)
	var invalid_file: FileAccess = FileAccess.open(test_save_path, FileAccess.WRITE)
	invalid_file.store_string("not a valid config file {{{")
	invalid_file.close()
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	var high_score: HighScoreManager = main.get_node("HighScoreManager") as HighScoreManager
	high_score.save_path = test_save_path
	root.add_child(main)
	await process_frame
	await physics_frame
	_check(high_score.high_score == 0, "invalid high score fallback")
	_check(high_score.record_score(4321), "high score update")
	_check(high_score.save_high_score() == OK, "high score save")
	high_score.high_score = 0
	_check(high_score.load_high_score() == 4321, "high score reload")
	var difficulty: DifficultyManager = main.difficulty_manager
	var enemies: EnemyManager = main.enemy_manager
	difficulty.set_level(1)
	_check(enemies.maximum_active_enemies == 8 and is_equal_approx(enemies.enemy_speed_multiplier, 1.0), "level 1 values")
	difficulty.set_level(5)
	_check(enemies.maximum_active_enemies == 10 and is_equal_approx(enemies.minimum_spawn_interval, 1.2) and is_equal_approx(enemies.enemy_speed_multiplier, 1.2), "level 5 values")
	var enemy: Enemy = enemies.spawn_enemy_type(Enemy.Type.BOAT)
	_check(enemy != null, "difficulty enemy spawn")
	if enemy != null:
		var expected_speed: float = enemy.base_movement_speed * 1.2
		_check(is_equal_approx(enemy.movement_speed, expected_speed), "speed multiplier applied")
		difficulty.set_level(5)
		_check(is_equal_approx(enemy.movement_speed, expected_speed), "speed multiplier not accumulated")
	difficulty.set_level(10)
	_check(enemies.maximum_active_enemies == 12 and is_equal_approx(enemies.minimum_spawn_interval, 0.9) and is_equal_approx(enemies.maximum_spawn_interval, 2.0) and is_equal_approx(enemies.enemy_speed_multiplier, 1.5), "level 10 values")
	difficulty.set_level(1)
	main.checkpoint_manager.register_checkpoint(&"difficulty_checkpoint", 100.0)
	_check(difficulty.current_level == 2, "checkpoint advances difficulty")
	main.checkpoint_manager.restore_last_checkpoint()
	_check(difficulty.current_level == 2, "restore preserves difficulty")
	_check(not main.checkpoint_manager.register_checkpoint(&"difficulty_checkpoint", 100.0), "duplicate checkpoint blocked")
	_check(difficulty.current_level == 2, "duplicate does not advance")
	difficulty.progression_enabled = false
	main.checkpoint_manager.register_checkpoint(&"disabled_checkpoint", 200.0)
	_check(difficulty.current_level == 2, "difficulty progression can be disabled")
	var game_hud: Control = main.get_node("UI/GameHUD") as Control
	var game_over: Control = main.get_node("UI/GameOverScreen") as Control
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1920, 1200)]:
		root.size = size
		await process_frame
		await process_frame
		var viewport_rect: Rect2 = Rect2(Vector2.ZERO, GameDimensions.viewport_size(main))
		_check(viewport_rect.encloses(game_hud.get_global_rect()), "HUD inside viewport %s" % size)
		_check(game_over.get_rect().size.is_equal_approx(viewport_rect.size), "game over adaptive %s" % size)
	var window_controller: WindowController = main.get_node("WindowController") as WindowController
	var fullscreen_before: bool = window_controller.is_fullscreen_active()
	window_controller.toggle_fullscreen()
	_check(window_controller.is_fullscreen_active() != fullscreen_before, "fullscreen toggle")
	window_controller.toggle_fullscreen()
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(absolute_path)
	_finish("PERSISTENCE_DIFFICULTY_UI_SUBSTEP_OK")


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func _finish(marker: String) -> void:
	if failures.is_empty():
		print(marker)
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
