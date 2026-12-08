extends SceneTree

## Validates the modular bridge artwork without weakening its established rules.

const BRIDGE_SCENE: PackedScene = preload("res://scenes/bridge.tscn")

var failures: Array[String] = []


func _init() -> void:
	root.size = Vector2i(1600, 900)
	_validate_processed_assets()
	await _validate_modular_geometry()
	await _validate_gameplay_integration()
	_finish()


func _validate_processed_assets() -> void:
	var expected_sizes: Dictionary = {
		"res://assets/processed/bridge/bridge_left_intact.png": Vector2(62.0, 112.0),
		"res://assets/processed/bridge/bridge_center_intact.png": Vector2(27.0, 112.0),
		"res://assets/processed/bridge/bridge_right_intact.png": Vector2(62.0, 112.0),
		"res://assets/processed/bridge/bridge_left_destroyed.png": Vector2(73.0, 112.0),
		"res://assets/processed/bridge/bridge_right_destroyed.png": Vector2(73.0, 112.0),
		"res://assets/processed/bridge/bridge_state_intact.png": Vector2(152.0, 112.0),
		"res://assets/processed/bridge/bridge_state_cracked.png": Vector2(152.0, 112.0),
		"res://assets/processed/bridge/bridge_state_partial.png": Vector2(152.0, 112.0),
		"res://assets/processed/bridge/bridge_state_destroyed.png": Vector2(152.0, 112.0),
	}
	for path: String in expected_sizes:
		var texture: Texture2D = load(path) as Texture2D
		_check(texture != null, "processed texture loads: %s" % path)
		if texture != null:
			_check(texture.get_size() == expected_sizes[path], "processed dimensions: %s" % path)


func _validate_modular_geometry() -> void:
	var bridge: Bridge = BRIDGE_SCENE.instantiate() as Bridge
	root.add_child(bridge)
	await process_frame
	var initial_node_count: int = _count_nodes(bridge)
	bridge.global_position.y = 450.0
	bridge.configure(Vector2(500.0, 1100.0), &"modular_test", 100.0, 1.0)
	var narrow_modules: int = bridge.center_module_count
	_check(is_equal_approx(bridge.bridge_width, 680.0), "narrow physical width remains river plus overlap")
	_check(is_equal_approx(bridge.get_collision_half_size().y * 2.0, 74.0), "collision follows visible bridge deck")
	_check(bridge.maximum_health == 1 and bridge.future_score_value == 500, "health and score rules unchanged")
	_check(narrow_modules == 21, "narrow bridge uses integer center modules")
	_validate_visual_connections(bridge, Vector2(500.0, 1100.0), "narrow")

	bridge.configure(Vector2(150.0, 1450.0), &"modular_test", 100.0, 1.0)
	_check(is_equal_approx(bridge.bridge_width, 1380.0), "wide physical width remains river plus overlap")
	_check(bridge.center_module_count > narrow_modules, "wide bridge adds modules")
	_check(bridge.intact_left_end.scale == Vector2.ONE and bridge.intact_right_end.scale == Vector2.ONE, "end modules are not stretched")
	_validate_visual_connections(bridge, Vector2(150.0, 1450.0), "wide")

	for index: int in range(80):
		var river_width: float = lerpf(600.0, 1300.0, float(index % 17) / 16.0)
		var center_x: float = 800.0 + sin(float(index)) * 90.0
		bridge.configure(
			Vector2(center_x - river_width * 0.5, center_x + river_width * 0.5),
			&"modular_test",
			100.0,
			1.0
		)
		_check(_count_nodes(bridge) == initial_node_count, "reconfiguration keeps a bounded node count")
	_check(bridge.get_visual_state_name() == &"intact", "initial bridge state is intact")
	bridge.queue_free()
	await process_frame


func _validate_visual_connections(bridge: Bridge, river_bounds: Vector2, label: String) -> void:
	var center_polygon: PackedVector2Array = bridge.intact_center.polygon
	var center_uv: PackedVector2Array = bridge.intact_center.uv
	var left_size: Vector2 = bridge.intact_left_end.texture.get_size()
	var right_size: Vector2 = bridge.intact_right_end.texture.get_size()
	var center_size: Vector2 = bridge.intact_center.texture.get_size()
	var left_join: float = bridge.intact_left_end.position.x + left_size.x * 0.5
	var right_join: float = bridge.intact_right_end.position.x - right_size.x * 0.5
	_check(is_equal_approx(left_join, center_polygon[0].x), "%s left module join" % label)
	_check(is_equal_approx(right_join, center_polygon[1].x), "%s right module join" % label)
	_check(is_equal_approx(center_uv[1].x, center_size.x * bridge.center_module_count), "%s center repeats whole modules" % label)
	_check(absf(bridge.visual_bridge_width - bridge.bridge_width) <= center_size.x * 0.5 + 0.01, "%s visual/physics alignment tolerance" % label)
	var visual_rect: Rect2 = bridge.get_visual_rect()
	_check(visual_rect.position.x < river_bounds.x, "%s overlaps left grass" % label)
	_check(visual_rect.end.x > river_bounds.y, "%s overlaps right grass" % label)


func _validate_gameplay_integration() -> void:
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	main.respawn_delay = 10.0
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	var manager: BridgeManager = main.bridge_manager
	var river: RiverGenerator = main.river_generator
	var player: Player = main.player
	var projectiles: ProjectileManager = main.projectile_manager
	var score: ScoreManager = main.score_manager
	var checkpoints: CheckpointManager = main.checkpoint_manager
	player.set_collision_enabled(false)
	await physics_frame

	var bridge: Bridge = manager.spawn_bridge()
	_check(bridge != null, "procedural bridge spawn")
	if bridge == null:
		main.queue_free()
		await process_frame
		return
	bridge.global_position.y = player.global_position.y - 260.0
	var bounds: Vector2 = river.get_river_bounds_at_y(bridge.global_position.y)
	bridge.configure(bounds, bridge.event_id, bridge.route_distance, GameDimensions.width_scale(GameDimensions.viewport_size(main)))
	var stable_id: StringName = bridge.event_id
	_check(projectiles.try_shoot(), "projectile launched at bridge")
	for frame: int in range(60):
		await physics_frame
		if bridge.is_destroyed:
			break
	_check(bridge.is_destroyed, "projectile destroys bridge")
	_check(not bridge.monitoring and bridge.collision_shape.disabled, "collision disabled immediately after destruction")
	_check(not bridge.intact_visual.visible and bridge.destroyed_visual.visible, "destroyed visual replaces intact span")
	_check(bridge.explosion_effect.is_playing(), "shared explosion starts on impact")
	_check(bridge.get_visual_state_name() == &"destroyed" and bridge.get_open_passage_width() > 0.0, "destroyed state leaves an open center")
	_check(manager.total_destroyed == 1 and score.current_score == 500, "destruction awards exactly 500 points")
	_check(bridge.event_id == stable_id, "destruction preserves stable event id")
	_check(not bridge.take_damage(1) and manager.total_destroyed == 1 and score.current_score == 500, "duplicate destruction is rejected")

	for test_size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1920, 1200)]:
		root.size = test_size
		await process_frame
		await physics_frame
		await process_frame
		_check(bridge.is_destroyed and bridge.collision_shape.disabled, "destroyed state survives resize %s" % test_size)
		_check(bridge.center_module_count > 0 and bridge.get_open_passage_width() > 0.0, "modular span survives resize %s" % test_size)

	player.global_position = bridge.global_position
	player.set_collision_enabled(true)
	await physics_frame
	await physics_frame
	_check(player.current_state == Player.State.ALIVE, "player passes through destroyed bridge")

	manager.set_simulation_enabled(true)
	bridge.global_position.y = player.global_position.y + bridge.get_collision_half_size().y + 2.0
	manager._physics_process(0.0)
	_check(checkpoints.checkpoints_reached == 1 and checkpoints.current_checkpoint_id == stable_id, "destroyed crossing creates stable checkpoint")
	_check(score.current_score == 500, "checkpoint does not duplicate bridge score")
	manager.set_simulation_enabled(false)
	checkpoints.restore_last_checkpoint()
	await process_frame
	_check(manager.active_bridge_count == 0, "checkpoint restore removes transient bridge")
	_check(score.current_score == 500, "checkpoint restore preserves score")

	var collision_bridge: Bridge = manager.spawn_bridge()
	_check(collision_bridge != null, "intact collision bridge spawn")
	if collision_bridge != null:
		collision_bridge.global_position.y = player.global_position.y
		bounds = river.get_river_bounds_at_y(player.global_position.y)
		collision_bridge.configure(bounds, collision_bridge.event_id, collision_bridge.route_distance, GameDimensions.width_scale(GameDimensions.viewport_size(main)))
		player.global_position.x = collision_bridge.global_position.x
		player.set_collision_enabled(true)
		await physics_frame
		await physics_frame
		_check(player.current_state == Player.State.DESTROYED, "intact bridge still destroys player")

	_check(manager.first_bridge_distance == 6000.0, "bridge first distance unchanged")
	_check(manager.minimum_bridge_interval == 8000.0 and manager.maximum_bridge_interval == 12000.0, "bridge frequency unchanged")
	_check(manager.active_bridge_count <= manager.maximum_active_bridges, "active bridge count remains bounded")
	main.queue_free()
	await process_frame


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
		print("VISUAL_STAGE_FOUR_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
