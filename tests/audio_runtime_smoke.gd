extends SceneTree

## Graphical smoke pass for a real audio driver. Auditory balance still needs human approval.


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var audio: Variant = root.get_node_or_null("AudioManager")
	if audio == null:
		audio = (load("res://scenes/audio_manager.tscn") as PackedScene).instantiate()
		root.add_child(audio)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	root.add_child(main)
	await process_frame
	await physics_frame
	audio.bind_game(main)
	await create_timer(0.35).timeout

	main.projectile_manager._cooldown_remaining = 0.0
	main.projectile_manager.try_shoot()
	await create_timer(0.25).timeout
	var enemy: Enemy = main.enemy_manager.spawn_enemy_type(Enemy.Type.BOAT)
	if enemy != null:
		enemy.take_damage(enemy.maximum_health)
	await create_timer(0.55).timeout
	audio.play_bridge_explosion()
	await create_timer(0.55).timeout
	main.fuel_controller.set_fuel(20.0)
	await create_timer(0.55).timeout
	main.fuel_controller.set_fuel(5.0)
	await create_timer(0.55).timeout
	main.fuel_controller.set_fuel(50.0)
	var refuel_source: Node = Node.new()
	main.add_child(refuel_source)
	main.fuel_controller.begin_refueling(refuel_source)
	await create_timer(0.55).timeout
	main.fuel_controller.end_refueling(refuel_source)
	audio.play_checkpoint()
	await create_timer(0.35).timeout
	audio.play_extra_life()
	await create_timer(0.35).timeout
	audio.play_high_score()
	await create_timer(0.55).timeout
	audio.play_menu_move()
	await create_timer(0.15).timeout
	audio.play_menu_confirm()
	await create_timer(0.40).timeout
	main.player.destroy()
	await create_timer(0.90).timeout
	print("AUDIO_RUNTIME_SMOKE_OK")
	main.queue_free()
	audio.queue_free()
	await process_frame
	quit(0)
