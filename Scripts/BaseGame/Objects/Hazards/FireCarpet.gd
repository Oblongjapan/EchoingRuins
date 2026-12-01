@tool
class_name FireCarpet
extends Node2D
## A row of always-on FireThrowers side by side, shooting short flames upward. The node's origin is the
## top-left corner of the leftmost thrower: the thrower bodies fill the 8px row from there down, and the
## flames rise into the row above it.

const FIRE_THROWER := preload("res://Scenes/BaseGame/Objects/Interactables/FireThrower.tscn")
const TILE_SIZE := 8

## How many throwers are in the row, one per 8px.
@export_range(1, 64) var thrower_count := 4
## How tall the flames are, in tiles (1 tile is 8px).
@export_range(1, 8) var flame_length_tiles := 1

func _ready() -> void:
	for i in thrower_count:
		var thrower := FIRE_THROWER.instantiate() as FireThrower
		thrower.name = "FireThrower%d" % i
		thrower.position = Vector2((i + 0.5) * TILE_SIZE, TILE_SIZE / 2.0)
		thrower.flame_length_tiles = flame_length_tiles
		thrower.warning_time = 0.0
		thrower.always_on = true
		thrower.fire_sound = null
		add_child(thrower)
