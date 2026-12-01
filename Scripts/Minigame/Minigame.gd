extends Node2D
## Minigame level: spawns the Wisp and reports when it stands on top of the TopFloor.
## With `hack_moment` set before it enters the tree it only plays the CinematicIntro's 'Play_2' animation
## and then dismisses itself without the Minigame ever being played (see BossEnemy.gd).
## With `embedded_puzzle` set it instead starts that puzzle straight away and dismisses itself once it is solved
## (see UnlockRobot.gd).

signal completed
## Emitted just before the Minigame dismisses itself: after the Hack Moment, or after an embedded puzzle is solved.
signal hack_moment_finished

const WISP_SCENE := preload("res://Scenes/Minigame/Characters/MinigameWisp.tscn")
const WIN_MESSAGE_DURATION := 3.0

@onready var _player_container: Node2D = $MinigameCharacterManager/MinigamePlayerContainer
@onready var _cinematic: Node2D = $CinematicIntro

var wisp: Node2D
var is_completed := false
## Set before adding the Minigame to the tree.
var hack_moment := false
## Optional cinematic animation for a boss's Hack Moment.
var hack_moment_cinematic: StringName = &""
## Set before adding the Minigame to the tree, to the name of a puzzle such as "Puzzle1".
var embedded_puzzle := ""
var _puzzle_names: Array[String] = []
var _active_puzzle: Node2D
var _spawn_point: Marker2D
var _goal_shape: CollisionShape2D
var _win_message: Label


func _ready() -> void:
	if hack_moment:
		_run_hack_moment()
		return
	_create_win_message()
	completed.connect(_on_completed)

	for child in get_children():
		if child.name.begins_with("Puzzle"):
			_puzzle_names.append(str(child.name))
	if _puzzle_names.is_empty():
		push_error("Minigame has no direct child nodes whose names start with 'Puzzle'.")
		if not embedded_puzzle.is_empty():
			_fall_back_to_hack_moment()
		return
	if not embedded_puzzle.is_empty() and not _puzzle_names.has(embedded_puzzle):
		push_error("Minigame has no puzzle named '%s'." % embedded_puzzle)
		_fall_back_to_hack_moment()
		return

	_cinematic.configure_puzzles(_puzzle_names)
	if not embedded_puzzle.is_empty():
		_cinematic.select_puzzle(embedded_puzzle)
		# The game's own camera stays in charge of the screen.
		($MinigameCharacterManager/Camera2D as Camera2D).enabled = false
	_cinematic.play_requested.connect(_on_play_requested)
	if not _select_puzzle(_cinematic.get_selected_puzzle()):
		if not embedded_puzzle.is_empty():
			_fall_back_to_hack_moment()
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
	if not embedded_puzzle.is_empty():
		_cinematic.start_play()


# A puzzle that can't be played must not trap the player, so the unlock plays as if it had no puzzle.
func _fall_back_to_hack_moment() -> void:
	embedded_puzzle = ""
	hack_moment = true
	_run_hack_moment()


func _run_hack_moment() -> void:
	for child in get_children():
		if child.name.begins_with("Puzzle"):
			child.visible = false
			child.process_mode = Node.PROCESS_MODE_DISABLED
	$PlaceholderUI.visible = false
	# The game's own camera stays in charge; the cinematic is drawn in screen space.
	($MinigameCharacterManager/Camera2D as Camera2D).enabled = false
	_cinematic.play_hack_moment(hack_moment_cinematic)
	await _cinematic.hack_moment_finished
	hack_moment_finished.emit()
	queue_free()


# Nothing else (pause menu, character swaps) reacts while the Hack Moment plays.
func _input(_event: InputEvent) -> void:
	if hack_moment or not embedded_puzzle.is_empty():
		get_viewport().set_input_as_handled()


func _create_win_message() -> void:
	var overlay := CanvasLayer.new()
	overlay.name = "WinOverlay"
	# Above the CanvasLayer the Minigame may be embedded in.
	var host_layer := get_parent() as CanvasLayer
	overlay.layer = host_layer.layer + 1 if host_layer != null else 20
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
	if embedded_puzzle.is_empty():
		get_tree().reload_current_scene()
		return
	hack_moment_finished.emit()
	queue_free()
