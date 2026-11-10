extends Node2D
## Minigame level: spawns the Wisp and reports when it stands on top of the TopFloor.

signal completed

const WISP_SCENE := preload("res://Scenes/Minigame/Characters/MinigameWisp.tscn")
const WIN_MESSAGE_DURATION := 3.0

@onready var _player_container: Node2D = $MinigameCharacterManager/MinigamePlayerContainer
@onready var _cinematic: Node2D = $CinematicIntro

var wisp: Node2D
var is_completed := false
var _puzzle_names: Array[String] = []
var _active_puzzle: Node2D
var _spawn_point: Marker2D
var _goal_shape: CollisionShape2D
var _win_message: Label


func _ready() -> void:
	_create_win_message()
	completed.connect(_on_completed)

	for child in get_children():
		if child.name.begins_with("Puzzle"):
			_puzzle_names.append(str(child.name))
	if _puzzle_names.is_empty():
		push_error("Minigame has no direct child nodes whose names start with 'Puzzle'.")
		return

	_cinematic.configure_puzzles(_puzzle_names)
	_cinematic.play_requested.connect(_on_play_requested)
	if not _select_puzzle(_cinematic.get_selected_puzzle()):
		return

	wisp = WISP_SCENE.instantiate()
	wisp.solids_root = _active_puzzle
	_player_container.add_child(wisp)
	wisp.global_position = _spawn_point.global_position
	wisp.reset_physics_interpolation()
	wisp.landed.connect(_on_wisp_landed)
	# The Wisp stays hidden and inactive until the intro cinematic hands control over.
	wisp.visible = false
	wisp.process_mode = Node.PROCESS_MODE_DISABLED
	_cinematic.bind_wisp(wisp)
	_cinematic.intro_finished.connect(_on_intro_finished)


func _create_win_message() -> void:
	var overlay := CanvasLayer.new()
	overlay.name = "WinOverlay"
	overlay.layer = 20
	add_child(overlay)

	_win_message = Label.new()
	_win_message.name = "WinMessage"
	_win_message.text = "YOU WIN"
	_win_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_win_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_win_message.add_theme_font_size_override("font_size", 16)
	_win_message.add_theme_color_override("font_outline_color", Color.BLACK)
	_win_message.add_theme_constant_override("outline_size", 2)
	_win_message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(_win_message)
	_win_message.hide()


func _on_play_requested(puzzle_name: String) -> void:
	if _select_puzzle(puzzle_name):
		_cinematic.set_handoff_position(_spawn_point.global_position)


func _select_puzzle(puzzle_name: String) -> bool:
	if not _puzzle_names.has(puzzle_name):
		push_error("Cannot select unknown minigame puzzle '%s'." % puzzle_name)
		return false

	var puzzle := get_node_or_null(NodePath(puzzle_name)) as Node2D
	if puzzle == null:
		push_error("Minigame puzzle '%s' is not a Node2D." % puzzle_name)
		return false

	var spawn_point := puzzle.get_node_or_null("StartPoint") as Marker2D
	if spawn_point == null:
		spawn_point = puzzle.get_node_or_null("SpawnPoint") as Marker2D
	if spawn_point == null:
		push_error("Minigame puzzle '%s' has no StartPoint or SpawnPoint Marker2D." % puzzle_name)
		return false

	var goal_shape := puzzle.get_node_or_null("Collision/TopFloor/CollisionShape2D") as CollisionShape2D
	if goal_shape == null:
		push_error("Minigame puzzle '%s' has no top-floor goal collision." % puzzle_name)
		return false

	for name in _puzzle_names:
		var child := get_node_or_null(NodePath(name)) as Node2D
		if child != null:
			child.visible = child == puzzle
			child.process_mode = Node.PROCESS_MODE_INHERIT if child == puzzle else Node.PROCESS_MODE_DISABLED

	_active_puzzle = puzzle
	_spawn_point = spawn_point
	_goal_shape = goal_shape
	if wisp != null:
		wisp.solids_root = _active_puzzle
		wisp.refresh_solids()
		wisp.global_position = _spawn_point.global_position
		wisp.reset_physics_interpolation()
	return true


func _on_intro_finished() -> void:
	wisp.global_position = _spawn_point.global_position
	wisp.reset_physics_interpolation()
	wisp.process_mode = Node.PROCESS_MODE_INHERIT
	wisp.visible = true


func _on_wisp_landed(shape: CollisionShape2D) -> void:
	if shape == _goal_shape and not is_completed:
		is_completed = true
		completed.emit()


func _on_completed() -> void:
	wisp.process_mode = Node.PROCESS_MODE_DISABLED
	_win_message.show()
	await get_tree().create_timer(WIN_MESSAGE_DURATION).timeout
	get_tree().reload_current_scene()
