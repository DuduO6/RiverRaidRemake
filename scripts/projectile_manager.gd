class_name ProjectileManager
extends Node2D

## Handles shooting input, cadence and the bounded collection of projectiles.

signal projectile_created(projectile: Bullet)

@export var bullet_scene: PackedScene = preload("res://scenes/bullet.tscn")
@export var player_path: NodePath
@export_range(0.0, 3000.0, 10.0) var projectile_speed: float = 900.0
@export_range(0.01, 5.0, 0.01) var shot_interval: float = 0.25
@export_range(1, 32, 1) var maximum_projectiles: int = 6

var active_projectile_count: int:
	get:
		return _active_projectiles.size()

var input_enabled: bool = true

@onready var player: Player = get_node(player_path) as Player
@onready var muzzle: Marker2D = player.get_node("Muzzle") as Marker2D

var _active_projectiles: Array[Bullet] = []
var _cooldown_remaining: float = 0.0


func _ready() -> void:
	player.destroyed.connect(clear_projectiles)


func _physics_process(delta: float) -> void:
	if not input_enabled:
		return
	_cooldown_remaining = maxf(_cooldown_remaining - delta, 0.0)
	if Input.is_action_pressed("shoot"):
		try_shoot()


func try_shoot() -> bool:
	if player.current_state != Player.State.ALIVE:
		return false
	if _cooldown_remaining > 0.0:
		return false
	if active_projectile_count >= maximum_projectiles:
		return false

	var projectile: Bullet = bullet_scene.instantiate() as Bullet
	assert(projectile != null, "bullet_scene must instantiate a Bullet")
	add_child(projectile)
	projectile.finished.connect(_on_projectile_finished)
	_active_projectiles.append(projectile)
	projectile.launch(muzzle.global_position, projectile_speed)
	_cooldown_remaining = shot_interval
	projectile_created.emit(projectile)
	return true


func clear_projectiles() -> void:
	var projectiles_to_clear: Array[Bullet] = _active_projectiles.duplicate()
	for projectile: Bullet in projectiles_to_clear:
		projectile.deactivate()
	_active_projectiles.clear()
	_cooldown_remaining = 0.0


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		clear_projectiles()


func _on_projectile_finished(projectile: Bullet) -> void:
	_active_projectiles.erase(projectile)
