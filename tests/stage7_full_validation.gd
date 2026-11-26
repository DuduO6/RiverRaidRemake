extends SceneTree

var failures: Array[String] = []

func _init() -> void:
	root.size = Vector2i(1600, 900)
	var scene: PackedScene = load("res://scenes/main.tscn")
	var main: Node = scene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	var player: Player = main.get_node("Player") as Player
	var river: RiverGenerator = main.get_node("World") as RiverGenerator
	var speed: SpeedController = main.get_node("SpeedController") as SpeedController
	var bridges: BridgeManager = main.get_node("Bridges") as BridgeManager
	var islands: IslandManager = main.get_node("Islands") as IslandManager
	var enemies: EnemyManager = main.get_node("Enemies") as EnemyManager
	var fuel: FuelManager = main.get_node("FuelStations") as FuelManager
	var projectiles: ProjectileManager = main.get_node("Projectiles") as ProjectileManager
	_check(player.current_state == Player.State.ALIVE, "initial player state")
	_check(river.is_body_safe_at(player.global_position.x, player.global_position.y, player.get_collision_half_size(), player.respawn_clearance), "initial safe position")
	_check(speed.minimum_speed == 110.0 and speed.maximum_speed == 420.0, "previous speed settings")
	_check(projectiles.projectile_speed == 900.0 and projectiles.maximum_projectiles == 6, "previous projectile settings")
	var initial_segment_count: int = river.active_segment_count
	# Run ten simulated minutes at maximum speed, periodically flushing queued nodes.
	main.set_physics_process(false)
	player.set_collision_enabled(false)
	speed.current_speed = speed.maximum_speed
	for system: Node in [bridges, islands, enemies, fuel]:
		system.set_physics_process(false)
	var delta: float = 1.0 / 20.0
	for step: int in range(12000):
		river.advance(speed.current_speed, delta)
		bridges._physics_process(delta)
		islands._physics_process(delta)
		enemies._physics_process(delta)
		fuel._physics_process(delta)
		if step % 500 == 0:
			await process_frame
			_check(river.active_segment_count == initial_segment_count, "bounded river segments")
			_check(bridges.active_bridge_count <= bridges.maximum_active_bridges, "bounded bridges")
			_check(islands.active_island_count <= islands.maximum_active_islands, "bounded islands")
			_check(enemies.active_enemy_count <= enemies.maximum_active_enemies, "bounded enemies")
			_check(fuel.active_station_count <= fuel.maximum_active_stations, "bounded fuel stations")
	for island: Island in islands._active_islands:
		var intervals: Array[Vector2] = river.get_navigable_x_intervals(island.global_position.y, Vector2.ZERO)
		_check(intervals.size() == 2, "active island keeps two passages")
	for station: FuelStation in fuel.get_active_stations():
		for island: Island in islands._active_islands:
			_check(not station.get_occupancy_rect().intersects(island.get_occupancy_rect()), "station/island separation")
	# Verify adaptive reconstruction over the requested aspect-ratio variants.
	for test_size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1920, 1200)]:
		root.size = test_size
		await process_frame
		await process_frame
		_check(river.active_segment_count > 0 and river.active_segment_count < 32, "resize segment bound %s" % test_size)
		var viewport_size: Vector2 = GameDimensions.viewport_size(main)
		var bounds: Vector2 = river.get_river_bounds_at_y(viewport_size.y * 0.5)
		_check(bounds.x >= 0.0 and bounds.y <= viewport_size.x and bounds.x < bounds.y, "resize river bounds %s" % test_size)
	main.queue_free()
	await process_frame
	if failures.is_empty():
		print("STAGE_SEVEN_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures: push_error(failure)
		quit(1)

func _check(condition: bool, label: String) -> void:
	if not condition and not failures.has(label):
		failures.append(label)
