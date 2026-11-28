extends Node2D
class_name GamePauseMenu

signal restart_checkpoint_requested
signal quick_travel_requested(checkpoint: Checkpoint)

const RUINS_MAP_SCENE: PackedScene = preload("res://Scenes/Management/RuinsMap.tscn")
const INPUT_BLOCKER_SCRIPT := preload("res://Scripts/BaseGame/UI/InputBlocker.gd")
## Seconds between the steps of the scripted Quick Travel.
const SCRIPTED_STEP_TIME := 0.5

@onready var map_button: Button = $Root/VBoxContainer/Map
@onready var shift_order_button: Button = $Root/VBoxContainer/ShiftOrder
@onready var restart_button: Button = $Root/VBoxContainer/Restart
@onready var quick_travel_button: Button = $Root/VBoxContainer/QuickTravel
@onready var exit_button: Button = $Root/VBoxContainer/Exit

var _menu_items: Array[CanvasItem] = []
var _ruins_map: RuinsMap
var _hud: GameHud
var _opened_for_shift_order := false
var _is_open := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = true
	for child in get_children():
		if child is CanvasItem:
			_menu_items.append(child)
	# Running this scene on its own (F6) previews the menu instead of starting closed.
	_is_open = get_tree().current_scene == self
	_set_menu_visible(_is_open)

	map_button.pressed.connect(_open_ruins_map.bind(false))
	shift_order_button.pressed.connect(_open_shift_order)
	restart_button.pressed.connect(_on_restart_checkpoint_pressed)
	quick_travel_button.pressed.connect(_open_ruins_map.bind(true))
	exit_button.pressed.connect(_on_exit_pressed)
	_update_quick_travel_button()

func _unhandled_input(event: InputEvent) -> void:
	if _ruins_map != null or _hud != null or event.is_echo():
		return
	if _is_open and event.is_action_pressed("action"):
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is Button and is_ancestor_of(focus_owner):
			(focus_owner as Button).emit_signal("pressed")
			get_viewport().set_input_as_handled()
			return
	var toggle := event.is_action_pressed("pause")
	var back := _is_open and (event.is_action_pressed("special") or event.is_action_pressed("ui_cancel"))
	if not toggle and not back:
		return
	if _is_open:
		close()
	else:
		open()
	get_viewport().set_input_as_handled()

func is_open() -> bool:
	return _is_open

func open() -> void:
	_is_open = true
	get_tree().paused = true
	_update_quick_travel_button()
	_set_menu_visible(true)
	map_button.grab_focus()

func close() -> void:
	_is_open = false
	_set_menu_visible(false)
	# The press that closed the menu is still "just pressed" for the next physics tick, so resuming right away
	# would also trigger that button's action on the character (B is the Guardian's shield toss, for example).
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not _is_open:
		get_tree().paused = false

func _set_menu_visible(show_menu: bool) -> void:
	for item in _menu_items:
		item.visible = show_menu

func _open_ruins_map(quick_travel: bool) -> void:
	_set_menu_visible(false)
	_ruins_map = RUINS_MAP_SCENE.instantiate() as RuinsMap
	add_child(_ruins_map)
	_ruins_map.closed.connect(_on_ruins_map_closed)
	_ruins_map.travel_requested.connect(_on_travel_requested)

	var game := get_tree().get_first_node_in_group("game") as Game
	if game == null:
		_ruins_map.clear_location()
		return
	_ruins_map.setup(game, quick_travel)

func _on_ruins_map_closed() -> void:
	var quick_travel := is_instance_valid(_ruins_map) and _ruins_map.is_quick_travel()
	if is_instance_valid(_ruins_map):
		_ruins_map.queue_free()
	_ruins_map = null
	_set_menu_visible(true)
	(quick_travel_button if quick_travel else map_button).grab_focus()

func _on_travel_requested(checkpoint: Checkpoint) -> void:
	_ruins_map.queue_free()
	_ruins_map = null
	close()
	quick_travel_requested.emit(checkpoint)

# Quick Travel stays hidden until the story unlocks it (the debug menu's unlocked checkpoints also show it).
func _update_quick_travel_button() -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	quick_travel_button.visible = Story.quick_travel_unlocked or (game != null and game.all_checkpoints_unlocked)

## Quick Travel to a checkpoint without the player's hands on it, for the story: the inputs are locked while the
## menu opens, moves down to Quick Travel, opens it, picks the checkpoint and confirms the travel. Returns once the
## travel has been requested (the game then fades out and back in at the checkpoint).
func play_scripted_quick_travel(checkpoint: Checkpoint) -> void:
	var blocker := INPUT_BLOCKER_SCRIPT.new()
	add_child(blocker)
	open()
	await _wait_scripted_step()
	for button: Button in [map_button, shift_order_button, restart_button, quick_travel_button]:
		button.grab_focus()
		await _wait_scripted_step()
	quick_travel_button.pressed.emit()
	await _wait_scripted_step()
	var travelling := false
	if is_instance_valid(_ruins_map):
		travelling = await _ruins_map.play_scripted_travel(checkpoint, SCRIPTED_STEP_TIME)
	blocker.queue_free()
	if not travelling:
		# The checkpoint isn't on the map: skip the map and travel anyway.
		if is_instance_valid(_ruins_map):
			_ruins_map.queue_free()
			_ruins_map = null
		close()
		quick_travel_requested.emit(checkpoint)

func _wait_scripted_step() -> void:
	await get_tree().create_timer(SCRIPTED_STEP_TIME).timeout

## Hides the menu and lets the player reorder the character cards on the HUD until they back out.
func _open_shift_order() -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	if game == null:
		return
	_hud = game.hud
	_set_menu_visible(false)
	_hud.reorder_finished.connect(_on_shift_order_closed, CONNECT_ONE_SHOT)
	_hud.begin_reorder()

## Freezes the game and goes straight to reordering, skipping the pause menu. Backing out resumes the game.
func open_shift_order() -> void:
	if _is_open:
		return
	_is_open = true
	_opened_for_shift_order = true
	get_tree().paused = true
	_open_shift_order()

func _on_shift_order_closed(_order: Array[String]) -> void:
	_hud = null
	if _opened_for_shift_order:
		_opened_for_shift_order = false
		close()
		return
	_set_menu_visible(true)
	shift_order_button.grab_focus()

func _on_restart_checkpoint_pressed() -> void:
	close()
	restart_checkpoint_requested.emit()

func _on_exit_pressed() -> void:
	get_tree().quit()
