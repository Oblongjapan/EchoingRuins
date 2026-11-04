extends Node2D

const MAX_LOADOUT_SIZE := 3
const CAMERA_OFFSET := Vector2(52, 79)
const CHARACTER_SCENES: Dictionary = {
	"default": preload("res://Scenes/Characters/Default.tscn"),
	"warrior": preload("res://Scenes/Characters/Warrior.tscn"),
	"shield": preload("res://Scenes/Characters/Shield.tscn"),
}

@onready var player_container: Node2D = $PlayerContainer
@onready var debug_menu = $"../DebugMenu"
@onready var camera: Camera2D = $Camera2D

var loadout: Array[String] = ["default"]
var current_character_index := 0
var active_player: CharacterBody2D

func _ready() -> void:
	debug_menu.loadout_changed.connect(_on_loadout_changed)
	_replace_player(loadout[current_character_index], Vector2.ZERO, Vector2.ZERO)
	camera.make_current()
	debug_menu.set_loadout(loadout)
	debug_menu.set_active_character(loadout[current_character_index])

func _physics_process(_delta: float) -> void:
	if is_instance_valid(active_player):
		camera.global_position = active_player.global_position + CAMERA_OFFSET

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return

	var key_event := event as InputEventKey
	if key_event.keycode == KEY_TAB:
		_toggle_debug_menu()
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_ESCAPE and debug_menu.panel.visible:
		_set_debug_menu_open(false)
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_SHIFT and not debug_menu.panel.visible:
		_shift_character()
		get_viewport().set_input_as_handled()

func _toggle_debug_menu() -> void:
	_set_debug_menu_open(not debug_menu.panel.visible)

func _set_debug_menu_open(open: bool) -> void:
	debug_menu.panel.visible = open
	if is_instance_valid(active_player):
		active_player.set_physics_process(not open)

func _shift_character() -> void:
	if loadout.size() < 2:
		return

	current_character_index = (current_character_index + 1) % loadout.size()
	_replace_player(
		loadout[current_character_index],
		active_player.global_position,
		active_player.velocity,
	)
	debug_menu.set_active_character(loadout[current_character_index])

func _on_loadout_changed(characters: Array[String]) -> void:
	if characters.is_empty() or characters.size() > MAX_LOADOUT_SIZE:
		return
	for character_id in characters:
		if not CHARACTER_SCENES.has(character_id):
			push_error("Unknown character in loadout: %s" % character_id)
			return

	var active_character := loadout[current_character_index]
	loadout = characters.duplicate()
	var active_index := loadout.find(active_character)
	if active_index == -1:
		current_character_index = mini(current_character_index, loadout.size() - 1)
		_replace_player(
			loadout[current_character_index],
			active_player.global_position,
			active_player.velocity,
		)
	else:
		current_character_index = active_index
	debug_menu.set_active_character(loadout[current_character_index])

func _replace_player(
	character_id: String,
	spawn_global_position: Vector2,
	inherited_velocity: Vector2,
) -> void:
	var character_scene: PackedScene = CHARACTER_SCENES[character_id]
	var new_player := character_scene.instantiate() as CharacterBody2D
	if new_player == null:
		push_error("Character scene did not instantiate a CharacterBody2D: %s" % character_id)
		return

	var facing := 1
	if is_instance_valid(active_player):
		if active_player.has_method("get_facing"):
			facing = active_player.get_facing()
		player_container.remove_child(active_player)
		active_player.queue_free()
	active_player = new_player
	player_container.add_child(active_player)
	if active_player.has_method("set_facing"):
		active_player.set_facing(facing)
	active_player.global_position = spawn_global_position
	active_player.velocity = inherited_velocity
	active_player.set_physics_process(not debug_menu.panel.visible)
