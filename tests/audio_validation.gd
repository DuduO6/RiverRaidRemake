extends SceneTree

var failures: Array[String] = []
var audio: Variant


func _init() -> void:
	root.size = Vector2i(1600, 900)
	audio = root.get_node_or_null("AudioManager")
	if audio == null:
		audio = (load("res://scenes/audio_manager.tscn") as PackedScene).instantiate()
		root.add_child(audio)
	_check(audio != null, "AudioManager service")

	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	main.respawn_delay = 0.0
	root.add_child(main)
	await process_frame
	await physics_frame
	await process_frame
	audio.bind_game(main)

	_validate_resources_and_buses()
	_validate_projectile_audio(main)
	_validate_explosions(main)
	await _validate_engine(main)
	_validate_fuel_audio(main)
	await _validate_notifications(main)
	await _validate_game_over_and_restart(main)
	_validate_persistence()
	_validate_pool_and_files()

	main.queue_free()
	audio.queue_free()
	await process_frame
	await process_frame
	_finish()


func _validate_resources_and_buses() -> void:
	for path: String in [
		"res://assets/audio/sfx/shoot.wav",
		"res://assets/audio/sfx/enemy_explosion.wav",
		"res://assets/audio/sfx/player_explosion.wav",
		"res://assets/audio/sfx/bridge_explosion.wav",
		"res://assets/audio/sfx/fuel_explosion.wav",
		"res://assets/audio/sfx/refuel.wav",
		"res://assets/audio/sfx/low_fuel.wav",
		"res://assets/audio/sfx/critical_fuel.wav",
		"res://assets/audio/sfx/checkpoint.wav",
		"res://assets/audio/sfx/extra_life.wav",
		"res://assets/audio/sfx/high_score.wav",
		"res://assets/audio/sfx/game_over.wav",
		"res://assets/audio/ambience/engine.wav",
		"res://assets/audio/ui/menu_move.wav",
		"res://assets/audio/ui/menu_confirm.wav",
	]:
		_check(ResourceLoader.exists(path), "resource exists: %s" % path)
		_check(load(path) is AudioStreamWAV, "WAV loads: %s" % path)
	var defaults: Dictionary = {
		&"Master": 0.80, &"SFX": 0.70, &"Engine": 0.45,
		&"Alerts": 0.60, &"UI": 0.50, &"Music": 0.40,
	}
	for bus_name: StringName in defaults:
		_check(AudioServer.get_bus_index(bus_name) >= 0, "audio bus: %s" % bus_name)
		audio.set_bus_volume_linear(bus_name, defaults[bus_name], false)
		_check(is_equal_approx(audio.get_bus_volume_linear(bus_name), defaults[bus_name]), "linear bus volume: %s" % bus_name)
	var master_index: int = AudioServer.get_bus_index(&"Master")
	_check(AudioServer.get_bus_effect_count(master_index) == 1, "master limiter")


func _validate_projectile_audio(main: GameManager) -> void:
	audio.reset_play_telemetry()
	main.start_new_game()
	main.projectile_manager._cooldown_remaining = 0.0
	var first_shot: bool = main.projectile_manager.try_shoot()
	_check(first_shot, "projectile created")
	_check(audio.get_play_count(&"shoot") == 1, "sound after projectile creation")
	var blocked_shot: bool = main.projectile_manager.try_shoot()
	_check(not blocked_shot, "cadence blocks projectile")
	_check(audio.get_play_count(&"shoot") == 1, "no sound when cadence blocks")
	main.player.destroy()
	_check(not main.projectile_manager.try_shoot(), "destroyed player cannot shoot")
	_check(audio.get_play_count(&"shoot") == 1, "no shot sound while destroyed")
	main.start_new_game()


func _validate_explosions(main: GameManager) -> void:
	audio.reset_play_telemetry()
	var enemy: Enemy = main.enemy_manager.spawn_enemy_type(Enemy.Type.BOAT)
	_check(enemy != null, "enemy available for audio")
	if enemy != null:
		enemy.take_damage(enemy.maximum_health)
		enemy.take_damage(enemy.maximum_health)
		_check(audio.get_play_count(&"enemy_explosion") == 1, "single enemy explosion")
	var station: FuelStation = main.fuel_manager.spawn_station()
	_check(station != null, "fuel station available for audio")
	if station != null:
		station.take_damage(station.maximum_health)
		station.take_damage(station.maximum_health)
		_check(audio.get_play_count(&"fuel_explosion") == 1, "single fuel explosion")
	var bridge: Bridge = main.bridge_manager.spawn_bridge()
	_check(bridge != null, "bridge available for audio")
	if bridge != null:
		bridge.take_damage(bridge.maximum_health)
		bridge.take_damage(bridge.maximum_health)
		_check(audio.get_play_count(&"bridge_explosion") == 1, "single bridge explosion")


func _validate_engine(main: GameManager) -> void:
	var engine_player: AudioStreamPlayer = audio.engine_player
	main.speed_controller.current_speed = main.speed_controller.minimum_speed
	_check(is_equal_approx(audio.get_engine_target_pitch(), 0.75), "minimum engine pitch")
	main.speed_controller.current_speed = main.speed_controller.normal_speed
	_check(is_equal_approx(audio.get_engine_target_pitch(), 1.0), "normal engine pitch")
	main.speed_controller.current_speed = main.speed_controller.maximum_speed
	_check(is_equal_approx(audio.get_engine_target_pitch(), 1.35), "maximum engine pitch")
	engine_player.pitch_scale = 0.75
	audio.update_engine_pitch(0.1)
	_check(engine_player.pitch_scale > 0.75 and engine_player.pitch_scale < 1.35, "smoothed engine pitch")
	audio.stop_engine()
	_check(not engine_player.playing, "engine interruption")
	audio.start_engine(false)
	_check(engine_player.playing, "engine resume")
	_check((engine_player.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "engine loop")
	_check((engine_player.stream as AudioStreamWAV).loop_end > 0, "engine loop has a valid end sample")
	await create_timer(engine_player.stream.get_length() + 0.25).timeout
	_check(engine_player.playing, "engine remains active after one complete loop")
	main.speed_controller.reset_to_normal()


func _validate_fuel_audio(main: GameManager) -> void:
	audio.reset_play_telemetry()
	main.fuel_controller.set_fuel(20.0)
	audio._update_warning_timer(0.01)
	_check(audio.get_play_count(&"low_fuel") == 1, "low fuel warning")
	main.fuel_controller.set_fuel(5.0)
	audio._update_warning_timer(0.01)
	_check(audio.get_play_count(&"critical_fuel") == 1, "critical fuel warning")
	_check(audio.alert_player.stream == audio.CRITICAL_FUEL_STREAM, "warnings do not overlap")
	main.fuel_controller.set_fuel(50.0)
	var source: Node = Node.new()
	main.add_child(source)
	main.fuel_controller.begin_refueling(source)
	audio._update_refueling(0.23)
	_check(audio.get_play_count(&"refuel") == 1, "bounded refuel beep")
	main.fuel_controller.end_refueling(source)
	_check(not audio.refuel_player.playing, "refuel stops immediately")
	source.queue_free()
	main.fuel_controller.reset_fuel()


func _validate_notifications(main: GameManager) -> void:
	audio.reset_play_telemetry()
	var message: CheckpointMessage = main.get_node("UI/CheckpointMessage") as CheckpointMessage
	message.display_duration = 0.01
	_check(main.checkpoint_manager.register_checkpoint(&"audio_checkpoint", 200.0), "valid checkpoint")
	_check(audio.get_play_count(&"checkpoint") == 1, "checkpoint sound")
	_check(not main.checkpoint_manager.register_checkpoint(&"audio_checkpoint", 200.0), "duplicate checkpoint rejected")
	_check(audio.get_play_count(&"checkpoint") == 1, "no duplicate checkpoint sound")
	await create_timer(0.5).timeout
	main.high_score_manager.high_score = 0
	message._record_threshold = 0
	main.score_manager.award_event(&"audio_life", 10000)
	_check(audio.get_play_count(&"extra_life") == 1, "extra life sound when awarded")
	await create_timer(0.5).timeout
	_check(audio.get_play_count(&"high_score") == 1, "new record sound")
	main.score_manager.award_event(&"audio_record_more", 100)
	_check(audio.get_play_count(&"high_score") == 1, "new record sound once")


func _validate_game_over_and_restart(main: GameManager) -> void:
	audio.reset_play_telemetry()
	main.start_new_game()
	for loss: int in range(3):
		main.player.destroy()
		if loss < 2:
			for frame: int in range(8):
				await process_frame
				await physics_frame
	_check(audio.get_play_count(&"player_explosion") == 3, "one player explosion per loss")
	_check(not audio.engine_player.playing, "engine off during game over")
	_check(not audio.alert_player.playing and not audio.refuel_player.playing, "continuous sounds off at game over")
	await create_timer(0.35).timeout
	_check(audio.get_play_count(&"game_over") == 1, "single delayed game over sound")
	_check(not audio.play_game_over(), "game over cannot duplicate")
	var audio_node_count: int = _count_nodes(audio)
	for restart: int in range(8):
		main.start_new_game()
		await process_frame
	_check(_count_nodes(audio) == audio_node_count, "no audio node growth on restart")
	_check(audio.engine_player.playing, "engine restored after restart")


func _validate_persistence() -> void:
	audio.set_bus_volume_linear(&"SFX", 0.42, false)
	audio.set_bus_muted(&"Engine", true, false)
	_check(audio.save_settings() == OK, "audio settings save")
	audio.set_bus_volume_linear(&"SFX", 0.11, false)
	audio.set_bus_muted(&"Engine", false, false)
	audio.load_settings()
	_check(is_equal_approx(audio.get_bus_volume_linear(&"SFX"), 0.42), "audio volume persistence")
	_check(audio.is_bus_muted(&"Engine"), "audio mute persistence")
	for bus_name: StringName in audio.BUS_DEFAULTS:
		audio.set_bus_volume_linear(bus_name, audio.BUS_DEFAULTS[bus_name], false)
		audio.set_bus_muted(bus_name, false, false)
	audio.save_settings()


func _validate_pool_and_files() -> void:
	audio._stop_short_effects()
	audio._gameplay_audio_enabled = true
	var child_count: int = audio.get_child_count()
	for shot: int in range(20):
		audio.play_shoot()
	_check(audio.get_short_pool_size() == 8, "fixed short-effect pool")
	_check(audio.get_active_short_effect_count() <= 8, "short-effect limit")
	_check(audio.get_child_count() == child_count, "effects reuse players")
	_check(_count_wavs("res://assets/audio") == 15, "only 15 WAV files remain")
	for old_directory: String in ["Death Screams", "Explosions", "General Sounds", "Movement", "Weapons"]:
		_check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path("res://assets/audio/" + old_directory)), "old package directory removed: %s" % old_directory)


func _count_wavs(path: String) -> int:
	var count: int = 0
	var directory: DirAccess = DirAccess.open(path)
	if directory == null:
		return 0
	directory.list_dir_begin()
	var entry: String = directory.get_next()
	while not entry.is_empty():
		var child_path: String = path.path_join(entry)
		if directory.current_is_dir():
			count += _count_wavs(child_path)
		elif entry.get_extension().to_lower() == "wav":
			count += 1
		entry = directory.get_next()
	directory.list_dir_end()
	return count


func _count_nodes(node: Node) -> int:
	var count: int = 1
	for child: Node in node.get_children():
		count += _count_nodes(child)
	return count


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("AUDIO_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
