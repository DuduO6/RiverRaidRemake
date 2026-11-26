extends SceneTree

## Optional graphical preview capture for the first sprite integration stage.


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	root.add_child(main)
	await process_frame
	await physics_frame
	main._set_gameplay_systems_enabled(false)
	main.player._update_visual_state(0.0)
	var bullet: Bullet = (load("res://scenes/bullet.tscn") as PackedScene).instantiate() as Bullet
	main.add_child(bullet)
	bullet.launch(main.player.global_position + Vector2(90.0, -100.0), 0.0)
	bullet.set_physics_process(false)
	var explosion: ExplosionEffect = (load("res://scenes/explosion_effect.tscn") as PackedScene).instantiate() as ExplosionEffect
	main.add_child(explosion)
	explosion.global_position = main.player.global_position + Vector2(210.0, -130.0)
	explosion.play()
	await create_timer(0.28).timeout
	RenderingServer.force_draw(false)
	await process_frame
	var image: Image = root.get_texture().get_image()
	image.save_png("res://tests/visual_stage_one_preview.png")
	print("VISUAL_PREVIEW_CAPTURED")
	quit(0)
