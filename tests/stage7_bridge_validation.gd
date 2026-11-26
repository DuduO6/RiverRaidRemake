extends SceneTree

var failures: Array[String] = []

func _init() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	var manager: BridgeManager = main.get_node("Bridges") as BridgeManager
	var player: Player = main.get_node("Player") as Player
	var river: RiverGenerator = main.get_node("World") as RiverGenerator
	var projectiles: ProjectileManager = main.get_node("Projectiles") as ProjectileManager
	main._world_scrolling = false
	manager.set_simulation_enabled(false)
	var bridge: Bridge = manager.spawn_bridge()
	_check(bridge != null, "bridge generation")
	if bridge != null:
		bridge.global_position.y = player.global_position.y - 260.0
		var bounds: Vector2 = river.get_river_bounds_at_y(bridge.global_position.y)
		bridge.configure(bounds, bridge.event_id, bridge.route_distance, GameDimensions.width_scale(GameDimensions.viewport_size(main)))
		_check(bridge.bridge_width >= bounds.y - bounds.x, "bridge spans river")
		var id_before: StringName = bridge.event_id
		_check(projectiles.try_shoot(), "projectile launched")
		for index: int in range(45):
			await physics_frame
			if bridge.is_destroyed: break
		_check(bridge.is_destroyed and not bridge.monitoring, "destruction opens passage")
		_check(bridge.event_id == id_before and manager.total_destroyed == 1, "stable unique event")
		_check(not bridge.take_damage(1) and manager.total_destroyed == 1, "no duplicate destruction")
		manager.clear_all_bridges()
		await process_frame
		var collision_bridge: Bridge = manager.spawn_bridge()
		_check(collision_bridge != null, "collision bridge generation")
		if collision_bridge != null:
			collision_bridge.global_position.y = player.global_position.y
			bounds = river.get_river_bounds_at_y(player.global_position.y)
			collision_bridge.configure(bounds, collision_bridge.event_id, collision_bridge.route_distance, GameDimensions.width_scale(GameDimensions.viewport_size(main)))
			player.global_position.x = collision_bridge.global_position.x
			player.set_collision_enabled(true)
			await physics_frame
			await physics_frame
			_check(player.current_state == Player.State.DESTROYED, "intact bridge destroys player")
	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("BRIDGE_SUBSTEP_OK")
		quit(0)
	else:
		for failure: String in failures: push_error(failure)
		quit(1)

func _check(condition: bool, label: String) -> void:
	if not condition: failures.append(label)
