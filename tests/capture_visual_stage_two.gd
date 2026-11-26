extends SceneTree

## Graphical composition used to inspect all sprites from visual stages one/two.


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	var viewport_size: Vector2 = GameDimensions.viewport_size(main)
	var center_x: float = viewport_size.x * 0.5
	var boat: Boat = (load("res://scenes/boat.tscn") as PackedScene).instantiate() as Boat
	main.add_child(boat)
	boat.global_position = Vector2(center_x - 320.0, 560.0)
	boat.initialize(main.river_generator, -1.0, &"preview_boat")
	var helicopter: Helicopter = (load("res://scenes/helicopter.tscn") as PackedScene).instantiate() as Helicopter
	main.add_child(helicopter)
	helicopter.global_position = Vector2(center_x - 250.0, 360.0)
	helicopter.initialize(main.river_generator, 1.0, &"preview_helicopter")
	var plane: EnemyPlane = (load("res://scenes/enemy_plane.tscn") as PackedScene).instantiate() as EnemyPlane
	main.add_child(plane)
	plane.global_position = Vector2(center_x + 250.0, 360.0)
	plane.initialize(main.river_generator, -1.0, &"preview_plane")
	plane._update_visual_state(-4.0)
	var station: FuelStation = (load("res://scenes/fuel.tscn") as PackedScene).instantiate() as FuelStation
	main.add_child(station)
	station.global_position = Vector2(center_x + 320.0, 560.0)
	station.initialize(main.river_generator, main.fuel_controller, &"preview_fuel")
	var bullet: Bullet = (load("res://scenes/bullet.tscn") as PackedScene).instantiate() as Bullet
	main.add_child(bullet)
	bullet.launch(Vector2(center_x, 650.0), 0.0)
	bullet.set_physics_process(false)
	var explosion: ExplosionEffect = (load("res://scenes/explosion_effect.tscn") as PackedScene).instantiate() as ExplosionEffect
	main.add_child(explosion)
	explosion.global_position = Vector2(center_x, 520.0)
	explosion.play()
	await create_timer(0.28).timeout
	RenderingServer.force_draw(false)
	await process_frame
	root.get_texture().get_image().save_png("res://tests/visual_stage_two_preview.png")
	print("VISUAL_STAGE_TWO_PREVIEW_CAPTURED")
	quit(0)
