class_name MenuTextureButton
extends TextureButton

## Adds bounded scale feedback while authored textures provide the actual states.

signal visual_state_changed(state: StringName)

@export_range(1.0, 1.2, 0.01) var hover_scale: float = 1.03
@export_range(0.8, 1.0, 0.01) var pressed_scale: float = 0.97
@export_range(0.01, 0.3, 0.01) var transition_duration: float = 0.10

var _hovered: bool = false
var _pressed: bool = false
var _visual_state: StringName = &"normal"
var _scale_tween: Tween
var _authored_textures: Dictionary = {}


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = Control.FOCUS_ALL
	_cache_authored_textures()
	resized.connect(_center_pivot)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)
	focus_entered.connect(_on_focus_changed)
	focus_exited.connect(_on_focus_changed)
	call_deferred("_center_pivot")


func set_state_textures(
	normal: Texture2D,
	hover: Texture2D,
	pressed: Texture2D,
	focus: Texture2D
) -> void:
	texture_normal = normal
	texture_hover = hover
	texture_pressed = pressed
	texture_focused = focus
	_cache_authored_textures()


func get_visual_state() -> StringName:
	return _visual_state


func set_preview_state(state: StringName) -> void:
	if not _authored_textures.has(state):
		return
	texture_normal = _authored_textures[state]
	texture_hover = _authored_textures[state]
	texture_pressed = _authored_textures[state]
	texture_focused = _authored_textures[state]
	_visual_state = state
	_apply_scale(pressed_scale if state == &"pressed" else hover_scale if state in [&"hover", &"focus"] else 1.0, false)


func restore_authored_states() -> void:
	texture_normal = _authored_textures.get(&"normal")
	texture_hover = _authored_textures.get(&"hover")
	texture_pressed = _authored_textures.get(&"pressed")
	texture_focused = _authored_textures.get(&"focus")
	_update_state()


func _cache_authored_textures() -> void:
	_authored_textures = {
		&"normal": texture_normal,
		&"hover": texture_hover,
		&"pressed": texture_pressed,
		&"focus": texture_focused,
	}


func _center_pivot() -> void:
	pivot_offset = size * 0.5


func _on_mouse_entered() -> void:
	_hovered = true
	_update_state()


func _on_mouse_exited() -> void:
	_hovered = false
	_pressed = false
	_update_state()


func _on_button_down() -> void:
	_pressed = true
	_update_state()


func _on_button_up() -> void:
	_pressed = false
	_update_state()


func _on_focus_changed() -> void:
	_update_state()


func _update_state() -> void:
	var next_state: StringName = &"normal"
	var target_scale: float = 1.0
	if _pressed:
		next_state = &"pressed"
		target_scale = pressed_scale
	elif _hovered:
		next_state = &"hover"
		target_scale = hover_scale
	elif has_focus():
		next_state = &"focus"
		target_scale = hover_scale
	if next_state != _visual_state:
		_visual_state = next_state
		visual_state_changed.emit(_visual_state)
	_apply_scale(target_scale, true)


func _apply_scale(target: float, animated: bool) -> void:
	if _scale_tween != null:
		_scale_tween.kill()
	if not animated or transition_duration <= 0.0:
		scale = Vector2.ONE * target
		return
	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", Vector2.ONE * target, transition_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
