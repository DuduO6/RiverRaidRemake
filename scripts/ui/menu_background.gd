class_name MenuBackground
extends Control

## Lightweight decorative composition: tiled terrain, one water shader and sprites.

@onready var left_grass: TextureRect = $LeftGrass
@onready var water: TextureRect = $Water
@onready var right_grass: TextureRect = $RightGrass
@onready var left_shore: TextureRect = $LeftShore
@onready var right_shore: TextureRect = $RightShore
@onready var plane: Sprite2D = $Plane
@onready var boat_left: Sprite2D = $BoatLeft
@onready var boat_right: Sprite2D = $BoatRight

var _elapsed: float = 0.0
var _plane_base_y: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_apply_layout)
	call_deferred("_apply_layout")


func _process(delta: float) -> void:
	_elapsed += delta
	plane.position.y = _plane_base_y + sin(_elapsed * 1.8) * 5.0
	boat_left.position.x += sin(_elapsed * 0.45) * delta * 3.0
	boat_right.position.x -= sin(_elapsed * 0.40) * delta * 2.5


func _apply_layout() -> void:
	var river_width: float = size.x * 0.56
	var river_left: float = (size.x - river_width) * 0.5
	var shore_width: float = 30.0
	left_grass.position = Vector2.ZERO
	left_grass.size = Vector2(river_left + shore_width, size.y)
	water.position = Vector2(river_left, 0.0)
	water.size = Vector2(river_width, size.y)
	right_grass.position = Vector2(river_left + river_width - shore_width, 0.0)
	right_grass.size = Vector2(size.x - right_grass.position.x, size.y)
	left_shore.position = Vector2(river_left - shore_width * 0.55, 0.0)
	left_shore.size = Vector2(shore_width, size.y)
	right_shore.position = Vector2(river_left + river_width - shore_width * 0.45, 0.0)
	right_shore.size = Vector2(shore_width, size.y)
	_plane_base_y = size.y * 0.84
	plane.position = Vector2(size.x * 0.5, _plane_base_y)
	plane.scale = Vector2.ONE * 1.85
	boat_left.position = Vector2(river_left + river_width * 0.18, size.y * 0.73)
	boat_left.scale = Vector2.ONE * 1.15
	boat_right.position = Vector2(river_left + river_width * 0.82, size.y * 0.30)
	boat_right.scale = Vector2.ONE * 1.05
	$ShrubLeft.position = Vector2(size.x * 0.09, size.y * 0.24)
	$FlowersLeft.position = Vector2(size.x * 0.15, size.y * 0.68)
	$RockLeft.position = Vector2(size.x * 0.06, size.y * 0.83)
	$ShrubRight.position = Vector2(size.x * 0.91, size.y * 0.56)
	$FlowersRight.position = Vector2(size.x * 0.84, size.y * 0.18)
	$RockRight.position = Vector2(size.x * 0.95, size.y * 0.79)
