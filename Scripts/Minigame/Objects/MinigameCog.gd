extends Node2D
## Cog Platform: Gear Shift (hold [X] + Up/Down) rotates it by +/-60 degrees regardless of the Wisp's color. The All[N] teeth
## are always solid; the Green/Red/Blue teeth are only solid while the Wisp's color matches.

const MinigameColor = preload("res://Scripts/Minigame/MinigameColor.gd")

const ROTATION_STEP_DEGREES := 60.0

@onready var _color_shapes: Array[CollisionShape2D] = [$Area2D/Green, $Area2D/Red, $Area2D/Blue]

var _wisp: Node


func _ready() -> void:
	add_to_group("minigame_objects")
	_update_color_collisions(MinigameColor.Mode.GREEN)
	for wisp in get_tree().get_nodes_in_group("minigame_wisp"):
		bind_wisp(wisp)


func bind_wisp(wisp: Node) -> void:
	if wisp == _wisp:
		return
	_wisp = wisp
	_wisp.color_changed.connect(_on_color_changed)
	_wisp.gear_pressed.connect(_on_gear_pressed)
	_update_color_collisions(_wisp.color_mode)


func _on_color_changed(_old_mode: int, new_mode: int) -> void:
	_update_color_collisions(new_mode)


func _on_gear_pressed(direction: Vector2i) -> void:
	if direction.y < 0:
		rotation_degrees += ROTATION_STEP_DEGREES
	elif direction.y > 0:
		rotation_degrees -= ROTATION_STEP_DEGREES


func _update_color_collisions(mode: int) -> void:
	for index in _color_shapes.size():
		_color_shapes[index].disabled = index != mode
