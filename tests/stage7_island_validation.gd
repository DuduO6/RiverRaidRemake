extends SceneTree

var failures: Array[String] = []

func _init() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	var manager: IslandManager = main.get_node("Islands") as IslandManager
	var player: Player = main.get_node("Player") as Player
	var projectiles: ProjectileManager = main.get_node("Projectiles") as ProjectileManager
	main._world_scrolling = false
	manager.set_simulation_enabled(false)
	manager.minimum_island_width = 140.0
	manager.maximum_island_width = 140.0
	manager.minimum_island_length = 350.0
	manager.maximum_island_length = 350.0
	var island: Island = manager.spawn_island()
	_check(island != null, "island generation")
	if island != null:
		_check(island.land.polygon == island.collision_polygon.polygon, "shared visual/collision geometry")
		var river: RiverGenerator = main.get_node("World") as RiverGenerator
		for index: int in range(9):
			var y: float = island.global_position.y + lerpf(-island.actual_length * 0.5, island.actual_length * 0.5, float(index) / 8.0)
			var bounds: Vector2 = river.get_river_bounds_at_y(y)
			_check(island.global_position.x - island.actual_width * 0.5 >= bounds.x, "island left containment")
			_check(island.global_position.x + island.actual_width * 0.5 <= bounds.y, "island right containment")
		var intervals: Array[Vector2] = river.get_navigable_x_intervals(island.global_position.y, Vector2.ZERO)
		_check(intervals.size() == 2, "two navigable passages")
		if intervals.size() == 2:
			_check(intervals[0].y - intervals[0].x >= 199.0, "left passage width")
			_check(intervals[1].y - intervals[1].x >= 199.0, "right passage width")
		var station_manager: FuelManager = main.get_node("FuelStations") as FuelManager
		var station: FuelStation = station_manager.spawn_station()
		if station != null:
			_check(not station.get_occupancy_rect().intersects(island.get_occupancy_rect()), "fuel avoids island")
		island.global_position = Vector2(player.global_position.x, player.global_position.y - 260.0)
		_check(projectiles.try_shoot(), "projectile launched toward island")
		for index: int in range(45):
			await physics_frame
			if projectiles.active_projectile_count == 0: break
		_check(projectiles.active_projectile_count == 0 and is_instance_valid(island), "island blocks projectile like bank")
		island.global_position = player.global_position
		player.set_collision_enabled(true)
		await physics_frame
		await physics_frame
		_check(player.current_state == Player.State.DESTROYED, "island destroys player")
	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("ISLAND_SUBSTEP_OK")
		quit(0)
	else:
		for failure: String in failures: push_error(failure)
		quit(1)

func _check(condition: bool, label: String) -> void:
	if not condition: failures.append(label)
