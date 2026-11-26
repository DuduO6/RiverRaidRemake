extends Node

## Central audio service. It owns reusable players, bus settings and game-signal binding.
## Gameplay components only publish domain events and never load or play audio directly.

signal effect_played(effect_name: StringName)

enum Priority { LOW, MEDIUM, HIGH }
enum FuelWarning { NONE, LOW, CRITICAL }

const SETTINGS_PATH: String = "user://river_raid_audio.cfg"
const SETTINGS_VERSION: int = 2
const POOL_BUS: StringName = &"SFX"
const SHOTS_BUS: StringName = &"Shots"
const ENGINE_BUS: StringName = &"Engine"
const ALERTS_BUS: StringName = &"Alerts"
const UI_BUS: StringName = &"UI"

const SHOOT_STREAM: AudioStream = preload("res://assets/audio/sfx/shoot.wav")
const ENEMY_EXPLOSION_STREAM: AudioStream = preload("res://assets/audio/sfx/enemy_explosion.wav")
const PLAYER_EXPLOSION_STREAM: AudioStream = preload("res://assets/audio/sfx/player_explosion.wav")
const BRIDGE_EXPLOSION_STREAM: AudioStream = preload("res://assets/audio/sfx/bridge_explosion.wav")
const FUEL_EXPLOSION_STREAM: AudioStream = preload("res://assets/audio/sfx/fuel_explosion.wav")
const REFUEL_STREAM: AudioStream = preload("res://assets/audio/sfx/refuel.wav")
const LOW_FUEL_STREAM: AudioStream = preload("res://assets/audio/sfx/low_fuel.wav")
const CRITICAL_FUEL_STREAM: AudioStream = preload("res://assets/audio/sfx/critical_fuel.wav")
const CHECKPOINT_STREAM: AudioStream = preload("res://assets/audio/sfx/checkpoint.wav")
const EXTRA_LIFE_STREAM: AudioStream = preload("res://assets/audio/sfx/extra_life.wav")
const HIGH_SCORE_STREAM: AudioStream = preload("res://assets/audio/sfx/high_score.wav")
const GAME_OVER_STREAM: AudioStream = preload("res://assets/audio/sfx/game_over.wav")
const ENGINE_STREAM: AudioStream = preload("res://assets/audio/ambience/engine.wav")
const MENU_MOVE_STREAM: AudioStream = preload("res://assets/audio/ui/menu_move.wav")
const MENU_CONFIRM_STREAM: AudioStream = preload("res://assets/audio/ui/menu_confirm.wav")

const BUS_DEFAULTS: Dictionary = {
	&"Master": 0.80,
	&"SFX": 0.70,
	&"Shots": 0.70,
	&"Engine": 0.45,
	&"Alerts": 0.60,
	&"UI": 0.50,
	&"Music": 0.40,
}

@export_range(1, 16, 1) var maximum_short_effects: int = 8
@export_range(0.1, 5.0, 0.1) var low_fuel_interval: float = 2.0
@export_range(0.1, 5.0, 0.1) var critical_fuel_interval: float = 0.8
@export_range(0.1, 1.0, 0.01) var refuel_interval: float = 0.22
@export_range(0.1, 10.0, 0.1) var engine_pitch_smoothing: float = 2.2
@export_range(0.0, 2.0, 0.05) var engine_fade_duration: float = 0.30

@onready var engine_player: AudioStreamPlayer = $EnginePlayer
@onready var alert_player: AudioStreamPlayer = $AlertPlayer
@onready var refuel_player: AudioStreamPlayer = $RefuelPlayer
@onready var ui_player: AudioStreamPlayer = $UIPlayer

var _short_pool: Array[AudioStreamPlayer] = []
var _pool_priorities: Dictionary = {}
var _pool_busy_until_msec: Dictionary = {}
var _play_counts: Dictionary = {}
var _played_event_ids: Dictionary = {}
var _bound_game: GameManager
var _speed_controller: SpeedController
var _fuel_controller: FuelController
var _player: Player
var _gameplay_audio_enabled: bool = false
var _fuel_warning: FuelWarning = FuelWarning.NONE
var _warning_remaining: float = 0.0
var _refueling_active: bool = false
var _refuel_remaining: float = 0.0
var _high_score_played: bool = false
var _game_over_played: bool = false
var _game_over_revision: int = 0
var _engine_tween: Tween
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_create_short_effect_pool()
	_configure_continuous_streams()
	load_settings()


func _process(delta: float) -> void:
	if not is_instance_valid(_bound_game):
		_try_bind_current_game()
		return
	_update_engine_pitch(delta)
	_update_refueling(delta)
	_update_warning_timer(delta)


func _exit_tree() -> void:
	if _engine_tween != null:
		_engine_tween.kill()
	engine_player.stop()
	alert_player.stop()
	refuel_player.stop()
	ui_player.stop()
	_stop_short_effects()
	engine_player.stream = null
	alert_player.stream = null
	refuel_player.stream = null
	ui_player.stream = null
	for pool_player: AudioStreamPlayer in _short_pool:
		pool_player.stream = null


func bind_game(game: GameManager) -> void:
	if game == null or game == _bound_game:
		return
	_bound_game = game
	_speed_controller = game.speed_controller
	_fuel_controller = game.fuel_controller
	_player = game.player
	_connect_once(game.projectile_manager.projectile_created, _on_projectile_created)
	_connect_once(game.enemy_manager.enemy_destroyed, _on_enemy_destroyed)
	_connect_once(game.fuel_manager.station_destroyed, _on_fuel_station_destroyed)
	_connect_once(game.bridge_manager.bridge_destroyed, _on_bridge_destroyed)
	_connect_once(game.player.destroyed, _on_player_destroyed)
	_connect_once(game.player.state_changed, _on_player_state_changed)
	_connect_once(game.fuel_controller.fuel_changed, _on_fuel_changed)
	_connect_once(game.fuel_controller.refueling_started, start_refueling)
	_connect_once(game.fuel_controller.refueling_ended, stop_refueling)
	_connect_once(game.gameplay_resumed, _on_gameplay_resumed)
	_connect_once(game.game_over_started, _on_game_over_started)
	_connect_once(game.new_game_started, _on_new_game_started)
	var checkpoint_message: CheckpointMessage = game.get_node_or_null("UI/CheckpointMessage") as CheckpointMessage
	if checkpoint_message != null:
		_connect_once(checkpoint_message.notification_shown, _on_notification_shown)
	var game_over_screen: GameOverScreen = game.get_node_or_null("UI/GameOverScreen") as GameOverScreen
	if game_over_screen != null:
		_connect_once(game_over_screen.menu_confirmation_requested, play_menu_confirm)
	_gameplay_audio_enabled = game.game_state == GameManager.GameState.RUNNING
	update_fuel_warning()
	if _gameplay_audio_enabled and _player.current_state == Player.State.ALIVE:
		start_engine(true)


func play_shoot() -> bool:
	if not _gameplay_audio_enabled:
		return false
	return _play_short(
		&"shoot", SHOOT_STREAM, 0.35, Priority.LOW,
		_rng.randf_range(0.97, 1.03), false, SHOTS_BUS
	)


func play_enemy_explosion(enemy_type: StringName = &"UNKNOWN") -> bool:
	var pitch: float = 1.0
	match enemy_type:
		&"BOAT": pitch = 0.96
		&"PLANE": pitch = 1.04
	return _play_short(&"enemy_explosion", ENEMY_EXPLOSION_STREAM, 0.55, Priority.MEDIUM, pitch)


func play_player_explosion() -> bool:
	return _play_short(&"player_explosion", PLAYER_EXPLOSION_STREAM, 0.80, Priority.HIGH)


func play_bridge_explosion() -> bool:
	return _play_short(&"bridge_explosion", BRIDGE_EXPLOSION_STREAM, 0.85, Priority.HIGH)


func play_fuel_explosion() -> bool:
	return _play_short(&"fuel_explosion", FUEL_EXPLOSION_STREAM, 0.65, Priority.MEDIUM)


func play_checkpoint() -> bool:
	return _play_short(&"checkpoint", CHECKPOINT_STREAM, 0.65, Priority.MEDIUM)


func play_extra_life() -> bool:
	return _play_short(&"extra_life", EXTRA_LIFE_STREAM, 0.70, Priority.MEDIUM)


func play_high_score() -> bool:
	if _high_score_played:
		return false
	var played: bool = _play_short(&"high_score", HIGH_SCORE_STREAM, 0.70, Priority.MEDIUM)
	_high_score_played = played
	return played


func play_game_over() -> bool:
	if _game_over_played:
		return false
	var played: bool = _play_short(&"game_over", GAME_OVER_STREAM, 0.85, Priority.HIGH, 1.0, true)
	_game_over_played = played
	return played


func play_menu_move() -> bool:
	return _play_dedicated(ui_player, &"menu_move", MENU_MOVE_STREAM, UI_BUS, 0.55, 1.0)


func play_menu_confirm() -> bool:
	return _play_dedicated(ui_player, &"menu_confirm", MENU_CONFIRM_STREAM, UI_BUS, 0.70, 1.0)


func start_engine(fade_in: bool = true) -> void:
	if not _gameplay_audio_enabled or not is_instance_valid(_player):
		return
	if _player.current_state != Player.State.ALIVE or engine_player.playing:
		return
	if _engine_tween != null:
		_engine_tween.kill()
	engine_player.pitch_scale = get_engine_target_pitch()
	engine_player.volume_db = -80.0 if fade_in else 0.0
	engine_player.play()
	_record_play(&"engine")
	if fade_in and engine_fade_duration > 0.0:
		_engine_tween = create_tween()
		_engine_tween.tween_property(engine_player, "volume_db", 0.0, engine_fade_duration)
	else:
		engine_player.volume_db = 0.0


func stop_engine() -> void:
	if _engine_tween != null:
		_engine_tween.kill()
	engine_player.stop()
	engine_player.volume_db = 0.0


func update_engine_pitch(delta: float = 0.0) -> float:
	var target_pitch: float = get_engine_target_pitch()
	if delta <= 0.0:
		engine_player.pitch_scale = target_pitch
	else:
		engine_player.pitch_scale = move_toward(engine_player.pitch_scale, target_pitch, engine_pitch_smoothing * delta)
	return engine_player.pitch_scale


func get_engine_target_pitch() -> float:
	if not is_instance_valid(_speed_controller):
		return 1.0
	var speed: float = _speed_controller.current_speed
	if speed <= _speed_controller.normal_speed:
		return lerpf(0.75, 1.0, inverse_lerp(
			_speed_controller.minimum_speed, _speed_controller.normal_speed, speed
		))
	return lerpf(1.0, 1.35, inverse_lerp(
		_speed_controller.normal_speed, _speed_controller.maximum_speed, speed
	))


func start_refueling() -> void:
	_refueling_active = true
	_refuel_remaining = 0.0
	alert_player.stop()


func stop_refueling() -> void:
	_refueling_active = false
	_refuel_remaining = 0.0
	refuel_player.stop()
	_warning_remaining = minf(_warning_remaining, 0.25)


func update_fuel_warning(fuel_ratio: float = -1.0) -> void:
	if not is_instance_valid(_fuel_controller):
		return
	var ratio: float = fuel_ratio if fuel_ratio >= 0.0 else _fuel_controller.get_fuel_ratio()
	var new_warning: FuelWarning = FuelWarning.NONE
	if ratio <= _fuel_controller.critical_fuel_ratio:
		new_warning = FuelWarning.CRITICAL
	elif ratio <= _fuel_controller.low_fuel_ratio:
		new_warning = FuelWarning.LOW
	if new_warning == _fuel_warning:
		return
	_fuel_warning = new_warning
	_warning_remaining = 0.0
	alert_player.stop()


func stop_gameplay_audio() -> void:
	_gameplay_audio_enabled = false
	stop_engine()
	stop_refueling()
	alert_player.stop()
	_warning_remaining = 0.0


func reset_for_new_game() -> void:
	_game_over_revision += 1
	_stop_short_effects()
	stop_gameplay_audio()
	_played_event_ids.clear()
	_high_score_played = false
	_game_over_played = false
	_fuel_warning = FuelWarning.NONE
	_gameplay_audio_enabled = true
	update_fuel_warning()
	start_engine(true)


func set_bus_volume_linear(bus_name: StringName, volume: float, persist: bool = true) -> bool:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return false
	AudioServer.set_bus_volume_db(bus_index, linear_to_db(clampf(volume, 0.0, 1.0)))
	if persist:
		save_settings()
	return true


func get_bus_volume_linear(bus_name: StringName) -> float:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(bus_index))


func set_bus_muted(bus_name: StringName, muted: bool, persist: bool = true) -> bool:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index < 0:
		return false
	AudioServer.set_bus_mute(bus_index, muted)
	if persist:
		save_settings()
	return true


func is_bus_muted(bus_name: StringName) -> bool:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	return bus_index >= 0 and AudioServer.is_bus_mute(bus_index)


func load_settings() -> void:
	var config: ConfigFile = ConfigFile.new()
	var has_saved_settings: bool = config.load(SETTINGS_PATH) == OK
	var saved_version: int = int(config.get_value("audio", "version", 1)) if has_saved_settings else SETTINGS_VERSION
	var migrated_legacy_engine: bool = false
	for bus_name: StringName in BUS_DEFAULTS:
		var key_prefix: String = String(bus_name).to_lower()
		var volume: float = float(config.get_value(
			"audio", key_prefix + "_volume", BUS_DEFAULTS[bus_name]
		)) if has_saved_settings else float(BUS_DEFAULTS[bus_name])
		if bus_name == ENGINE_BUS and saved_version < SETTINGS_VERSION and is_equal_approx(volume, 0.15):
			volume = float(BUS_DEFAULTS[ENGINE_BUS])
			migrated_legacy_engine = true
		var muted: bool = bool(config.get_value(
			"audio", key_prefix + "_muted", false
		)) if has_saved_settings else false
		set_bus_volume_linear(bus_name, volume, false)
		set_bus_muted(bus_name, muted, false)
	if migrated_legacy_engine:
		save_settings()


func save_settings() -> Error:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("audio", "version", SETTINGS_VERSION)
	for bus_name: StringName in BUS_DEFAULTS:
		var key_prefix: String = String(bus_name).to_lower()
		config.set_value("audio", key_prefix + "_volume", get_bus_volume_linear(bus_name))
		config.set_value("audio", key_prefix + "_muted", is_bus_muted(bus_name))
	return config.save(SETTINGS_PATH)


func restore_default_settings() -> Error:
	for bus_name: StringName in BUS_DEFAULTS:
		set_bus_volume_linear(bus_name, float(BUS_DEFAULTS[bus_name]), false)
		set_bus_muted(bus_name, false, false)
	return save_settings()


func get_default_bus_volume(bus_name: StringName) -> float:
	return float(BUS_DEFAULTS.get(bus_name, 1.0))


func get_active_short_effect_count() -> int:
	var now: int = Time.get_ticks_msec()
	var count: int = 0
	for pool_player: AudioStreamPlayer in _short_pool:
		if int(_pool_busy_until_msec.get(pool_player.get_instance_id(), 0)) > now:
			count += 1
	return count


func get_short_pool_size() -> int:
	return _short_pool.size()


func get_play_count(effect_name: StringName) -> int:
	return int(_play_counts.get(effect_name, 0))


func reset_play_telemetry() -> void:
	_play_counts.clear()


func _create_short_effect_pool() -> void:
	for index: int in range(maximum_short_effects):
		var pool_player: AudioStreamPlayer = AudioStreamPlayer.new()
		pool_player.name = "ShortEffect%02d" % (index + 1)
		pool_player.bus = POOL_BUS
		pool_player.finished.connect(_on_pool_player_finished.bind(pool_player))
		add_child(pool_player)
		_short_pool.append(pool_player)
		_pool_priorities[pool_player.get_instance_id()] = Priority.LOW
		_pool_busy_until_msec[pool_player.get_instance_id()] = 0


func _configure_continuous_streams() -> void:
	var engine_loop: AudioStreamWAV = ENGINE_STREAM.duplicate() as AudioStreamWAV
	if engine_loop != null:
		engine_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		engine_loop.loop_begin = 0
		engine_loop.loop_end = maxi(1, roundi(engine_loop.get_length() * float(engine_loop.mix_rate)))
		engine_player.stream = engine_loop
	else:
		engine_player.stream = ENGINE_STREAM
	engine_player.bus = ENGINE_BUS
	alert_player.bus = ALERTS_BUS
	refuel_player.bus = POOL_BUS
	ui_player.bus = UI_BUS


func _play_short(
	effect_name: StringName,
	stream: AudioStream,
	relative_volume: float,
	priority: Priority,
	pitch: float = 1.0,
	allow_when_stopped: bool = false,
	bus_name: StringName = POOL_BUS
) -> bool:
	if not _gameplay_audio_enabled and not allow_when_stopped and effect_name != &"player_explosion":
		return false
	var pool_player: AudioStreamPlayer = _select_pool_player(priority)
	if pool_player == null:
		return false
	pool_player.stop()
	pool_player.stream = stream
	pool_player.bus = bus_name
	pool_player.volume_db = linear_to_db(clampf(relative_volume, 0.0, 1.0))
	pool_player.pitch_scale = clampf(pitch, 0.5, 2.0)
	_pool_priorities[pool_player.get_instance_id()] = priority
	_pool_busy_until_msec[pool_player.get_instance_id()] = Time.get_ticks_msec() + ceili(
		stream.get_length() * 1000.0 / pool_player.pitch_scale
	)
	pool_player.play()
	_record_play(effect_name)
	return true


func _play_dedicated(
	dedicated_player: AudioStreamPlayer,
	effect_name: StringName,
	stream: AudioStream,
	bus_name: StringName,
	relative_volume: float,
	pitch: float
) -> bool:
	dedicated_player.stop()
	dedicated_player.stream = stream
	dedicated_player.bus = bus_name
	dedicated_player.volume_db = linear_to_db(clampf(relative_volume, 0.0, 1.0))
	dedicated_player.pitch_scale = pitch
	dedicated_player.play()
	_record_play(effect_name)
	return true


func _select_pool_player(priority: Priority) -> AudioStreamPlayer:
	var now: int = Time.get_ticks_msec()
	var preempt_candidate: AudioStreamPlayer
	var lowest_priority: int = Priority.HIGH + 1
	for pool_player: AudioStreamPlayer in _short_pool:
		var player_id: int = pool_player.get_instance_id()
		if int(_pool_busy_until_msec.get(player_id, 0)) <= now:
			return pool_player
		var current_priority: int = int(_pool_priorities.get(player_id, Priority.LOW))
		if current_priority < lowest_priority:
			lowest_priority = current_priority
			preempt_candidate = pool_player
	if preempt_candidate != null and int(priority) > lowest_priority:
		return preempt_candidate
	return null


func _update_engine_pitch(delta: float) -> void:
	if engine_player.playing:
		update_engine_pitch(delta)


func _update_refueling(delta: float) -> void:
	if not _gameplay_audio_enabled or not _refueling_active or not is_instance_valid(_fuel_controller):
		return
	if not _fuel_controller.is_refueling or _fuel_controller.get_fuel_ratio() >= 1.0:
		stop_refueling()
		return
	_refuel_remaining -= delta
	if _refuel_remaining > 0.0:
		return
	var pitch: float = lerpf(0.98, 1.08, _fuel_controller.get_fuel_ratio())
	_play_dedicated(refuel_player, &"refuel", REFUEL_STREAM, POOL_BUS, 0.28, pitch)
	_refuel_remaining = refuel_interval


func _update_warning_timer(delta: float) -> void:
	if not _gameplay_audio_enabled or _refueling_active or _fuel_warning == FuelWarning.NONE:
		return
	_warning_remaining -= delta
	if _warning_remaining > 0.0:
		return
	match _fuel_warning:
		FuelWarning.LOW:
			_play_dedicated(alert_player, &"low_fuel", LOW_FUEL_STREAM, ALERTS_BUS, 0.55, 1.0)
			_warning_remaining = low_fuel_interval
		FuelWarning.CRITICAL:
			_play_dedicated(alert_player, &"critical_fuel", CRITICAL_FUEL_STREAM, ALERTS_BUS, 0.78, 1.0)
			_warning_remaining = critical_fuel_interval


func _try_bind_current_game() -> void:
	var game: GameManager = get_tree().current_scene as GameManager
	if game != null and game.is_node_ready():
		bind_game(game)


func _connect_once(event_signal: Signal, callable: Callable) -> void:
	if not event_signal.is_connected(callable):
		event_signal.connect(callable)


func _mark_event_once(category: StringName, event_id: StringName) -> bool:
	if event_id.is_empty():
		return true
	var key: String = "%s:%s" % [category, event_id]
	if _played_event_ids.has(key):
		return false
	_played_event_ids[key] = true
	return true


func _record_play(effect_name: StringName) -> void:
	_play_counts[effect_name] = int(_play_counts.get(effect_name, 0)) + 1
	effect_played.emit(effect_name)


func _stop_short_effects() -> void:
	for pool_player: AudioStreamPlayer in _short_pool:
		pool_player.stop()
		_pool_busy_until_msec[pool_player.get_instance_id()] = 0


func _on_pool_player_finished(pool_player: AudioStreamPlayer) -> void:
	_pool_busy_until_msec[pool_player.get_instance_id()] = 0


func _on_projectile_created(_projectile: Bullet) -> void:
	play_shoot()


func _on_enemy_destroyed(event_id: StringName, enemy_type: StringName, _future_score: int) -> void:
	if _mark_event_once(&"enemy", event_id):
		play_enemy_explosion(enemy_type)


func _on_fuel_station_destroyed(event_id: StringName, _future_score: int) -> void:
	if _mark_event_once(&"fuel", event_id):
		stop_refueling()
		play_fuel_explosion()


func _on_bridge_destroyed(event_id: StringName, _future_score: int) -> void:
	if _mark_event_once(&"bridge", event_id):
		play_bridge_explosion()


func _on_player_destroyed() -> void:
	stop_gameplay_audio()
	play_player_explosion()


func _on_player_state_changed(new_state: Player.State) -> void:
	if new_state != Player.State.ALIVE:
		stop_engine()


func _on_fuel_changed(_current_fuel: float, fuel_ratio: float) -> void:
	update_fuel_warning(fuel_ratio)


func _on_gameplay_resumed() -> void:
	_gameplay_audio_enabled = true
	update_fuel_warning()
	start_engine(true)


func _on_notification_shown(kind: StringName) -> void:
	match kind:
		&"checkpoint": play_checkpoint()
		&"extra_life": play_extra_life()
		&"new_record": play_high_score()


func _on_game_over_started(
	_final_score: int,
	_high_score: int,
	_checkpoints_reached: int,
	_maximum_distance: float
) -> void:
	stop_gameplay_audio()
	_game_over_revision += 1
	var revision: int = _game_over_revision
	await get_tree().create_timer(0.25).timeout
	if revision == _game_over_revision and is_instance_valid(_bound_game):
		if _bound_game.game_state == GameManager.GameState.GAME_OVER:
			play_game_over()


func _on_new_game_started() -> void:
	reset_for_new_game()
