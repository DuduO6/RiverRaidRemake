extends SceneTree

var failures: Array[String] = []


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	var river: RiverGenerator = main.river_generator
	_validate_asset_resources()
	_validate_mechanics(main)
	_validate_segment_visuals(river)

	var island: Island = (load("res://scenes/island.tscn") as PackedScene).instantiate() as Island
	main.island_manager.add_child(island)
	island.global_position = Vector2(800.0, 360.0)
	island.configure(240.0, 420.0, 97131, 1.0)
	_validate_island(island)
	var decoration_positions: Array[Vector2] = []
	for decoration: Sprite2D in island.decorations:
		decoration_positions.append(decoration.position)
	island.configure(240.0, 420.0, 97131, 1.0)
	for index: int in range(island.decorations.size()):
		_check(island.decorations[index].position == decoration_positions[index], "deterministic island decoration")

	var initial_segment_count: int = river.active_segment_count
	var nodes_before: int = _count_nodes(main)
	for step: int in range(1000):
		river.advance(420.0, 1.0 / 30.0)
	_check(river.active_segment_count == initial_segment_count, "bounded segment recycling")
	_check(_count_nodes(main) == nodes_before, "bounded visual node count")
	_validate_segment_visuals(river)

	var checkpoint: Dictionary = river.capture_checkpoint_state()
	var signature_before: Array = _river_signature(river)
	for step: int in range(160):
		river.advance(420.0, 1.0 / 30.0)
	river.restore_checkpoint_state(checkpoint)
	_check(_river_signature(river) == signature_before, "deterministic textured checkpoint restore")
	_validate_segment_visuals(river)

	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(1920, 1200)]:
		root.size = size
		await process_frame
		await process_frame
		await process_frame
		_check(river.active_segment_count > 0 and river.active_segment_count < 32, "bounded resize segments %s" % size)
		_validate_segment_visuals(river)

	main.queue_free()
	await process_frame
	_finish()


func _validate_asset_resources() -> void:
	var grass: Texture2D = load("res://assets/processed/terrain/grass/grass_base.png") as Texture2D
	var water: Texture2D = load("res://assets/processed/terrain/water/water_base.png") as Texture2D
	var left_shore: Texture2D = load("res://assets/processed/terrain/shoreline/shoreline_left.png") as Texture2D
	var horizontal_shore: Texture2D = load("res://assets/processed/terrain/shoreline/shoreline_horizontal.png") as Texture2D
	_check(grass != null and grass.get_size() == Vector2(192, 192), "grass texture dimensions")
	_check(water != null and water.get_size() == Vector2(624, 592), "water texture dimensions")
	_check(left_shore != null and left_shore.get_size() == Vector2(32, 128), "vertical shoreline dimensions")
	_check(horizontal_shore != null and horizontal_shore.get_size() == Vector2(128, 32), "island shoreline dimensions")
	if grass != null:
		_check(_opposite_edges_match(grass.get_image()), "grass is exactly periodic")
	if water != null:
		_check(_opposite_edges_match(water.get_image()), "water is exactly periodic")
	if left_shore != null:
		_check(_top_bottom_match(left_shore.get_image()), "shoreline longitudinal repetition")
	for index: int in range(4):
		var frame: Texture2D = load(
			"res://assets/processed/terrain/water/water_frame_%d.png" % index
		) as Texture2D
		_check(frame != null and frame.get_size() == Vector2(312, 296), "water candidate frame %d" % index)
		if frame != null:
			_check(_opposite_edges_match(frame.get_image()), "water candidate periodic %d" % index)


func _validate_mechanics(main: GameManager) -> void:
	_check(main.player.lateral_speed == 700.0, "player speed preserved")
	_check(main.speed_controller.minimum_speed == 110.0, "minimum flight speed preserved")
	_check(main.speed_controller.maximum_speed == 420.0, "maximum flight speed preserved")
	_check(main.projectile_manager.projectile_speed == 900.0, "projectile speed preserved")
	_check(main.projectile_manager.maximum_projectiles == 6, "projectile cap preserved")
	_check(main.fuel_controller.refueling_rate == 60.0, "refueling preserved")
	_check(main.river_generator.minimum_river_width == 600.0, "minimum river width preserved")
	_check(main.river_generator.maximum_river_width == 1300.0, "maximum river width preserved")
	var boat: Boat = (load("res://scenes/boat.tscn") as PackedScene).instantiate() as Boat
	var helicopter: Helicopter = (load("res://scenes/helicopter.tscn") as PackedScene).instantiate() as Helicopter
	var plane: EnemyPlane = (load("res://scenes/enemy_plane.tscn") as PackedScene).instantiate() as EnemyPlane
	var fuel: FuelStation = (load("res://scenes/fuel.tscn") as PackedScene).instantiate() as FuelStation
	_check(boat.future_score_value == 30, "boat score preserved")
	_check(helicopter.future_score_value == 60, "helicopter score preserved")
	_check(plane.future_score_value == 100, "plane score preserved")
	_check(fuel.future_score_value == 80, "fuel score preserved")
	boat.free()
	helicopter.free()
	plane.free()
	fuel.free()


func _validate_segment_visuals(river: RiverGenerator) -> void:
	_check(not river._active_segments.is_empty(), "river has textured segments")
	for segment: RiverSegment in river._active_segments:
		_check(segment.water.texture != null, "water texture assigned")
		_check(segment.left_bank.texture != null and segment.right_bank.texture != null, "grass textures assigned")
		_check(segment.water.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "water nearest filter")
		_check(segment.water.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED, "water repeat enabled")
		_check(segment.left_shoreline.polygon.size() == 4 and segment.right_shoreline.polygon.size() == 4, "shoreline geometry")
		_check(segment.left_shoreline.material is ShaderMaterial, "animated shoreline foam")
		_check(segment.left_bank_collision.polygon == segment.left_bank.polygon, "left physics polygon unchanged")
		_check(segment.right_bank_collision.polygon == segment.right_bank.polygon, "right physics polygon unchanged")
		_check(is_equal_approx(segment.water.polygon[0].x, segment.left_bank_collision.polygon[1].x), "left visual/physics boundary")
		_check(is_equal_approx(segment.water.polygon[1].x, segment.right_bank_collision.polygon[0].x), "right visual/physics boundary")
		var material: ShaderMaterial = segment.water.material as ShaderMaterial
		_check(material != null, "water shader material")
		if material != null:
			_check(is_equal_approx(float(material.get_shader_parameter("animation_speed")), segment.water_animation_speed), "water speed inspector parameter")
	for index: int in range(river._active_segments.size() - 1):
		var lower: RiverSegment = river._active_segments[index]
		var upper: RiverSegment = river._active_segments[index + 1]
		_check(lower.get_visual_boundary_at_top(true).is_equal_approx(upper.get_visual_boundary_at_bottom(true)), "continuous left boundary")
		_check(lower.get_visual_boundary_at_top(false).is_equal_approx(upper.get_visual_boundary_at_bottom(false)), "continuous right boundary")
		_check(is_equal_approx(lower.terrain_texture_v_top, upper.terrain_texture_v_bottom), "continuous terrain UV")
		_check(is_equal_approx(lower.left_texture_v_top, upper.left_texture_v_bottom), "continuous left shoreline UV")
		_check(is_equal_approx(lower.right_texture_v_top, upper.right_texture_v_bottom), "continuous right shoreline UV")
		var lower_left_top: Vector2 = lower.global_position + lower.left_shoreline.polygon[0]
		var upper_left_bottom: Vector2 = upper.global_position + upper.left_shoreline.polygon[3]
		_check(absf(lower_left_top.x - upper_left_bottom.x) < 0.01, "shoreline join x alignment")
		_check(absf(lower_left_top.y - upper_left_bottom.y) <= 1.01, "shoreline visual overlap")


func _validate_island(island: Island) -> void:
	_check(island.land.texture != null, "island grass texture")
	_check(island.shoreline.texture != null and island.shoreline.mesh != null, "island shoreline mesh")
	_check(island.shoreline.material is ShaderMaterial, "animated island foam")
	_check(island.land.polygon == island.collision_polygon.polygon, "island visual/physics polygon")
	_check(island.shoreline.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "island nearest shoreline")
	_check(island.shoreline.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED, "island shoreline repeat")
	_check(island.decorations.size() == 2, "bounded island decorations")


func _river_signature(river: RiverGenerator) -> Array:
	var signature: Array = []
	for segment: RiverSegment in river._active_segments:
		signature.append([
			segment.position,
			segment.top_center,
			segment.top_width,
			segment.bottom_center,
			segment.bottom_width,
			segment.height,
			segment.terrain_texture_v_top,
			segment.left_texture_v_top,
			segment.right_texture_v_top,
			segment.visual_seed,
		])
	return signature


func _opposite_edges_match(image: Image) -> bool:
	for y: int in range(image.get_height()):
		if image.get_pixel(0, y) != image.get_pixel(image.get_width() - 1, y):
			return false
	return _top_bottom_match(image)


func _top_bottom_match(image: Image) -> bool:
	for x: int in range(image.get_width()):
		if image.get_pixel(x, 0) != image.get_pixel(x, image.get_height() - 1):
			return false
	return true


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
		print("VISUAL_STAGE_THREE_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
