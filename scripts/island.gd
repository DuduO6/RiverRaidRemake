class_name Island
extends Area2D

## Procedural land obstacle sharing geometry between textured visual and physics.

signal removed(island: Island)

@export var land_color: Color = Color(0.16, 0.46, 0.16, 1.0)
@export_range(0.0, 500.0, 1.0) var discard_margin: float = 220.0
@export_range(0.25, 4.0, 0.05) var terrain_texture_scale: float = 1.0
@export_range(16.0, 28.0, 1.0) var shoreline_width: float = 28.0
@export_range(0.2, 0.6, 0.05) var shoreline_water_fraction: float = 0.4

@onready var land: Polygon2D = $Visual/Land
@onready var shoreline: MeshInstance2D = $Visual/Shoreline
@onready var decorations: Array[Sprite2D] = [
	$Visual/Decorations/Decoration0 as Sprite2D,
	$Visual/Decorations/Decoration1 as Sprite2D,
]
@onready var collision_polygon: CollisionPolygon2D = $CollisionPolygon2D

var reference_width: float = 0.0
var reference_length: float = 0.0
var shape_seed: int = 0
var actual_width: float = 0.0
var actual_length: float = 0.0

var _removal_requested: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func configure(width: float, length: float, seed_value: int, dimension_scale: float) -> void:
	reference_width = width
	reference_length = length
	shape_seed = seed_value
	actual_width = width * dimension_scale
	actual_length = length * dimension_scale
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = shape_seed
	var half_length: float = actual_length * 0.5
	var points_left: Array[Vector2] = []
	var points_right: Array[Vector2] = []
	for index: int in range(7):
		var ratio: float = float(index) / 6.0
		var y: float = lerpf(-half_length, half_length, ratio)
		var end_factor: float = 0.42 if index == 0 or index == 6 else rng.randf_range(0.76, 1.0)
		var half_width: float = actual_width * 0.5 * end_factor
		var center_offset: float = rng.randf_range(-actual_width * 0.07, actual_width * 0.07)
		points_left.append(Vector2(center_offset - half_width, y))
		points_right.append(Vector2(center_offset + half_width, y))
	var polygon_points: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points_left:
		polygon_points.append(point)
	points_right.reverse()
	for point: Vector2 in points_right:
		polygon_points.append(point)
	land.polygon = polygon_points
	land.color = Color.WHITE
	land.uv = _build_land_uvs(polygon_points)
	_build_shoreline_mesh(polygon_points)
	_update_decorations(rng, polygon_points)
	collision_polygon.polygon = polygon_points


func advance(scroll_speed: float, delta: float) -> void:
	global_position.y += maxf(scroll_speed, 0.0) * delta


func get_blocked_x_interval_at_y(global_y: float, half_size: Vector2, clearance: float) -> Vector2:
	var vertical_extent: float = actual_length * 0.5 + half_size.y + clearance
	if absf(global_y - global_position.y) > vertical_extent:
		return Vector2(1.0, 0.0)
	var expansion: float = half_size.x + clearance
	return Vector2(
		global_position.x - actual_width * 0.5 - expansion,
		global_position.x + actual_width * 0.5 + expansion
	)


func get_occupancy_rect() -> Rect2:
	return Rect2(
		global_position - Vector2(actual_width, actual_length) * 0.5,
		Vector2(actual_width, actual_length)
	)


func should_be_discarded() -> bool:
	var margin: float = GameDimensions.scale_reference_width(
		discard_margin, GameDimensions.viewport_size(self)
	)
	return global_position.y - actual_length * 0.5 > GameDimensions.viewport_size(self).y + margin


func remove_from_play() -> void:
	if _removal_requested:
		return
	_removal_requested = true
	removed.emit(self)
	queue_free()


func _on_body_entered(body: Node2D) -> void:
	var player: Player = body as Player
	if player != null:
		player.destroy()


func _build_land_uvs(points: PackedVector2Array) -> PackedVector2Array:
	var safe_scale: float = maxf(terrain_texture_scale, 0.01)
	var result: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in points:
		result.append((global_position + point) / safe_scale)
	return result


func _build_shoreline_mesh(points: PackedVector2Array) -> void:
	if points.size() < 3:
		shoreline.mesh = null
		return
	var centroid: Vector2 = Vector2.ZERO
	for point: Vector2 in points:
		centroid += point
	centroid /= float(points.size())
	var distances: PackedFloat32Array = PackedFloat32Array([0.0])
	var perimeter: float = 0.0
	for index: int in range(points.size()):
		perimeter += points[index].distance_to(points[(index + 1) % points.size()])
		distances.append(perimeter)
	var repeat_count: int = maxi(roundi(perimeter / 128.0), 1)
	var land_depth: float = shoreline_width * (1.0 - shoreline_water_fraction)
	var water_depth: float = shoreline_width * shoreline_water_fraction
	var vertices: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	for index: int in range(points.size() + 1):
		var point_index: int = index % points.size()
		var point: Vector2 = points[point_index]
		var outward: Vector2 = (point - centroid).normalized()
		var inner_point: Vector2 = point - outward * land_depth
		var outer_point: Vector2 = point + outward * water_depth
		vertices.append(Vector3(inner_point.x, inner_point.y, 0.0))
		vertices.append(Vector3(outer_point.x, outer_point.y, 0.0))
		var longitudinal_uv: float = distances[index] / maxf(perimeter, 1.0) * float(repeat_count)
		uvs.append(Vector2(longitudinal_uv, 0.0))
		uvs.append(Vector2(longitudinal_uv, 1.0))
	var indices: PackedInt32Array = PackedInt32Array()
	for index: int in range(points.size()):
		var inner: int = index * 2
		var outer: int = inner + 1
		var next_inner: int = inner + 2
		var next_outer: int = inner + 3
		indices.append_array(PackedInt32Array([
			inner, outer, next_outer,
			inner, next_outer, next_inner,
		]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var array_mesh: ArrayMesh = ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	shoreline.mesh = array_mesh


func _update_decorations(rng: RandomNumberGenerator, points: PackedVector2Array) -> void:
	for index: int in range(decorations.size()):
		var decoration: Sprite2D = decorations[index]
		decoration.hide()
		for attempt: int in range(12):
			var candidate: Vector2 = Vector2(
				rng.randf_range(-actual_width * 0.32, actual_width * 0.32),
				rng.randf_range(-actual_length * 0.34, actual_length * 0.34)
			)
			if not Geometry2D.is_point_in_polygon(candidate, points):
				continue
			decoration.position = candidate
			decoration.flip_h = rng.randf() < 0.5
			decoration.show()
			break
