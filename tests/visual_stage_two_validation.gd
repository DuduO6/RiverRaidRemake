extends SceneTree

var failures: Array[String] = []
var test_score_path: String = "user://visual_stage_two_score.cfg"


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	main.respawn_delay = 0.0
	(main.get_node("HighScoreManager") as HighScoreManager).save_path = test_score_path
	root.add_child(main)
	await process_frame
	await physics_frame
	main._world_scrolling = false
	main.enemy_manager.set_simulation_enabled(false)
	main.fuel_manager.set_simulation_enabled(false)
	main.bridge_manager.set_simulation_enabled(false)
	main.island_manager.set_simulation_enabled(false)
	var boat: Boat = main.enemy_manager.spawn_enemy_type(Enemy.Type.BOAT) as Boat
	var helicopter: Helicopter = main.enemy_manager.spawn_enemy_type(Enemy.Type.HELICOPTER) as Helicopter
	var plane: EnemyPlane = main.enemy_manager.spawn_enemy_type(Enemy.Type.PLANE) as EnemyPlane
	var station: FuelStation = main.fuel_manager.spawn_station()
	_check(boat != null and helicopter != null and plane != null and station != null, "all visual entities spawn")
	if boat == null or helicopter == null or plane == null or station == null:
		_finish()
		return
	_validate_boat_resources(boat)
	_validate_helicopter_resources(helicopter)
	_validate_plane_resources(plane)
	_validate_station_resources(station)
	boat.initialize(main.river_generator, -1.0, boat.event_id)
	_check(boat.get_visual_direction() == &"left", "boat left state")
	boat.initialize(main.river_generator, 1.0, boat.event_id)
	_check(boat.get_visual_direction() == &"right", "boat right state")
	helicopter.initialize(main.river_generator, -1.0, helicopter.event_id)
	_check(not helicopter.animated_sprite.flip_h, "helicopter source points left")
	var rotor_frame_before: int = helicopter.animated_sprite.frame
	helicopter.initialize(main.river_generator, 1.0, helicopter.event_id)
	_check(helicopter.animated_sprite.flip_h, "helicopter flips right")
	_check(helicopter.animated_sprite.is_playing(), "helicopter rotor keeps playing")
	await create_timer(0.07).timeout
	_check(helicopter.animated_sprite.frame != rotor_frame_before, "helicopter rotor animates")
	plane._update_visual_state(-4.0)
	_check(plane.get_visual_state() == &"bank_left", "enemy plane banks left")
	plane._update_visual_state(4.0)
	_check(plane.get_visual_state() == &"bank_right", "enemy plane banks right")
	plane._update_visual_state(0.0)
	_check(plane.get_visual_state() == &"idle", "enemy plane idle")
	plane.horizontal_direction = -1.0
	plane.advance(0.0, 0.05)
	_check(plane.get_visual_state() == &"bank_left", "enemy plane uses effective left trajectory")
	plane.horizontal_direction = 1.0
	plane.advance(0.0, 0.05)
	_check(plane.get_visual_state() == &"bank_right", "enemy plane uses effective right trajectory")
	_check(_blue_cockpit_points_down(plane.animated_sprite.sprite_frames.get_frame_texture(&"idle", 0).get_image()), "enemy plane points down")
	var expected_score: int = 0
	for target: Enemy in [boat, helicopter, plane]:
		target.global_position = main.player.global_position + Vector2(0.0, -220.0)
		_check(await _shoot_target(main, target), "projectile destroys %s" % target.get_type_name())
		expected_score += target.future_score_value
		_check(main.score_manager.current_score == expected_score, "score for %s" % target.get_type_name())
	station.global_position = main.player.global_position + Vector2(0.0, -220.0)
	_check(await _shoot_target(main, station), "projectile destroys fuel station")
	expected_score += station.future_score_value
	_check(main.score_manager.current_score == expected_score, "fuel station score")
	var refill_station: FuelStation = main.fuel_manager.spawn_station()
	_check(refill_station != null, "refill station spawn")
	if refill_station != null:
		main.fuel_controller.set_fuel(50.0)
		refill_station._on_refill_body_entered(main.player)
		main.fuel_controller._physics_process(0.5)
		_check(is_equal_approx(main.fuel_controller.refueling_rate, 60.0), "refueling rate preserved")
		_check(is_equal_approx(main.fuel_controller.current_fuel, 79.5), "fuel station refuels with natural consumption")
		refill_station.clear_refueling_overlap()
		refill_station.remove_from_play()
		await process_frame
	# This fixture isolates boat navigation from unrelated procedural spawn rolls.
	var island: Island = (load("res://scenes/island.tscn") as PackedScene).instantiate() as Island
	main.island_manager.add_child(island)
	var fixture_y: float = -175.0
	var fixture_bounds: Vector2 = main.river_generator.get_river_bounds_at_y(fixture_y)
	island.global_position = Vector2((fixture_bounds.x + fixture_bounds.y) * 0.5, fixture_y)
	island.configure(140.0, 350.0, 73021, 1.0)
	main.river_generator.register_navigation_obstacle(island)
	var navigation_boat: Boat = (load("res://scenes/boat.tscn") as PackedScene).instantiate() as Boat
	main.enemy_manager.add_child(navigation_boat)
	navigation_boat.initialize(main.river_generator, 1.0, &"visual_navigation_boat")
	_check(island != null and navigation_boat != null, "island navigation setup")
	if island != null and navigation_boat != null:
		var intervals: Array[Vector2] = main.river_generator.get_navigable_x_intervals(
			island.global_position.y, navigation_boat.get_collision_half_size(), navigation_boat.bank_clearance
		)
		_check(intervals.size() == 2, "island creates two boat corridors")
		if intervals.size() == 2:
			var left_interval: Vector2 = intervals[0]
			navigation_boat.global_position = Vector2(left_interval.y - 1.0, island.global_position.y)
			navigation_boat.initialize(main.river_generator, 1.0, navigation_boat.event_id)
			navigation_boat.advance(0.0, 0.25)
			_check(navigation_boat.horizontal_direction < 0.0, "boat reverses at island corridor")
			_check(navigation_boat.get_visual_direction() == &"left", "boat sprite reverses immediately")
			for step: int in range(80):
				navigation_boat.advance(0.0, 0.05)
			_check(navigation_boat.global_position.x <= left_interval.y, "boat does not cross island")
	var score_before_restore: int = main.score_manager.current_score
	main.checkpoint_manager.restore_last_checkpoint()
	_check(main.score_manager.current_score == score_before_restore, "checkpoint preserves visual-stage score")
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1920, 1200)]:
		root.size = size
		await process_frame
		await process_frame
		_check(main.player.animated_sprite.sprite_frames.get_frame_texture(&"idle", 0).get_size() == Vector2(64, 72), "sprite resources survive resize")
	await process_frame
	await physics_frame
	main.start_new_game()
	await process_frame
	await physics_frame
	var nodes_before: int = _count_nodes(main)
	for restart: int in range(10):
		main.start_new_game()
		await process_frame
	await process_frame
	await physics_frame
	var nodes_after: int = _count_nodes(main)
	_check(nodes_after <= nodes_before + 2, "bounded nodes after visual restarts")
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_score_path))
	_finish()


func _validate_boat_resources(boat: Boat) -> void:
	var frames: SpriteFrames = boat.animated_sprite.sprite_frames
	_check(frames.get_frame_count(&"left") == 1 and frames.get_frame_count(&"right") == 1, "two boat direction frames")
	_check(frames.get_frame_texture(&"left", 0).get_size() == Vector2(80, 40), "boat frame dimensions")
	_check(_has_transparency(frames.get_frame_texture(&"left", 0).get_image()), "boat transparency")
	_check(boat.animated_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "boat nearest filtering")
	_check((boat.collision_shape.shape as RectangleShape2D).size == Vector2(64, 32), "boat collision excludes wake")


func _validate_helicopter_resources(helicopter: Helicopter) -> void:
	var frames: SpriteFrames = helicopter.animated_sprite.sprite_frames
	_check(frames.get_frame_count(&"rotor") == 3, "three helicopter frames")
	_check(is_equal_approx(frames.get_animation_speed(&"rotor"), 18.0), "helicopter fps")
	_check(frames.get_animation_loop(&"rotor"), "helicopter loop")
	_check(frames.get_frame_texture(&"rotor", 0).get_size() == Vector2(72, 57), "helicopter dimensions")
	_check(_has_transparency(frames.get_frame_texture(&"rotor", 0).get_image()), "helicopter transparency")
	_check((helicopter.collision_shape.shape as RectangleShape2D).size == Vector2(72, 40), "helicopter fuselage collision")


func _validate_plane_resources(plane: EnemyPlane) -> void:
	var frames: SpriteFrames = plane.animated_sprite.sprite_frames
	for state: StringName in [&"bank_left", &"idle", &"bank_right"]:
		_check(frames.get_frame_count(state) == 1, "enemy plane state %s" % state)
		_check(frames.get_frame_texture(state, 0).get_size() == Vector2(64, 64), "enemy plane dimensions")
	_check(_has_transparency(frames.get_frame_texture(&"idle", 0).get_image()), "enemy plane transparency")
	_check((plane.collision_shape.shape as RectangleShape2D).size == Vector2(56, 56), "enemy plane collision preserved")


func _validate_station_resources(station: FuelStation) -> void:
	var sprite: Sprite2D = station.get_node("Visual/Station") as Sprite2D
	_check(sprite != null and sprite.texture.get_size() == Vector2(92, 81), "static fuel sprite dimensions")
	_check(sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "fuel nearest filtering")
	_check(_has_transparency(sprite.texture.get_image()), "fuel transparency")
	_check((station.collision_shape.shape as RectangleShape2D).size == Vector2(76, 72), "fuel projectile collision")
	_check((station.refill_collision_shape.shape as RectangleShape2D).size == Vector2(92, 120), "fuel refill area")
	_check(is_equal_approx(station.explosion_effect.effect_scale, 1.05), "fuel explosion scale preserved")


func _shoot_target(main: GameManager, target: Node2D) -> bool:
	for wait_step: int in range(30):
		if main.projectile_manager.try_shoot():
			break
		await physics_frame
	for step: int in range(40):
		await physics_frame
		if not is_instance_valid(target):
			return true
		if bool(target.get("is_destroyed")):
			var explosion: ExplosionEffect = target.get_node("ExplosionEffect") as ExplosionEffect
			_check(explosion.is_playing(), "destroyed target leaves explosion visible")
			return true
	return false


func _has_transparency(image: Image) -> bool:
	var has_clear: bool = false
	var has_visible: bool = false
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var alpha: float = image.get_pixel(x, y).a
			has_clear = has_clear or alpha == 0.0
			has_visible = has_visible or alpha > 0.0
	return has_clear and has_visible


func _blue_cockpit_points_down(image: Image) -> bool:
	var weighted_y: float = 0.0
	var weight: float = 0.0
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var color: Color = image.get_pixel(x, y)
			if color.b > 0.65 and color.r < 0.3 and color.b > color.g * 1.1 and color.a > 0.5:
				weighted_y += float(y) * color.b
				weight += color.b
	return weight > 0.0 and weighted_y / weight > image.get_height() * 0.5


func _count_nodes(node: Node) -> int:
	var count: int = 1
	for child: Node in node.get_children():
		count += _count_nodes(child)
	return count


func _check(condition: bool, label: String) -> void:
	if not condition and not failures.has(label):
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("VISUAL_STAGE_TWO_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
