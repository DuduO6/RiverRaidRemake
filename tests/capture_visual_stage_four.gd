extends SceneTree

## Graphical bridge review over controlled narrow/wide procedural river geometry.

var main: GameManager
var river: RiverGenerator
var bridge: Bridge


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
	main.player.set_physics_process(false)
	main.player.set_collision_enabled(false)
	river = main.river_generator
	bridge = (load("res://scenes/bridge.tscn") as PackedScene).instantiate() as Bridge
	main.bridge_manager.add_child(bridge)
	bridge.global_position.y = 450.0

	_configure_showcase_width(600.0)
	await process_frame
	var narrow: Image = await _capture_image()
	narrow.save_png("res://tests/visual_stage_four_bridge_narrow.png")
	_save_logical_crop(
		narrow,
		Rect2(Vector2(390.0, 350.0), Vector2(260.0, 200.0)),
		"res://tests/visual_stage_four_connection_left.png"
	)
	_save_logical_crop(
		narrow,
		Rect2(Vector2(950.0, 350.0), Vector2(260.0, 200.0)),
		"res://tests/visual_stage_four_connection_right.png"
	)

	_configure_showcase_width(1300.0)
	await process_frame
	var wide: Image = await _capture_image()
	wide.save_png("res://tests/visual_stage_four_bridge_wide.png")
	wide.save_png("res://tests/visual_stage_four_preview.png")

	bridge.take_damage(1)
	await create_timer(0.2).timeout
	(await _capture_image()).save_png("res://tests/visual_stage_four_explosion.png")
	await create_timer(0.6).timeout
	(await _capture_image()).save_png("res://tests/visual_stage_four_destroyed.png")
	main.player.global_position = bridge.global_position
	main.player.show()
	(await _capture_image()).save_png("res://tests/visual_stage_four_open_passage.png")
	print("VISUAL_STAGE_FOUR_PREVIEWS_CAPTURED")
	quit(0)


func _configure_showcase_width(width: float) -> void:
	var center_x: float = 800.0
	for segment: RiverSegment in river._active_segments:
		segment.configure(
			center_x,
			width,
			center_x,
			width,
			segment.height,
			1600.0,
			segment.terrain_texture_v_top,
			segment.left_texture_v_top,
			segment.right_texture_v_top,
			segment.visual_seed
		)
	var bounds: Vector2 = Vector2(center_x - width * 0.5, center_x + width * 0.5)
	bridge.configure(bounds, &"visual_stage_four_bridge", 0.0, 1.0)


func _capture_image() -> Image:
	RenderingServer.force_draw(false)
	await process_frame
	return root.get_texture().get_image()


func _save_logical_crop(image: Image, logical_rect: Rect2, path: String) -> void:
	var scale: Vector2 = Vector2(image.get_size()) / Vector2(root.size)
	var image_rect: Rect2i = Rect2i(
		Vector2i(logical_rect.position * scale),
		Vector2i(logical_rect.size * scale)
	).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if image_rect.has_area():
		image.get_region(image_rect).save_png(path)
