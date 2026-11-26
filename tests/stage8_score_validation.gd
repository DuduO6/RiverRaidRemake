extends SceneTree

var failures: Array[String] = []


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	var score: ScoreManager = main.get_node("ScoreManager") as ScoreManager
	var enemies: EnemyManager = main.get_node("Enemies") as EnemyManager
	var fuel: FuelManager = main.get_node("FuelStations") as FuelManager
	var bridges: BridgeManager = main.get_node("Bridges") as BridgeManager
	var expected_score: int = 0
	for data: Array in [
		[Enemy.Type.BOAT, 30],
		[Enemy.Type.HELICOPTER, 60],
		[Enemy.Type.PLANE, 100],
	]:
		var enemy: Enemy = enemies.spawn_enemy_type(data[0] as Enemy.Type)
		_check(enemy != null, "enemy spawn %s" % data[0])
		if enemy != null:
			var event_id: StringName = enemy.event_id
			enemy.take_damage(enemy.maximum_health)
			expected_score += int(data[1])
			_check(score.current_score == expected_score, "enemy score %s" % data[0])
			_check(not score.award_event(event_id, int(data[1])), "enemy duplicate blocked")
	var station: FuelStation = fuel.spawn_station()
	_check(station != null, "fuel station spawn")
	if station != null:
		var station_id: StringName = station.event_id
		station.take_damage(station.maximum_health)
		expected_score += 80
		_check(score.current_score == expected_score, "fuel score")
		_check(not score.award_event(station_id, 80), "fuel duplicate blocked")
	var bridge: Bridge = bridges.spawn_bridge()
	_check(bridge != null, "bridge spawn")
	if bridge != null:
		var bridge_id: StringName = bridge.event_id
		bridge.take_damage(bridge.maximum_health)
		expected_score += 500
		_check(score.current_score == expected_score, "bridge score")
		_check(not score.award_event(bridge_id, 500), "bridge duplicate blocked")
	var discarded: Enemy = enemies.spawn_enemy_type(Enemy.Type.BOAT)
	if discarded != null:
		discarded.remove_from_play()
		await process_frame
	_check(score.current_score == expected_score, "discard gives no score")
	var score_before_restore: int = score.current_score
	main.checkpoint_manager.restore_last_checkpoint()
	_check(score.current_score == score_before_restore, "checkpoint preserves score")
	main.queue_free()
	await process_frame
	_finish("SCORE_SUBSTEP_OK")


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
