class_name DebugHUD
extends PanelContainer

## Displays temporary development metrics without owning gameplay state.

@export var debug_visible: bool = false
@export var allow_development_toggle: bool = true

@onready var metrics_label: Label = $Margin/Metrics


func _ready() -> void:
	set_debug_visible(debug_visible and OS.is_debug_build())


func _unhandled_input(event: InputEvent) -> void:
	if allow_development_toggle and OS.is_debug_build() and event.is_action_pressed("toggle_debug"):
		set_debug_visible(not debug_visible)
		get_viewport().set_input_as_handled()


func set_debug_visible(enabled: bool) -> void:
	debug_visible = enabled and OS.is_debug_build()
	visible = debug_visible


func is_debug_visible() -> bool:
	return debug_visible and visible


func update_metrics(
	speed: float,
	segment_count: int,
	distance: float,
	player_state: String,
	collision_count: int,
	projectile_count: int,
	maximum_projectiles: int,
	enemy_count: int,
	boat_count: int,
	helicopter_count: int,
	plane_count: int,
	destroyed_enemy_count: int,
	consumption_rate: float,
	fuel_station_count: int,
	distance_to_fuel_station: float,
	destroyed_fuel_stations: int,
	is_refueling: bool,
	destruction_cause: String,
	bridge_count: int,
	destroyed_bridges: int,
	distance_to_bridge: float,
	island_count: int,
	distance_to_island: float,
	checkpoint_id: String,
	checkpoint_distance: float,
	checkpoints_reached: int
) -> void:
	if not is_debug_visible():
		return

	metrics_label.text = "Estado: %s (%s)\nColisões: %d\nProjéteis: %d/%d\nInimigos: %d (B:%d H:%d A:%d)\nDestruídos: %d\nPostos: %d | destruídos: %d\nPróximo posto: %5.0f px\nPontes: %d | destruídas: %d | próxima: %5.0f px\nIlhas: %d | próxima: %5.0f px\nCheckpoint: %s | desde: %5.0f px | total: %d\nConsumo: %.2f/s | abastecendo: %s\nVelocidade: %3.0f px/s\nSegmentos: %d\nDistância: %6.0f px" % [
		player_state,
		destruction_cause,
		collision_count,
		projectile_count,
		maximum_projectiles,
		enemy_count,
		boat_count,
		helicopter_count,
		plane_count,
		destroyed_enemy_count,
		fuel_station_count,
		destroyed_fuel_stations,
		distance_to_fuel_station,
		bridge_count,
		destroyed_bridges,
		distance_to_bridge,
		island_count,
		distance_to_island,
		checkpoint_id,
		checkpoint_distance,
		checkpoints_reached,
		consumption_rate,
		"SIM" if is_refueling else "NÃO",
		speed,
		segment_count,
		distance,
	]
