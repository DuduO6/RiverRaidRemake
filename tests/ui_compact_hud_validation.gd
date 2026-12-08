extends SceneTree

## Layout-specific validation for the single-row compact HUD revision.

var failures: Array[String] = []


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	var game_hud: GameHUD = main.get_node("UI/GameHUD") as GameHUD
	var fuel_hud: FuelHUD = main.get_node("UI/GameHUD/HUDRow/FuelHUD") as FuelHUD
	var initial_ui_nodes: int = _count_nodes(main.get_node("UI"))
	await _validate_reference_layout(main, game_hud, fuel_hud)
	await _validate_responsive_layout(main, game_hud, fuel_hud)
	_validate_dynamic_values(main, game_hud, fuel_hud)
	for index: int in range(40):
		main.fuel_controller.set_fuel(float(index % 11) * 10.0)
		game_hud._refresh_all()
	_check(_count_nodes(main.get_node("UI")) == initial_ui_nodes, "compact HUD keeps bounded nodes")
	_check(not main.debug_hud.visible and not main.debug_hud.debug_visible, "DebugHUD remains hidden")
	_check(main.player.lateral_speed == 700.0 and main.projectile_manager.projectile_speed == 900.0, "gameplay values unchanged")
	main.queue_free()
	await process_frame
	_finish()


func _validate_reference_layout(main: GameManager, game_hud: GameHUD, fuel_hud: FuelHUD) -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	await process_frame
	var main_rect: Rect2 = game_hud.get_main_panel_rect()
	var fuel_rect: Rect2 = fuel_hud.get_global_rect()
	var row_rect: Rect2 = game_hud.get_hud_row_rect()
	_check(absf(main_rect.size.x - 780.0) <= 1.0, "reference main panel width")
	_check(absf(fuel_rect.size.x - 360.0) <= 1.0, "reference fuel panel width")
	_check(absf(main_rect.size.y - 72.0) <= 1.0, "reference main panel height")
	_check(absf(fuel_rect.size.y - 72.0) <= 1.0, "reference fuel panel height")
	_check(absf(main_rect.position.y - fuel_rect.position.y) <= 0.01, "panels share top edge")
	_check(absf(main_rect.size.y - fuel_rect.size.y) <= 0.01, "panels share exact height")
	_check(absf(fuel_rect.position.x - main_rect.end.x - 12.0) <= 0.01, "uniform twelve-pixel gap")
	_check(absf(row_rect.get_center().x - 800.0) <= 0.5, "reference row horizontally centered")
	_check(absf(row_rect.position.y - 16.0) <= 0.5, "reference top margin")
	_check(row_rect.size.x / 1600.0 >= 0.65 and row_rect.size.x / 1600.0 <= 0.75, "reference width occupies 65-75 percent")
	_check(row_rect.size.y / 900.0 <= 0.10, "HUD remains below ten percent height")
	_check(not main_rect.intersects(fuel_rect), "panels do not overlap")
	_check(game_hud.score_label.get_theme_font_size("font_size") == 18, "compact score typography")
	_check(game_hud.lives_label.get_theme_font_size("font_size") == 18, "compact lives typography")
	_check(fuel_hud.percentage_label.get_theme_font_size("font_size") == 14, "compact fuel typography")
	var plane_icon: TextureRect = game_hud.get_node("HUDRow/MainPanel/Margin/Content/Lives/ValueRow/Plane") as TextureRect
	var fuel_icon: TextureRect = fuel_hud.get_node("Margin/Content/FuelIcon") as TextureRect
	_check(absf(plane_icon.size.y - 26.0) <= 0.01 and plane_icon.size.x <= 24.0, "compact proportional plane icon")
	_check(absf(fuel_icon.size.y - 32.0) <= 0.01 and fuel_icon.size.x <= 30.0, "compact proportional fuel icon")
	_check(fuel_hud.fuel_bar.get_global_rect().size.y <= 12.1, "compact fuel bar height")


func _validate_responsive_layout(main: GameManager, game_hud: GameHUD, fuel_hud: FuelHUD) -> void:
	for test_size: Vector2i in [
		Vector2i(800, 600), Vector2i(1024, 768), Vector2i(1280, 720),
		Vector2i(1600, 900), Vector2i(1920, 1080),
		Vector2i(1920, 1200), Vector2i(2560, 1440), Vector2i(4096, 2560),
	]:
		root.size = test_size
		await process_frame
		await process_frame
		var viewport_rect := Rect2(Vector2.ZERO, GameDimensions.viewport_size(main))
		var main_rect: Rect2 = game_hud.get_main_panel_rect()
		var fuel_rect: Rect2 = fuel_hud.get_global_rect()
		var row_rect: Rect2 = game_hud.get_hud_row_rect()
		_check(viewport_rect.encloses(row_rect), "row inside viewport %s" % test_size)
		_check(absf(main_rect.position.y - fuel_rect.position.y) <= 0.01, "top alignment %s" % test_size)
		_check(absf(main_rect.size.y - fuel_rect.size.y) <= 0.01, "equal heights %s" % test_size)
		_check(absf(fuel_rect.position.x - main_rect.end.x - 12.0) <= 0.01, "single row gap %s" % test_size)
		_check(not main_rect.intersects(fuel_rect), "no panel overlap %s" % test_size)
		_check(absf(row_rect.get_center().x - viewport_rect.get_center().x) <= 0.75, "row centered %s" % test_size)


func _validate_dynamic_values(main: GameManager, game_hud: GameHUD, fuel_hud: FuelHUD) -> void:
	main.score_manager.award_event(&"compact_score", 321)
	_check(game_hud.score_label.text == "0000321", "score remains dynamic")
	main.difficulty_manager.set_level(3)
	_check(game_hud.level_label.text == "03", "level remains dynamic")
	main.fuel_controller.set_fuel(20.0)
	_check(fuel_hud.percentage_label.text == "20%" and fuel_hud.get_fuel_color_state() == &"low", "low fuel remains dynamic")
	main.fuel_controller.set_fuel(5.0)
	_check(fuel_hud.percentage_label.text == "5%" and fuel_hud.get_fuel_color_state() == &"critical", "critical fuel remains dynamic")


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
		print("UI_COMPACT_HUD_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
