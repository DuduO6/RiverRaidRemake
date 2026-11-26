class_name RiverGenerator
extends Node2D

## Builds a continuous river, scrolls it and recycles off-screen segments.
## Boundary targets change gradually so adjacent segments always share an edge.

const TEXTURE_COORDINATE_WRAP: float = 113664.0

@export var segment_scene: PackedScene = preload("res://scenes/river_segment.tscn")
@export_range(64.0, 320.0, 1.0) var segment_height: float = 135.0
@export_range(300.0, 1500.0, 1.0) var minimum_river_width: float = 600.0
@export_range(300.0, 1500.0, 1.0) var maximum_river_width: float = 1300.0
@export_range(1.0, 200.0, 1.0) var maximum_center_change: float = 75.0
@export_range(1.0, 200.0, 1.0) var maximum_width_change: float = 100.0
@export_range(0.0, 300.0, 1.0) var minimum_bank_width: float = 120.0
@export_range(200.0, 1600.0, 10.0) var generation_buffer_height: float = 800.0
@export var generation_seed: int = 0

var active_segment_count: int:
	get:
		return _active_segments.size()

var _active_segments: Array[RiverSegment] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _viewport_width: float
var _viewport_height: float
var _dimension_scale: float = 1.0
var _effective_segment_height: float
var _top_center: float
var _top_width: float
var _target_center: float
var _target_width: float
var _steps_to_target: int = 0
var _navigation_obstacles: Dictionary = {}
var _resize_revision: int = 0
var _next_visual_sequence: int = 0


func _ready() -> void:
	_configure_random_generator()
	_cache_viewport_size()
	_create_initial_segments()
	get_viewport().size_changed.connect(_on_viewport_size_changed)


func advance(scroll_speed: float, delta: float) -> void:
	var displacement: float = maxf(scroll_speed, 0.0) * delta
	for segment: RiverSegment in _active_segments:
		segment.position.y += displacement

	_recycle_segments_below_viewport()


func get_river_bounds_at_y(global_y: float) -> Vector2:
	for segment: RiverSegment in _active_segments:
		if segment.contains_global_y(global_y):
			return segment.get_river_bounds_at_global_y(global_y)

	var fallback_half_width: float = _scaled_width(minimum_river_width) * 0.5
	return Vector2(
		_viewport_width * 0.5 - fallback_half_width,
		_viewport_width * 0.5 + fallback_half_width
	)


func get_safe_x_at_y(global_y: float, required_half_width: float) -> float:
	var bounds: Vector2 = get_river_bounds_at_y(global_y)
	var safe_left: float = bounds.x + required_half_width
	var safe_right: float = bounds.y - required_half_width
	if safe_left <= safe_right:
		return (safe_left + safe_right) * 0.5
	return (bounds.x + bounds.y) * 0.5


func get_safe_x_for_body(global_y: float, half_size: Vector2, clearance: float) -> float:
	var intervals: Array[Vector2] = get_navigable_x_intervals(global_y, half_size, clearance)
	if not intervals.is_empty():
		var widest: Vector2 = _get_widest_interval(intervals)
		return (widest.x + widest.y) * 0.5

	return get_safe_x_at_y(global_y, half_size.x + clearance)


func is_body_safe_at(global_x: float, global_y: float, half_size: Vector2, clearance: float) -> bool:
	for interval: Vector2 in get_navigable_x_intervals(global_y, half_size, clearance):
		if global_x >= interval.x and global_x <= interval.y:
			return true
	return false


func get_navigable_x_interval(global_y: float, half_size: Vector2, clearance: float = 0.0) -> Vector2:
	var intervals: Array[Vector2] = get_navigable_x_intervals(global_y, half_size, clearance)
	return _get_widest_interval(intervals) if not intervals.is_empty() else Vector2(1.0, 0.0)


func get_navigable_x_intervals(
	global_y: float,
	half_size: Vector2,
	clearance: float = 0.0
) -> Array[Vector2]:
	var base_interval: Vector2 = _get_safe_horizontal_interval(global_y, half_size, clearance)
	var intervals: Array[Vector2] = []
	if base_interval.x > base_interval.y:
		return intervals
	intervals.append(base_interval)
	_cleanup_navigation_obstacles()
	for obstacle_reference: WeakRef in _navigation_obstacles.values():
		var obstacle: Node = obstacle_reference.get_ref() as Node
		if obstacle == null or not obstacle.has_method("get_blocked_x_interval_at_y"):
			continue
		var blocked: Vector2 = obstacle.call(
			"get_blocked_x_interval_at_y", global_y, half_size, clearance
		) as Vector2
		if blocked.x > blocked.y:
			continue
		intervals = _subtract_interval(intervals, blocked)
	return intervals


func get_base_navigable_x_interval(
	global_y: float,
	half_size: Vector2,
	clearance: float = 0.0
) -> Vector2:
	return _get_safe_horizontal_interval(global_y, half_size, clearance)


func register_navigation_obstacle(obstacle: Node) -> void:
	if obstacle != null:
		_navigation_obstacles[obstacle.get_instance_id()] = weakref(obstacle)


func unregister_navigation_obstacle(obstacle: Node) -> void:
	if obstacle != null:
		_navigation_obstacles.erase(obstacle.get_instance_id())


func capture_checkpoint_state() -> Dictionary:
	var segment_states: Array[Dictionary] = []
	for segment: RiverSegment in _active_segments:
		segment_states.append({
			"position_y": segment.position.y,
			"top_center": segment.top_center,
			"top_width": segment.top_width,
			"bottom_center": segment.bottom_center,
			"bottom_width": segment.bottom_width,
			"height": segment.height,
			"terrain_texture_v_top": segment.terrain_texture_v_top,
			"left_texture_v_top": segment.left_texture_v_top,
			"right_texture_v_top": segment.right_texture_v_top,
			"visual_seed": segment.visual_seed,
		})
	return {
		"viewport_size": Vector2(_viewport_width, _viewport_height),
		"rng_state": _rng.state,
		"top_center": _top_center,
		"top_width": _top_width,
		"target_center": _target_center,
		"target_width": _target_width,
		"steps_to_target": _steps_to_target,
		"next_visual_sequence": _next_visual_sequence,
		"segments": segment_states,
	}


func restore_checkpoint_state(state: Dictionary) -> void:
	for segment: RiverSegment in _active_segments:
		segment.free()
	_active_segments.clear()
	_cache_viewport_size()
	var saved_viewport: Vector2 = state.get("viewport_size", GameDimensions.REFERENCE_SIZE)
	var x_scale: float = _viewport_width / maxf(saved_viewport.x, 1.0)
	var y_scale: float = _viewport_height / maxf(saved_viewport.y, 1.0)
	for segment_state: Dictionary in state.get("segments", []):
		var segment: RiverSegment = _instantiate_segment()
		segment.position = Vector2(0.0, float(segment_state["position_y"]) * y_scale)
		segment.configure(
			float(segment_state["top_center"]) * x_scale,
			float(segment_state["top_width"]) * x_scale,
			float(segment_state["bottom_center"]) * x_scale,
			float(segment_state["bottom_width"]) * x_scale,
			float(segment_state["height"]) * y_scale,
			_viewport_width,
			float(segment_state.get("terrain_texture_v_top", 0.0)) * y_scale,
			float(segment_state.get("left_texture_v_top", 0.0)) * y_scale,
			float(segment_state.get("right_texture_v_top", 0.0)) * y_scale,
			int(segment_state.get("visual_seed", 0))
		)
		_active_segments.append(segment)
	_rng.state = int(state.get("rng_state", _rng.state))
	_top_center = float(state.get("top_center", _viewport_width * 0.5)) * x_scale
	_top_width = float(state.get("top_width", _scaled_width(minimum_river_width))) * x_scale
	_target_center = float(state.get("target_center", _top_center)) * x_scale
	_target_width = float(state.get("target_width", _top_width)) * x_scale
	_steps_to_target = int(state.get("steps_to_target", 0))
	_next_visual_sequence = int(state.get("next_visual_sequence", _active_segments.size()))


func _get_safe_horizontal_interval(global_y: float, half_size: Vector2, clearance: float) -> Vector2:
	var body_top: float = global_y - half_size.y - clearance
	var body_bottom: float = global_y + half_size.y + clearance
	var safe_left: float = 0.0
	var safe_right: float = _viewport_width
	var found_segment: bool = false

	for segment: RiverSegment in _active_segments:
		var overlap_top: float = maxf(body_top, segment.global_position.y)
		var overlap_bottom: float = minf(body_bottom, segment.global_position.y + segment.height)
		if overlap_top > overlap_bottom:
			continue

		found_segment = true
		for sample_y: float in [overlap_top, overlap_bottom]:
			var bounds: Vector2 = segment.get_river_bounds_at_global_y(sample_y)
			safe_left = maxf(safe_left, bounds.x + half_size.x + clearance)
			safe_right = minf(safe_right, bounds.y - half_size.x - clearance)

	if found_segment:
		return Vector2(safe_left, safe_right)
	return Vector2(0.0, _viewport_width)


func _configure_random_generator() -> void:
	if generation_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = generation_seed


func _cache_viewport_size() -> void:
	var viewport_size: Vector2 = GameDimensions.viewport_size(self)
	_viewport_width = viewport_size.x
	_viewport_height = viewport_size.y
	_dimension_scale = GameDimensions.width_scale(viewport_size)
	_effective_segment_height = _scaled_width(segment_height)


func _create_initial_segments() -> void:
	var bottom_y: float = _viewport_height
	var terrain_texture_bottom: float = 0.0
	var left_texture_bottom: float = 0.0
	var right_texture_bottom: float = 0.0
	_top_center = _viewport_width * 0.5
	_top_width = _rng.randf_range(
		_scaled_width(minimum_river_width),
		_scaled_width(maximum_river_width)
	)
	_choose_new_target()

	var effective_buffer: float = _scaled_width(generation_buffer_height)
	while bottom_y > -effective_buffer:
		var bottom_center: float = _top_center
		var bottom_width: float = _top_width
		_advance_boundary()
		var top_left: float = _top_center - _top_width * 0.5
		var top_right: float = _top_center + _top_width * 0.5
		var bottom_left: float = bottom_center - bottom_width * 0.5
		var bottom_right: float = bottom_center + bottom_width * 0.5
		var terrain_texture_top: float = terrain_texture_bottom - _effective_segment_height
		var left_texture_top: float = left_texture_bottom - Vector2(top_left, 0.0).distance_to(
			Vector2(bottom_left, _effective_segment_height)
		)
		var right_texture_top: float = right_texture_bottom - Vector2(top_right, 0.0).distance_to(
			Vector2(bottom_right, _effective_segment_height)
		)

		var segment: RiverSegment = _instantiate_segment()
		segment.position = Vector2(0.0, bottom_y - _effective_segment_height)
		segment.configure(
			_top_center,
			_top_width,
			bottom_center,
			bottom_width,
			_effective_segment_height,
			_viewport_width,
			terrain_texture_top,
			left_texture_top,
			right_texture_top,
			_visual_seed_for_sequence(_next_visual_sequence)
		)
		_active_segments.append(segment)
		_next_visual_sequence += 1
		terrain_texture_bottom = terrain_texture_top
		left_texture_bottom = left_texture_top
		right_texture_bottom = right_texture_top
		bottom_y -= _effective_segment_height


func _instantiate_segment() -> RiverSegment:
	var segment: RiverSegment = segment_scene.instantiate() as RiverSegment
	assert(segment != null, "segment_scene must instantiate a RiverSegment")
	add_child(segment)
	return segment


func _recycle_segments_below_viewport() -> void:
	while not _active_segments.is_empty() and _active_segments[0].position.y >= _viewport_height:
		var segment: RiverSegment = _active_segments.pop_front()
		var bottom_y: float = _active_segments[-1].position.y
		var topmost_segment: RiverSegment = _active_segments[-1]
		var bottom_center: float = _top_center
		var bottom_width: float = _top_width
		_advance_boundary()
		var top_left: float = _top_center - _top_width * 0.5
		var top_right: float = _top_center + _top_width * 0.5
		var bottom_left: float = bottom_center - bottom_width * 0.5
		var bottom_right: float = bottom_center + bottom_width * 0.5
		var terrain_texture_top: float = (
			topmost_segment.terrain_texture_v_top - _effective_segment_height
		)
		var left_texture_top: float = topmost_segment.left_texture_v_top - Vector2(
			top_left, 0.0
		).distance_to(Vector2(bottom_left, _effective_segment_height))
		var right_texture_top: float = topmost_segment.right_texture_v_top - Vector2(
			top_right, 0.0
		).distance_to(Vector2(bottom_right, _effective_segment_height))

		segment.position = Vector2(0.0, bottom_y - _effective_segment_height)
		segment.configure(
			_top_center,
			_top_width,
			bottom_center,
			bottom_width,
			_effective_segment_height,
			_viewport_width,
			terrain_texture_top,
			left_texture_top,
			right_texture_top,
			_visual_seed_for_sequence(_next_visual_sequence)
		)
		_next_visual_sequence += 1
		_active_segments.append(segment)
		move_child(segment, get_child_count() - 1)
	_normalize_texture_coordinates()


func _advance_boundary() -> void:
	if _steps_to_target <= 0:
		_choose_new_target()

	_top_width = move_toward(_top_width, _target_width, _scaled_width(maximum_width_change))
	_top_center = move_toward(_top_center, _target_center, _scaled_width(maximum_center_change))
	_top_center = _clamp_center_for_width(_top_center, _top_width)
	_steps_to_target -= 1


func _choose_new_target() -> void:
	var create_straight_section: bool = _rng.randf() < 0.25
	if create_straight_section:
		_target_center = _top_center
		_target_width = _top_width
		_steps_to_target = _rng.randi_range(2, 4)
		return

	_target_width = _rng.randf_range(
		_scaled_width(minimum_river_width),
		_scaled_width(maximum_river_width)
	)
	var half_width: float = _target_width * 0.5
	var effective_bank_width: float = _scaled_width(minimum_bank_width)
	var minimum_center: float = half_width + effective_bank_width
	var maximum_center: float = _viewport_width - half_width - effective_bank_width
	_target_center = _rng.randf_range(minimum_center, maximum_center)
	_steps_to_target = _rng.randi_range(3, 7)


func _clamp_center_for_width(center: float, width: float) -> float:
	var half_width: float = width * 0.5
	var effective_bank_width: float = _scaled_width(minimum_bank_width)
	return clampf(
		center,
		half_width + effective_bank_width,
		_viewport_width - half_width - effective_bank_width
	)


func _on_viewport_size_changed() -> void:
	_resize_revision += 1
	call_deferred("_rebuild_after_resize", _resize_revision)


func _rebuild_after_resize(revision: int) -> void:
	if revision != _resize_revision:
		return
	for segment: RiverSegment in _active_segments:
		segment.free()
	_active_segments.clear()
	_cache_viewport_size()
	_create_initial_segments()


func _scaled_width(reference_value: float) -> float:
	return reference_value * _dimension_scale


func _visual_seed_for_sequence(sequence: int) -> int:
	return hash(Vector2i(generation_seed, sequence))


func _normalize_texture_coordinates() -> void:
	if _active_segments.is_empty():
		return
	var topmost: RiverSegment = _active_segments[-1]
	var minimum_coordinate: float = minf(
		topmost.terrain_texture_v_top,
		minf(topmost.left_texture_v_top, topmost.right_texture_v_top)
	)
	if minimum_coordinate > -TEXTURE_COORDINATE_WRAP:
		return
	var periods: float = floorf(-minimum_coordinate / TEXTURE_COORDINATE_WRAP)
	var shift_amount: float = maxf(periods, 1.0) * TEXTURE_COORDINATE_WRAP
	for segment: RiverSegment in _active_segments:
		segment.shift_texture_coordinates(shift_amount)


func _subtract_interval(intervals: Array[Vector2], blocked: Vector2) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for interval: Vector2 in intervals:
		if blocked.y <= interval.x or blocked.x >= interval.y:
			result.append(interval)
			continue
		if blocked.x > interval.x:
			result.append(Vector2(interval.x, minf(blocked.x, interval.y)))
		if blocked.y < interval.y:
			result.append(Vector2(maxf(blocked.y, interval.x), interval.y))
	return result


func _get_widest_interval(intervals: Array[Vector2]) -> Vector2:
	var widest: Vector2 = intervals[0]
	for interval: Vector2 in intervals:
		if interval.y - interval.x > widest.y - widest.x:
			widest = interval
	return widest


func _cleanup_navigation_obstacles() -> void:
	var invalid_ids: Array[int] = []
	for obstacle_id: int in _navigation_obstacles:
		var reference: WeakRef = _navigation_obstacles[obstacle_id] as WeakRef
		if reference.get_ref() == null:
			invalid_ids.append(obstacle_id)
	for obstacle_id: int in invalid_ids:
		_navigation_obstacles.erase(obstacle_id)
