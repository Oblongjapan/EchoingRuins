@tool
class_name CameraBoundsUnlock
extends Polygon2D
## Opens up more camera area once any of its Barriers is destroyed, so the camera can follow the player through
## a shortcut that was walled off (Ch1Room4 between Ch2Room7 and Ch1Room3). Place it anywhere in the Room and
## draw the polygon over the area the camera may show; make it overlap the areas on both ends of the shortcut,
## like the polygons under the Game's CameraBounds. The polygon is hidden in game until it is unlocked.
## The change is permanent.

## Destroying any one of these unlocks the area.
@export var barriers: Array[Barrier] = []

var _unlocked := false

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	visible = false
	if polygon.size() < 3:
		push_error("%s needs a polygon to unlock." % name)
	for barrier in barriers:
		if barrier != null:
			barrier.destroyed.connect(_on_barrier_destroyed)

func _on_barrier_destroyed(_barrier: Barrier) -> void:
	if _unlocked:
		return
	_unlocked = true
	var game := get_tree().get_first_node_in_group("game") as Game
	if game == null:
		push_error("%s needs a Game node to unlock camera bounds." % name)
		return
	game.add_camera_bounds(global_transform * polygon, StringName(name))
