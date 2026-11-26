extends SceneTree

## Graphical terrain review: gameplay view, feature crops, recycling and restore.

var main: GameManager
var river: RiverGenerator
var showcase_island: Island


func _init() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)
	await process_frame
	await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	(main.get_node("UI") as CanvasLayer).hide()
	river = main.river_generator
	showcase_island = (load("res://scenes/island.tscn") as PackedScene).instantiate() as Island
	main.island_manager.add_child(showcase_island)
	var island_y: float = 410.0
	var island_bounds: Vector2 = river.get_river_bounds_at_y(island_y)
	showcase_island.global_position = Vector2((island_bounds.x + island_bounds.y) * 0.5, island_y)
	showcase_island.configure(230.0, 340.0, 31073, 1.0)
	await process_frame
	await process_frame
	var overview: Image = await _capture_image()
	overview.save_png("res://tests/visual_stage_three_preview.png")
	_save_feature_crops(overview)

	var checkpoint_state: Dictionary = river.capture_checkpoint_state()
	# Render real frames at minimum, maximum and normal speeds. This exercises
	# scrolling and shader time together instead of replacing motion with a jump.
	for review_speed: float in [110.0, 420.0, 210.0]:
		for frame: int in range(18):
			river.advance(review_speed, 1.0 / 60.0)
			showcase_island.advance(review_speed, 1.0 / 60.0)
			await process_frame
	(await _capture_image()).save_png("res://tests/visual_stage_three_motion.png")
	river.restore_checkpoint_state(checkpoint_state)
	showcase_island.global_position.y = island_y
	for step: int in range(140):
		river.advance(420.0, 1.0 / 30.0)
		showcase_island.advance(420.0, 1.0 / 30.0)
	await process_frame
	(await _capture_image()).save_png("res://tests/visual_stage_three_recycled.png")
	river.restore_checkpoint_state(checkpoint_state)
	showcase_island.global_position.y = island_y
	await process_frame
	await process_frame
	(await _capture_image()).save_png("res://tests/visual_stage_three_checkpoint.png")
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	await process_frame
	await process_frame
	await process_frame
	(await _capture_image()).save_png("res://tests/visual_stage_three_fullscreen.png")
	print("VISUAL_STAGE_THREE_PREVIEWS_CAPTURED")
	quit(0)


func _capture_image() -> Image:
	RenderingServer.force_draw(false)
	await process_frame
	return root.get_texture().get_image()


func _save_feature_crops(image: Image) -> void:
	var visible_segments: Array[RiverSegment] = []
	for segment: RiverSegment in river._active_segments:
		if segment.global_position.y + segment.height >= 0.0 and segment.global_position.y <= 900.0:
			visible_segments.append(segment)
	if visible_segments.is_empty():
		return
	var straight: RiverSegment = visible_segments[0]
	var curve: RiverSegment = visible_segments[0]
	var narrow: RiverSegment = visible_segments[0]
	var wide: RiverSegment = visible_segments[0]
	for segment: RiverSegment in visible_segments:
		if absf(segment.top_center - segment.bottom_center) < absf(straight.top_center - straight.bottom_center):
			straight = segment
		if absf(segment.top_center - segment.bottom_center) > absf(curve.top_center - curve.bottom_center):
			curve = segment
		if segment.top_width + segment.bottom_width < narrow.top_width + narrow.bottom_width:
			narrow = segment
		if segment.top_width + segment.bottom_width > wide.top_width + wide.bottom_width:
			wide = segment
	_save_segment_crop(image, straight, "res://tests/terrain_straight_preview.png")
	_save_segment_crop(image, curve, "res://tests/terrain_curve_preview.png")
	_save_segment_crop(image, narrow, "res://tests/terrain_narrow_preview.png")
	_save_segment_crop(image, wide, "res://tests/terrain_wide_preview.png")
	var connection: RiverSegment = visible_segments[visible_segments.size() / 2]
	var connection_bounds: Vector2 = connection.get_river_bounds_at_global_y(connection.global_position.y)
	_save_logical_crop(
		image,
		Rect2(
			Vector2(connection_bounds.x - 110.0, connection.global_position.y - 70.0),
			Vector2(300.0, 180.0)
		),
		"res://tests/terrain_segment_connection_preview.png"
	)
	_save_logical_crop(
		image,
		Rect2(showcase_island.global_position - Vector2(210.0, 230.0), Vector2(420.0, 460.0)),
		"res://tests/terrain_island_preview.png"
	)
	var close_y: float = 560.0
	var close_bounds: Vector2 = river.get_river_bounds_at_y(close_y)
	_save_logical_crop(
		image,
		Rect2(Vector2(close_bounds.x - 100.0, close_y - 100.0), Vector2(260.0, 220.0)),
		"res://tests/terrain_shoreline_closeup.png"
	)


func _save_segment_crop(image: Image, segment: RiverSegment, path: String) -> void:
	var midpoint_y: float = segment.global_position.y + segment.height * 0.5
	var bounds: Vector2 = segment.get_river_bounds_at_global_y(midpoint_y)
	_save_logical_crop(
		image,
		Rect2(Vector2(bounds.x - 120.0, midpoint_y - 100.0), Vector2(360.0, 200.0)),
		path
	)


func _save_logical_crop(image: Image, logical_rect: Rect2, path: String) -> void:
	var scale: Vector2 = Vector2(image.get_size()) / Vector2(root.size)
	var image_rect: Rect2i = Rect2i(
		Vector2i(logical_rect.position * scale),
		Vector2i(logical_rect.size * scale)
	)
	image_rect = image_rect.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if image_rect.has_area():
		image.get_region(image_rect).save_png(path)
