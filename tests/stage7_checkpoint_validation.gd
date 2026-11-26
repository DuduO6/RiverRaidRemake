extends SceneTree

var failures: Array[String] = []

func _init() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = scene.instantiate()
	main.respawn_delay = 0.0
	root.add_child(main)
	var player: Player = main.get_node("Player") as Player
	(player.get_node("CollisionShape2D") as CollisionShape2D).disabled = true
	main.get_node("Enemies").set_simulation_enabled(false)
	main.get_node("FuelStations").set_simulation_enabled(false)
	main.get_node("Islands").set_simulation_enabled(false)
	await process_frame
	await physics_frame
	var bridges: BridgeManager = main.get_node("Bridges") as BridgeManager
	var checkpoints: CheckpointManager = main.get_node("CheckpointManager") as CheckpointManager
	var river: RiverGenerator = main.get_node("World") as RiverGenerator
	var bridge: Bridge = bridges.spawn_bridge()
	_check(bridge != null, "bridge available for checkpoint")
	if bridge != null:
		bridge.take_damage(1)
		await physics_frame
		_check(checkpoints.checkpoints_reached == 0, "destruction alone does not register")
		bridge.global_position.y = player.global_position.y + bridge.get_collision_half_size().y + 2.0
		await physics_frame
		_check(checkpoints.checkpoints_reached == 1, "crossing registers checkpoint")
		_check(checkpoints.current_checkpoint_id == bridge.event_id, "checkpoint stable id")
		_check(not checkpoints.register_checkpoint(bridge.event_id, 999.0), "checkpoint registers once")
	var snapshot_bounds: Vector2 = river.get_river_bounds_at_y(player.global_position.y)
	river.advance(300.0, 2.0)
	main._world_scrolling = false
	checkpoints.restore_last_checkpoint()
	var restored_bounds: Vector2 = river.get_river_bounds_at_y(player.global_position.y)
	_check(snapshot_bounds.is_equal_approx(restored_bounds), "deterministic river restore")
	main._world_scrolling = true
	main.get_node("FuelController").current_fuel = 1.0
	main.get_node("SpeedController").current_speed = 420.0
	player.destroy(Player.DestructionCause.FUEL_DEPLETION)
	for index: int in range(8):
		await process_frame
		await physics_frame
	_check(player.current_state == Player.State.ALIVE, "player respawns alive")
	_check(main.get_node("FuelController").current_fuel >= 99.0, "fuel restored")
	_check(is_equal_approx(main.get_node("SpeedController").current_speed, main.get_node("SpeedController").normal_speed), "normal speed restored")
	_check(river.is_body_safe_at(player.global_position.x, player.global_position.y, player.get_collision_half_size(), player.respawn_clearance), "safe checkpoint respawn")
	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("CHECKPOINT_SUBSTEP_OK")
		quit(0)
	else:
		for failure: String in failures: push_error(failure)
		quit(1)

func _check(condition: bool, label: String) -> void:
	if not condition: failures.append(label)
