class_name GameManager
extends Node2D

## Coordinates the flight speed, world scrolling and temporary debug metrics.
## Gameplay-specific responsibilities remain in their dedicated components.

signal game_over_started(
	final_score: int,
	high_score: int,
	checkpoints_reached: int,
	maximum_distance: float
)
signal new_game_started
signal gameplay_resumed

enum GameState {
	RUNNING,
	RESPAWNING,
	GAME_OVER,
}

@onready var speed_controller: SpeedController = $SpeedController
@onready var fuel_controller: FuelController = $FuelController
@onready var river_generator: RiverGenerator = $World
@onready var player: Player = $Player
@onready var projectile_manager: ProjectileManager = $Projectiles
@onready var enemy_manager: EnemyManager = $Enemies
@onready var fuel_manager: FuelManager = $FuelStations
@onready var bridge_manager: BridgeManager = $Bridges
@onready var island_manager: IslandManager = $Islands
@onready var checkpoint_manager: CheckpointManager = $CheckpointManager
@onready var score_manager: ScoreManager = $ScoreManager
@onready var life_manager: LifeManager = $LifeManager
@onready var high_score_manager: HighScoreManager = $HighScoreManager
@onready var difficulty_manager: DifficultyManager = $DifficultyManager
@onready var debug_hud: DebugHUD = $UI/DebugHUD

@export_range(0.0, 10.0, 0.1) var respawn_delay: float = 1.5

var distance_traveled: float = 0.0
var collision_count: int = 0
var maximum_distance_reached: float = 0.0
var game_state: GameState = GameState.RUNNING

var _world_scrolling: bool = true
var _respawn_in_progress: bool = false
var _resize_revision: int = 0


func _ready() -> void:
	player.destroyed.connect(_on_player_destroyed)
	fuel_controller.fuel_depleted.connect(_on_fuel_depleted)
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_ensure_player_is_inside_river()
	call_deferred("_arm_initial_player_collision")
	_update_debug_hud()


func _arm_initial_player_collision() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	_ensure_player_is_inside_river()
	if player.current_state == Player.State.ALIVE:
		player.set_collision_enabled(true)


func _physics_process(delta: float) -> void:
	if _world_scrolling:
		var flight_speed: float = speed_controller.current_speed
		river_generator.advance(flight_speed, delta)
		distance_traveled += flight_speed * delta
		maximum_distance_reached = maxf(maximum_distance_reached, distance_traveled)
	_update_debug_hud()


func _on_player_destroyed() -> void:
	if _respawn_in_progress or game_state != GameState.RUNNING:
		return

	_respawn_in_progress = true
	game_state = GameState.RESPAWNING
	if player.last_destruction_cause == Player.DestructionCause.COLLISION:
		collision_count += 1
	life_manager.lose_life()
	_set_gameplay_systems_enabled(false)
	_update_debug_hud()
	if life_manager.remaining_lives <= 0:
		_enter_game_over()
		return

	await get_tree().create_timer(respawn_delay).timeout
	if game_state != GameState.RESPAWNING:
		return
	player.begin_respawn()
	_update_debug_hud()
	await get_tree().physics_frame
	distance_traveled = checkpoint_manager.restore_last_checkpoint()
	await get_tree().physics_frame

	var safe_x: float = river_generator.get_safe_x_for_body(
		player.global_position.y,
		player.get_collision_half_size(),
		player.respawn_clearance
	)
	player.place_for_respawn(safe_x)
	enemy_manager.clear_enemies_near(player.global_position)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.complete_respawn()
	fuel_controller.reset_fuel()
	speed_controller.reset_to_normal()
	_set_gameplay_systems_enabled(true)
	_respawn_in_progress = false
	game_state = GameState.RUNNING
	gameplay_resumed.emit()
	_update_debug_hud()


func start_new_game() -> void:
	_set_gameplay_systems_enabled(false)
	_respawn_in_progress = false
	distance_traveled = checkpoint_manager.reset_for_new_game()
	maximum_distance_reached = 0.0
	collision_count = 0
	enemy_manager.reset_for_new_game()
	fuel_manager.reset_for_new_game()
	bridge_manager.reset_for_new_game()
	score_manager.reset_for_new_game()
	life_manager.reset_for_new_game()
	difficulty_manager.reset_for_new_game()
	fuel_controller.reset_fuel()
	speed_controller.reset_to_normal()
	var safe_x: float = river_generator.get_safe_x_for_body(
		player.global_position.y,
		player.get_collision_half_size(),
		player.respawn_clearance
	)
	player.reset_for_new_game(safe_x)
	game_state = GameState.RUNNING
	_set_gameplay_systems_enabled(true)
	new_game_started.emit()
	_update_debug_hud()


func request_quit() -> void:
	high_score_manager.save_high_score()
	get_tree().quit()


func return_to_main_menu() -> void:
	high_score_manager.save_high_score()
	var audio_manager: Variant = get_node_or_null("/root/AudioManager")
	if audio_manager != null:
		audio_manager.stop_gameplay_audio()
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")


func get_game_state_name() -> String:
	return GameState.keys()[game_state]


func _enter_game_over() -> void:
	game_state = GameState.GAME_OVER
	_respawn_in_progress = false
	_set_gameplay_systems_enabled(false)
	high_score_manager.record_score(score_manager.current_score)
	high_score_manager.save_high_score()
	game_over_started.emit(
		score_manager.current_score,
		high_score_manager.high_score,
		checkpoint_manager.checkpoints_reached,
		maximum_distance_reached
	)
	_update_debug_hud()


func _set_gameplay_systems_enabled(enabled: bool) -> void:
	_world_scrolling = enabled
	speed_controller.set_input_enabled(enabled)
	projectile_manager.set_input_enabled(enabled)
	enemy_manager.set_simulation_enabled(enabled)
	fuel_controller.set_simulation_enabled(enabled)
	fuel_manager.set_simulation_enabled(enabled)
	bridge_manager.set_simulation_enabled(enabled)
	island_manager.set_simulation_enabled(enabled)


func _update_debug_hud() -> void:
	if not debug_hud.is_debug_visible():
		return
	debug_hud.update_metrics(
		speed_controller.current_speed if _world_scrolling else 0.0,
		river_generator.active_segment_count,
		distance_traveled,
		player.get_state_name(),
		collision_count,
		projectile_manager.active_projectile_count,
		projectile_manager.maximum_projectiles,
		enemy_manager.active_enemy_count,
		enemy_manager.boat_count,
		enemy_manager.helicopter_count,
		enemy_manager.plane_count,
		enemy_manager.total_destroyed,
		fuel_controller.current_consumption_rate,
		fuel_manager.active_station_count,
		fuel_manager.distance_until_next_generation,
		fuel_manager.total_destroyed,
		fuel_controller.is_refueling,
		player.get_destruction_cause_name(),
		bridge_manager.active_bridge_count,
		bridge_manager.total_destroyed,
		bridge_manager.distance_until_next_generation,
		island_manager.active_island_count,
		island_manager.distance_until_next_generation,
		String(checkpoint_manager.current_checkpoint_id),
		checkpoint_manager.distance_from_checkpoint(distance_traveled),
		checkpoint_manager.checkpoints_reached
	)


func _on_fuel_depleted() -> void:
	if player.current_state == Player.State.ALIVE:
		player.destroy(Player.DestructionCause.FUEL_DEPLETION)


func _on_viewport_size_changed() -> void:
	_resize_revision += 1
	if player.current_state == Player.State.ALIVE:
		player.set_collision_enabled(false)
	call_deferred("_stabilize_player_after_resize", _resize_revision)


func _stabilize_player_after_resize(revision: int) -> void:
	if revision != _resize_revision:
		return
	_ensure_player_is_inside_river()
	enemy_manager.revalidate_after_resize()
	fuel_manager.revalidate_after_resize()
	bridge_manager.revalidate_after_resize()
	island_manager.revalidate_after_resize()
	enemy_manager.clear_enemies_near(player.global_position)
	await get_tree().physics_frame
	if revision != _resize_revision:
		return
	if player.current_state == Player.State.ALIVE:
		player.set_collision_enabled(true)


func _ensure_player_is_inside_river() -> void:
	if player.current_state != Player.State.ALIVE:
		return

	var half_size: Vector2 = player.get_collision_half_size()
	if river_generator.is_body_safe_at(
		player.global_position.x,
		player.global_position.y,
		half_size,
		player.respawn_clearance
	):
		return

	player.global_position.x = river_generator.get_safe_x_for_body(
		player.global_position.y,
		half_size,
		player.respawn_clearance
	)
