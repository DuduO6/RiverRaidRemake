extends SceneTree

var failures: Array[String] = []
var test_save_path: String = "user://stage8_life_test.cfg"


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	main.respawn_delay = 0.0
	(main.get_node("HighScoreManager") as HighScoreManager).save_path = test_save_path
	root.add_child(main)
	await process_frame
	await physics_frame
	var player: Player = main.player
	var lives: LifeManager = main.life_manager
	var score: ScoreManager = main.score_manager
	_check(lives.remaining_lives == 3, "initial lives")
	player.destroy()
	player.destroy()
	for index: int in range(8):
		await process_frame
		await physics_frame
	_check(lives.remaining_lives == 2, "single life per destruction")
	_check(player.current_state == Player.State.ALIVE, "respawn with lives")
	score.award_event(&"milestone_1", 10000)
	_check(lives.remaining_lives == 3, "first extra life")
	score.award_event(&"milestone_many", 30000)
	_check(lives.remaining_lives == 5, "multiple milestones and maximum")
	_check(lives.get_next_extra_life_milestone() == 50000, "milestones processed once")
	score.award_event(&"milestone_at_cap", 10000)
	_check(lives.remaining_lives == 5, "no stored life above cap")
	main.start_new_game()
	_check(lives.remaining_lives == 3 and score.current_score == 0, "new game resets rules")
	score.award_event(&"final_score", 1234)
	for loss: int in range(3):
		player.destroy()
		if loss < 2:
			for index: int in range(8):
				await process_frame
				await physics_frame
	_check(main.game_state == GameManager.GameState.GAME_OVER, "game over on last life")
	_check(lives.remaining_lives == 0, "zero lives")
	_check(player.current_state == Player.State.DESTROYED, "no respawn after game over")
	_check(not main._world_scrolling and not main.projectile_manager.input_enabled, "gameplay stopped")
	_check(main.get_node("UI/GameOverScreen").visible, "game over screen visible")
	_check(score.current_score == 1234, "final score preserved")
	for index: int in range(6):
		await process_frame
		await physics_frame
	_check(player.current_state == Player.State.DESTROYED, "still no delayed respawn")
	var node_count_before: int = _count_nodes(main)
	for restart: int in range(12):
		main.start_new_game()
		await process_frame
	var node_count_after: int = _count_nodes(main)
	_check(node_count_after <= node_count_before + 2, "bounded nodes after restarts")
	_check(main.game_state == GameManager.GameState.RUNNING, "running after restart")
	_check(lives.remaining_lives == 3 and score.current_score == 0, "restart values")
	_check(main.checkpoint_manager.current_checkpoint_id == &"START", "initial checkpoint restored")
	_check(main.difficulty_manager.current_level == 1, "difficulty reset")
	_check(is_equal_approx(main.fuel_controller.current_fuel, 100.0), "fuel reset")
	_check(is_equal_approx(main.speed_controller.current_speed, main.speed_controller.normal_speed), "speed reset")
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_save_path))
	_finish("LIFE_GAME_OVER_SUBSTEP_OK")


func _count_nodes(node: Node) -> int:
	var count: int = 1
	for child: Node in node.get_children():
		count += _count_nodes(child)
	return count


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
