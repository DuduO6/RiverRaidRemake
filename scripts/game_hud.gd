class_name GameHUD
extends CenterContainer

## Signal-driven compact HUD and shared top-row layout owner.

const REFERENCE_MAIN_WIDTH: float = 780.0
const REFERENCE_FUEL_WIDTH: float = 360.0
const COMPACT_HEIGHT: float = 72.0
const ROW_GAP: float = 12.0
const SIDE_MARGIN: float = 16.0

@export var score_manager_path: NodePath
@export var high_score_manager_path: NodePath
@export var life_manager_path: NodePath
@export var difficulty_manager_path: NodePath

@onready var score_manager: ScoreManager = get_node(score_manager_path) as ScoreManager
@onready var high_score_manager: HighScoreManager = get_node(high_score_manager_path) as HighScoreManager
@onready var life_manager: LifeManager = get_node(life_manager_path) as LifeManager
@onready var difficulty_manager: DifficultyManager = get_node(difficulty_manager_path) as DifficultyManager
@onready var hud_row: HBoxContainer = $HUDRow
@onready var main_panel: PanelContainer = $HUDRow/MainPanel
@onready var score_label: Label = $HUDRow/MainPanel/Margin/Content/Score/Value
@onready var high_score_label: Label = $HUDRow/MainPanel/Margin/Content/HighScore/Value
@onready var lives_label: Label = $HUDRow/MainPanel/Margin/Content/Lives/ValueRow/Value
@onready var level_label: Label = $HUDRow/MainPanel/Margin/Content/Level/Value


func _ready() -> void:
	score_manager.score_changed.connect(_on_score_changed)
	high_score_manager.high_score_changed.connect(_on_high_score_changed)
	life_manager.lives_changed.connect(_on_lives_changed)
	difficulty_manager.difficulty_changed.connect(_on_difficulty_changed)
	get_viewport().size_changed.connect(_apply_compact_layout)
	_refresh_all()
	call_deferred("_apply_compact_layout")


func _refresh_all() -> void:
	_on_score_changed(score_manager.current_score, 0)
	_on_high_score_changed(high_score_manager.high_score)
	_on_lives_changed(life_manager.remaining_lives)
	_on_difficulty_changed(difficulty_manager.current_level)


func _apply_compact_layout() -> void:
	var viewport_width: float = GameDimensions.viewport_size(self).x
	var reference_panels_width: float = REFERENCE_MAIN_WIDTH + REFERENCE_FUEL_WIDTH
	var available_panels_width: float = maxf(viewport_width - SIDE_MARGIN * 2.0 - ROW_GAP, 1.0)
	var width_factor: float = minf(available_panels_width / reference_panels_width, 1.0)
	main_panel.custom_minimum_size = Vector2(
		roundf(REFERENCE_MAIN_WIDTH * width_factor),
		COMPACT_HEIGHT
	)
	var fuel_hud: FuelHUD = hud_row.get_node_or_null("FuelHUD") as FuelHUD
	if fuel_hud != null:
		fuel_hud.custom_minimum_size = Vector2(
			roundf(REFERENCE_FUEL_WIDTH * width_factor),
			COMPACT_HEIGHT
		)


func get_main_panel_rect() -> Rect2:
	return main_panel.get_global_rect()


func get_hud_row_rect() -> Rect2:
	return hud_row.get_global_rect()


func _on_score_changed(new_score: int, _awarded_points: int) -> void:
	var value: String = "%07d" % new_score
	if score_label.text != value:
		score_label.text = value


func _on_high_score_changed(new_high_score: int) -> void:
	var value: String = "%07d" % new_high_score
	if high_score_label.text != value:
		high_score_label.text = value


func _on_lives_changed(remaining_lives: int) -> void:
	var value: String = str(remaining_lives)
	if lives_label.text != value:
		lives_label.text = value


func _on_difficulty_changed(level: int) -> void:
	var value: String = "%02d" % level
	if level_label.text != value:
		level_label.text = value
