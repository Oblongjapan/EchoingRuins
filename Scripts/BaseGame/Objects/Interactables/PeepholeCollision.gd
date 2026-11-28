@tool
class_name PeepholeCollision
extends StaticBody2D
## An invisible 16x16 block that stops players and enemies but lets projectiles (the Scout's and Alien's
## shots, and enemy shots) fly through, like a window too small to climb through. The origin is the
## top-left corner, so it snaps to the tile grid. Only shown as an outline in the editor.

const TILE_SIZE := 16
const EDITOR_FILL_COLOR := Color(0.4, 0.8, 1.0, 0.25)
const EDITOR_OUTLINE_COLOR := Color(0.4, 0.8, 1.0, 0.8)

func _ready() -> void:
	collision_layer = 1 << (PlayerCharacter.PEEPHOLE_COLLISION_LAYER - 1)
	collision_mask = 0

func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var rect := Rect2(0, 0, TILE_SIZE, TILE_SIZE)
	draw_rect(rect, EDITOR_FILL_COLOR)
	draw_rect(rect, EDITOR_OUTLINE_COLOR, false)
