class_name RiverSegment
extends Node2D

## Renders one reusable textured river slice and keeps physics geometry untouched.

signal player_touched_bank(player: Player)

@export var water_color: Color = Color(0.035, 0.31, 0.62, 1.0)
@export var bank_color: Color = Color(0.12, 0.42, 0.14, 1.0)
@export_range(0.25, 4.0, 0.05) var terrain_texture_scale: float = 1.0
@export_range(0.25, 4.0, 0.05) var water_texture_scale: float = 1.0
@export_range(16.0, 28.0, 1.0) var shoreline_width: float = 28.0
@export_range(0.2, 0.6, 0.05) var shoreline_water_fraction: float = 0.4
@export_range(0.0, 2.0, 0.05) var water_current_intensity: float = 0.65
@export_range(0.0, 20.0, 0.25) var water_animation_speed: float = 5.0
@export_range(0.25, 4.0, 0.05) var water_wave_frequency: float = 1.0
@export_range(0.0, 0.5, 0.01) var water_detail_opacity: float = 0.16

@onready var water: Polygon2D = $Water
@onready var left_bank: Polygon2D = $LeftBank
@onready var right_bank: Polygon2D = $RightBank
@onready var left_shoreline: Polygon2D = $Shorelines/Left
@onready var right_shoreline: Polygon2D = $Shorelines/Right
@onready var decorations: Array[Sprite2D] = [
	$Decorations/Decoration0 as Sprite2D,
	$Decorations/Decoration1 as Sprite2D,
	$Decorations/Decoration2 as Sprite2D,
]
@onready var left_bank_area: Area2D = $LeftBankArea
@onready var right_bank_area: Area2D = $RightBankArea
@onready var left_bank_collision: CollisionPolygon2D = $LeftBankArea/CollisionPolygon2D
@onready var right_bank_collision: CollisionPolygon2D = $RightBankArea/CollisionPolygon2D

var top_center: float
var top_width: float
var bottom_center: float
var bottom_width: float
var height: float
var terrain_texture_v_top: float = 0.0
var terrain_texture_v_bottom: float = 0.0
var left_texture_v_top: float = 0.0
var left_texture_v_bottom: float = 0.0
var right_texture_v_top: float = 0.0
var right_texture_v_bottom: float = 0.0
var visual_seed: int = 0

const DECORATION_TEXTURES: Array[Texture2D] = [
	preload("res://assets/processed/terrain/vegetation/grass_tuft.png"),
	preload("res://assets/processed/terrain/vegetation/flowers.png"),
	preload("res://assets/processed/terrain/decorations/rock.png"),
]


func _ready() -> void:
	left_bank_area.body_entered.connect(_on_bank_body_entered)
	right_bank_area.body_entered.connect(_on_bank_body_entered)
	_configure_water_material()


func configure(
	new_top_center: float,
	new_top_width: float,
	new_bottom_center: float,
	new_bottom_width: float,
	new_height: float,
	viewport_width: float,
	new_terrain_texture_v_top: float = 0.0,
	new_left_texture_v_top: float = 0.0,
	new_right_texture_v_top: float = 0.0,
	new_visual_seed: int = 0
) -> void:
	top_center = new_top_center
	top_width = new_top_width
	bottom_center = new_bottom_center
	bottom_width = new_bottom_width
	height = new_height
	terrain_texture_v_top = new_terrain_texture_v_top
	left_texture_v_top = new_left_texture_v_top
	right_texture_v_top = new_right_texture_v_top
	visual_seed = new_visual_seed

	var top_left: float = top_center - top_width * 0.5
	var top_right: float = top_center + top_width * 0.5
	var bottom_left: float = bottom_center - bottom_width * 0.5
	var bottom_right: float = bottom_center + bottom_width * 0.5
	terrain_texture_v_bottom = terrain_texture_v_top + height
	left_texture_v_bottom = left_texture_v_top + Vector2(top_left, 0.0).distance_to(
		Vector2(bottom_left, height)
	)
	right_texture_v_bottom = right_texture_v_top + Vector2(top_right, 0.0).distance_to(
		Vector2(bottom_right, height)
	)

	var water_points: PackedVector2Array = PackedVector2Array([
		Vector2(top_left, 0.0),
		Vector2(top_right, 0.0),
		Vector2(bottom_right, height),
		Vector2(bottom_left, height),
	])
	var left_bank_points: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(top_left, 0.0),
		Vector2(bottom_left, height),
		Vector2(0.0, height),
	])
	var right_bank_points: PackedVector2Array = PackedVector2Array([
		Vector2(top_right, 0.0),
		Vector2(viewport_width, 0.0),
		Vector2(viewport_width, height),
		Vector2(bottom_right, height),
	])

	water.polygon = water_points
	left_bank.polygon = left_bank_points
	right_bank.polygon = right_bank_points
	left_bank_collision.polygon = left_bank_points
	right_bank_collision.polygon = right_bank_points

	water.color = Color.WHITE
	left_bank.color = Color.WHITE
	right_bank.color = Color.WHITE
	water.uv = _build_uvs(water_points, terrain_texture_v_top, terrain_texture_v_bottom, water_texture_scale)
	left_bank.uv = _build_uvs(left_bank_points, terrain_texture_v_top, terrain_texture_v_bottom, terrain_texture_scale)
	right_bank.uv = _build_uvs(right_bank_points, terrain_texture_v_top, terrain_texture_v_bottom, terrain_texture_scale)
	_configure_shoreline(
		left_shoreline,
		top_left,
		bottom_left,
		true,
		left_texture_v_top,
		left_texture_v_bottom
	)
	_configure_shoreline(
		right_shoreline,
		top_right,
		bottom_right,
		false,
		right_texture_v_top,
		right_texture_v_bottom
	)
	_update_decorations(viewport_width, top_left, top_right, bottom_left, bottom_right)


func shift_texture_coordinates(amount: float) -> void:
	terrain_texture_v_top += amount
	terrain_texture_v_bottom += amount
	left_texture_v_top += amount
	left_texture_v_bottom += amount
	right_texture_v_top += amount
	right_texture_v_bottom += amount
	var viewport_width: float = GameDimensions.viewport_size(self).x
	configure(
		top_center,
		top_width,
		bottom_center,
		bottom_width,
		height,
		viewport_width,
		terrain_texture_v_top,
		left_texture_v_top,
		right_texture_v_top,
		visual_seed
	)


func get_visual_boundary_at_top(is_left: bool) -> Vector2:
	var boundary_x: float = top_center + (-top_width if is_left else top_width) * 0.5
	return Vector2(boundary_x, global_position.y)


func get_visual_boundary_at_bottom(is_left: bool) -> Vector2:
	var boundary_x: float = bottom_center + (-bottom_width if is_left else bottom_width) * 0.5
	return Vector2(boundary_x, global_position.y + height)


func get_river_bounds_at_global_y(global_y: float) -> Vector2:
	var local_y: float = clampf(global_y - global_position.y, 0.0, height)
	var weight: float = local_y / height if height > 0.0 else 0.0
	var center: float = lerpf(top_center, bottom_center, weight)
	var width: float = lerpf(top_width, bottom_width, weight)
	return Vector2(center - width * 0.5, center + width * 0.5)


func contains_global_y(global_y: float) -> bool:
	return global_y >= global_position.y and global_y <= global_position.y + height


func _build_uvs(
	points: PackedVector2Array,
	top_v: float,
	bottom_v: float,
	scale_factor: float
) -> PackedVector2Array:
	var safe_scale: float = maxf(scale_factor, 0.01)
	return PackedVector2Array([
		Vector2(points[0].x, top_v) / safe_scale,
		Vector2(points[1].x, top_v) / safe_scale,
		Vector2(points[2].x, bottom_v) / safe_scale,
		Vector2(points[3].x, bottom_v) / safe_scale,
	])


func _configure_shoreline(
	shoreline: Polygon2D,
	top_x: float,
	bottom_x: float,
	is_left: bool,
	top_v: float,
	bottom_v: float
) -> void:
	var water_depth: float = shoreline_width * shoreline_water_fraction
	var land_depth: float = shoreline_width - water_depth
	var first_x: float = top_x - land_depth if is_left else top_x - water_depth
	var second_x: float = top_x + water_depth if is_left else top_x + land_depth
	var third_x: float = bottom_x + water_depth if is_left else bottom_x + land_depth
	var fourth_x: float = bottom_x - land_depth if is_left else bottom_x - water_depth
	shoreline.polygon = PackedVector2Array([
		Vector2(first_x, -0.5),
		Vector2(second_x, -0.5),
		Vector2(third_x, height + 0.5),
		Vector2(fourth_x, height + 0.5),
	])
	shoreline.uv = PackedVector2Array([
		Vector2(0.0, top_v),
		Vector2(32.0, top_v),
		Vector2(32.0, bottom_v),
		Vector2(0.0, bottom_v),
	])


func _configure_water_material() -> void:
	var shader_material: ShaderMaterial = water.material as ShaderMaterial
	if shader_material == null:
		return
	shader_material.set_shader_parameter("current_intensity", water_current_intensity)
	shader_material.set_shader_parameter("animation_speed", water_animation_speed)
	shader_material.set_shader_parameter("wave_frequency", water_wave_frequency)
	shader_material.set_shader_parameter("detail_opacity", water_detail_opacity)


func _update_decorations(
	viewport_width: float,
	top_left: float,
	top_right: float,
	bottom_left: float,
	bottom_right: float
) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = visual_seed
	for index: int in range(decorations.size()):
		var decoration: Sprite2D = decorations[index]
		decoration.hide()
		var y: float = rng.randf_range(20.0, maxf(height - 20.0, 20.0))
		var ratio: float = y / height if height > 0.0 else 0.0
		var river_left: float = lerpf(top_left, bottom_left, ratio)
		var river_right: float = lerpf(top_right, bottom_right, ratio)
		var use_left: bool = rng.randf() < 0.5
		var minimum_x: float = 32.0
		var maximum_x: float = river_left - shoreline_width - 32.0
		if not use_left:
			minimum_x = river_right + shoreline_width + 32.0
			maximum_x = viewport_width - 32.0
		if minimum_x >= maximum_x:
			continue
		decoration.texture = DECORATION_TEXTURES[rng.randi_range(0, DECORATION_TEXTURES.size() - 1)]
		decoration.position = Vector2(rng.randf_range(minimum_x, maximum_x), y)
		decoration.flip_h = rng.randf() < 0.5
		decoration.show()


func _on_bank_body_entered(body: Node2D) -> void:
	var player: Player = body as Player
	if player == null:
		return
	player_touched_bank.emit(player)
	player.destroy()
