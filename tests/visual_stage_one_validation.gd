extends SceneTree

var failures: Array[String] = []
var explosion_finish_count: int = 0


func _init() -> void:
	root.size = Vector2i(1600, 900)
	var main: GameManager = (load("res://scenes/main.tscn") as PackedScene).instantiate() as GameManager
	main.respawn_delay = 0.0
	(main.get_node("HighScoreManager") as HighScoreManager).save_path = "user://visual_stage_test_score.cfg"
	root.add_child(main)
	await process_frame
	await physics_frame
	var player: Player = main.player
	var player_sprite: AnimatedSprite2D = player.get_node("Visual/Plane") as AnimatedSprite2D
	_check(player_sprite != null, "player uses AnimatedSprite2D")
	_check(player_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "player nearest filtering")
	for animation_name: StringName in [&"idle", &"bank_left", &"bank_right"]:
		_check(player_sprite.sprite_frames.has_animation(animation_name), "player animation %s" % animation_name)
		_check(player_sprite.sprite_frames.get_frame_count(animation_name) == 1, "single player state frame %s" % animation_name)
		var texture: Texture2D = player_sprite.sprite_frames.get_frame_texture(animation_name, 0)
		_check(texture.get_size() == Vector2(64.0, 72.0), "player frame dimensions %s" % animation_name)
	player._update_visual_state(-5.0)
	_check(player.get_visual_state() == &"bank_left", "player banks left")
	player._update_visual_state(5.0)
	_check(player.get_visual_state() == &"bank_right", "player banks right")
	player._update_visual_state(0.0)
	_check(player.get_visual_state() == &"idle", "player returns idle")
	_check(is_equal_approx((player.get_node("Muzzle") as Marker2D).position.y, -36.0), "muzzle at aircraft nose")
	var player_shape: RectangleShape2D = (player.get_node("CollisionShape2D") as CollisionShape2D).shape as RectangleShape2D
	_check(player_shape.size == Vector2(48.0, 52.0), "player collision preserved")
	var bullet: Bullet = (load("res://scenes/bullet.tscn") as PackedScene).instantiate() as Bullet
	root.add_child(bullet)
	await process_frame
	var shot_sprite: AnimatedSprite2D = bullet.get_node("Visual/Projectile") as AnimatedSprite2D
	var shot_frames: SpriteFrames = shot_sprite.sprite_frames
	_check(shot_frames.get_frame_count(&"fly") == 4, "four shot frames")
	_check(is_equal_approx(shot_frames.get_animation_speed(&"fly"), 16.0), "shot fps")
	_check(shot_frames.get_animation_loop(&"fly"), "shot loop")
	_check(shot_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "shot nearest filtering")
	for index: int in range(4):
		_check(shot_frames.get_frame_texture(&"fly", index).get_size() == Vector2(12.0, 24.0), "shot frame dimensions")
	_check(_shot_tip_points_up(shot_frames.get_frame_texture(&"fly", 3).get_image()), "shot luminous tip points up")
	var bullet_shape: RectangleShape2D = bullet.collision_shape.shape as RectangleShape2D
	_check(bullet_shape.size == Vector2(8.0, 20.0), "shot collision excludes trail")
	bullet.queue_free()
	var effect: ExplosionEffect = (load("res://scenes/explosion_effect.tscn") as PackedScene).instantiate() as ExplosionEffect
	root.add_child(effect)
	await process_frame
	var explosion_frames: SpriteFrames = effect.animation.sprite_frames
	_check(explosion_frames.get_frame_count(&"explode") == 8, "eight explosion frames")
	_check(is_equal_approx(explosion_frames.get_animation_speed(&"explode"), 12.0), "explosion fps")
	_check(not explosion_frames.get_animation_loop(&"explode"), "explosion does not loop")
	_check(effect.animation.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "explosion nearest filtering")
	effect.finished.connect(func() -> void: explosion_finish_count += 1)
	effect.play()
	await create_timer(effect.duration + 0.25).timeout
	_check(explosion_finish_count == 1 and not effect.visible and not effect.is_playing(), "explosion finishes and hides")
	await create_timer(0.25).timeout
	_check(explosion_finish_count == 1, "explosion does not repeat")
	effect.queue_free()
	_check(is_equal_approx(main.projectile_manager.projectile_speed, 900.0), "projectile speed preserved")
	_check(is_equal_approx(main.projectile_manager.shot_interval, 0.25), "shot cadence preserved")
	_check(main.projectile_manager.maximum_projectiles == 6, "projectile limit preserved")
	player.destroy()
	_check(player.explosion_effect.is_playing(), "player explosion starts")
	_check(not player.visual.visible, "player visual hidden on destruction")
	for index: int in range(10):
		await process_frame
		await physics_frame
	_check(player.current_state == Player.State.ALIVE, "player still respawns")
	_check(player.visual.visible and player.get_visual_state() == &"idle", "player visual restored idle")
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://visual_stage_test_score.cfg"))
	_finish()


func _shot_tip_points_up(image: Image) -> bool:
	var top_energy: float = 0.0
	var bottom_energy: float = 0.0
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var color: Color = image.get_pixel(x, y)
			var brightness: float = maxf(color.r, maxf(color.g, color.b)) * color.a
			if y < image.get_height() / 2:
				top_energy += brightness
			else:
				bottom_energy += brightness
	return top_energy > bottom_energy


func _check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)


func _finish() -> void:
	if failures.is_empty():
		print("VISUAL_STAGE_ONE_VALIDATION_OK")
		quit(0)
	else:
		for failure: String in failures:
			push_error(failure)
		quit(1)
