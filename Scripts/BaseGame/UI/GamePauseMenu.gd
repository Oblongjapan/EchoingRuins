extends Node2D
class_name GamePauseMenu

signal restart_checkpoint_requested
signal quick_travel_requested(checkpoint: Checkpoint)

const RUINS_MAP_SCENE: PackedScene = preload("res://Scenes/Management/RuinsMap.tscn")
const UNLOCK_TRACK_SCENE: PackedScene = preload("res://Scenes/BaseGame/UI/UnlockTrack.tscn")
const ROBOT_DETAILS_SCENE: PackedScene = preload("res://Scenes/BaseGame/UI/RobotDetails.tscn")
const OPTIONS_MENU_SCENE: PackedScene = preload("res://Scenes/BaseGame/UI/OptionsMenu.tscn")
# Loaded when opened: their scripts reach Game (through Collectible), which would make a cycle of preloads.
const DISCOVERIES_MENU_PATH := "res://Scenes/BaseGame/UI/DiscoveriesMenu.tscn"
const CONTROLS_MENU_PATH := "res://Scenes/BaseGame/UI/ControlsMenu.tscn"
const INPUT_BLOCKER_SCRIPT := preload("res://Scripts/BaseGame/UI/InputBlocker.gd")
## Seconds between the steps of the scripted Quick Travel.
const SCRIPTED_STEP_TIME := 0.5

@onready var map_button: Button = $Root/VBoxContainer/Map
@onready var extra_button: Button = $Root/VBoxContainer/Extra
@onready var extra_menu: VBoxContainer = $Root/ExtraMenu
@onready var reward_track_button: Button = $Root/ExtraMenu/RewardTrack
@onready var robot_details_button: Button = $Root/ExtraMenu/RobotDetails
@onready var discoveries_button: Button = $Root/ExtraMenu/Discoveries
@onready var controls_button: Button = $Root/ExtraMenu/Controls
@onready var options_button: Button = $Root/ExtraMenu/Options
@onready var main_menu: VBoxContainer = $Root/VBoxContainer
@onready var restart_button: Button = $Root/VBoxContainer/Restart
@onready var quick_travel_button: Button = $Root/VBoxContainer/QuickTravel
@onready var exit_button: Button = $Root/VBoxContainer/Exit

var _menu_items: Array[CanvasItem] = []
var _ruins_map: RuinsMap
var _unlock_track: CanvasLayer
var _robot_details: CanvasLayer
var _discoveries_menu: CanvasLayer
var _controls_menu: CanvasLayer
var _options_canvas_layer: CanvasLayer
var _options_menu: OptionsMenu
var _hud: GameHud
var _extra_menu_open := false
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
	extra_button.pressed.connect(_open_extra_menu)
	reward_track_button.pressed.connect(_open_unlock_track)
	robot_details_button.pressed.connect(_open_robot_details)
	discoveries_button.pressed.connect(_open_discoveries_menu)
	controls_button.pressed.connect(_open_controls_menu)
	options_button.pressed.connect(_open_options_menu)
	restart_button.pressed.connect(_on_restart_checkpoint_pressed)
	quick_travel_button.pressed.connect(_open_ruins_map.bind(true))
	exit_button.pressed.connect(_on_exit_pressed)
	_update_quick_travel_button()

func _exit_tree() -> void:
	if is_instance_valid(_robot_details):
		_robot_details.queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if _ruins_map != null or _unlock_track != null or _robot_details != null or _discoveries_menu != null or _controls_menu != null or _options_menu != null or _hud != null or event.is_echo():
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
		if back and _extra_menu_open:
			_show_main_menu()
		else:
			close()
	else:
		open()
	get_viewport().set_input_as_handled()

func is_open() -> bool:
	return _is_open

func open() -> void:
	_is_open = true
	_extra_menu_open = false
	get_tree().paused = true
	_update_quick_travel_button()
	_set_menu_visible(true)
	extra_menu.hide()
	main_menu.show()
	map_button.grab_focus()

func close() -> void:
	_is_open = false
	_extra_menu_open = false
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

func _open_extra_menu() -> void:
	_extra_menu_open = true
	main_menu.hide()
	extra_menu.show()
	reward_track_button.grab_focus()

func _show_main_menu() -> void:
	_extra_menu_open = false
	extra_menu.hide()
	main_menu.show()
	extra_button.grab_focus()

func _open_unlock_track() -> void:
	_set_menu_visible(false)
	_unlock_track = UNLOCK_TRACK_SCENE.instantiate() as CanvasLayer
	_unlock_track.connect(&"closed", _on_unlock_track_closed, CONNECT_ONE_SHOT)
	add_child(_unlock_track)

func _on_unlock_track_closed() -> void:
	if is_instance_valid(_unlock_track):
		_unlock_track.queue_free()
	_unlock_track = null
	if _is_open:
		_set_menu_visible(true)
		_open_extra_menu()
		reward_track_button.grab_focus()

func _open_robot_details() -> void:
	_set_menu_visible(false)
	_robot_details = ROBOT_DETAILS_SCENE.instantiate() as CanvasLayer
	_robot_details.connect(&"closed", _on_robot_details_closed, CONNECT_ONE_SHOT)
	get_viewport().add_child(_robot_details)

func _on_robot_details_closed() -> void:
	if is_instance_valid(_robot_details):
		_robot_details.queue_free()
	_robot_details = null
	if _is_open:
		_set_menu_visible(true)
		_open_extra_menu()
		robot_details_button.grab_focus()

func _open_options_menu() -> void:
	_set_menu_visible(false)
	_options_canvas_layer = CanvasLayer.new()
	_options_canvas_layer.layer = 21
	_options_canvas_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_options_canvas_layer)
	_options_menu = OPTIONS_MENU_SCENE.instantiate() as OptionsMenu
	_options_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_options_menu.setup_embedded()
	_options_menu.closed.connect(_on_options_menu_closed, CONNECT_ONE_SHOT)
	_options_canvas_layer.add_child(_options_menu)

func _on_options_menu_closed() -> void:
	if is_instance_valid(_options_canvas_layer):
		_options_canvas_layer.queue_free()
	_options_canvas_layer = null
	_options_menu = null
	if _is_open:
		_set_menu_visible(true)
		_open_extra_menu()
		options_button.grab_focus()

func _open_discoveries_menu() -> void:
	_set_menu_visible(false)
	_discoveries_menu = (load(DISCOVERIES_MENU_PATH) as PackedScene).instantiate() as CanvasLayer
	_discoveries_menu.connect(&"closed", _on_discoveries_menu_closed, CONNECT_ONE_SHOT)
	add_child(_discoveries_menu)

func _on_discoveries_menu_closed() -> void:
	if is_instance_valid(_discoveries_menu):
		_discoveries_menu.queue_free()
	_discoveries_menu = null
	if _is_open:
		_set_menu_visible(true)
		_open_extra_menu()
		discoveries_button.grab_focus()

func _open_controls_menu() -> void:
	_set_menu_visible(false)
	_controls_menu = (load(CONTROLS_MENU_PATH) as PackedScene).instantiate() as CanvasLayer
	_controls_menu.connect(&"closed", _on_controls_menu_closed, CONNECT_ONE_SHOT)
	add_child(_controls_menu)

func _on_controls_menu_closed() -> void:
	if is_instance_valid(_controls_menu):
		_controls_menu.queue_free()
	_controls_menu = null
	if _is_open:
		_set_menu_visible(true)
		_open_extra_menu()
		controls_button.grab_focus()

# Quick Travel stays hidden until the story unlocks it (the debug menu's unlocked checkpoints also show it).
func _update_quick_travel_button() -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	quick_travel_button.visible = (
		(Story.quick_travel_unlocked or (game != null and game.all_checkpoints_unlocked))
		and not (game != null and game.boss_fight_active)
	)

## Quick Travel to a checkpoint without the player's hands on it, for the story: the inputs are locked while the
## menu opens, moves down to Quick Travel, opens it, picks the checkpoint and confirms the travel. Returns once the
## travel has been requested (the game then fades out and back in at the checkpoint).
func play_scripted_quick_travel(checkpoint: Checkpoint) -> void:
	var blocker := INPUT_BLOCKER_SCRIPT.new()
	add_child(blocker)
	open()
	await _wait_scripted_step()
	for button: Button in [map_button, extra_button, restart_button, quick_travel_button]:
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

## Freezes the game and lets the player reorder the character cards on the HUD (held Shapeshift button), skipping the
## pause menu. Backing out resumes the game.
func open_shift_order() -> void:
	var game := get_tree().get_first_node_in_group("game") as Game
	if _is_open or game == null:
		return
	_is_open = true
	_extra_menu_open = false
	get_tree().paused = true
	_hud = game.hud
	_set_menu_visible(false)
	_hud.reorder_finished.connect(_on_shift_order_closed, CONNECT_ONE_SHOT)
	_hud.begin_reorder()

func _on_shift_order_closed(_order: Array[String]) -> void:
	_hud = null
	close()

func _on_restart_checkpoint_pressed() -> void:
	close()
	restart_checkpoint_requested.emit()

func _on_exit_pressed() -> void:
	get_tree().quit()
