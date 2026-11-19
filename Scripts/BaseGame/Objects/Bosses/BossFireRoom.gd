class_name BossFireRoom
extends Node2D
## Script for the root of a Room where a boss controls the FireThrowers (Guardian 1's Ch3Room8).
## Every FireThrower in the Room stops reacting to the player and stays off with a flame length of
## 0 tiles until the boss calls ignite() on it. Their flames pass through platforms and walls and always
## reach their full length. The Room also holds an 'AnchorPoints' Node2D of
## Marker2D positions the boss moves between.

func _ready() -> void:
	var throwers: Array[FireThrower] = []
	_collect_throwers(self, throwers)
	for thrower in throwers:
		thrower.manual_trigger = true
		thrower.pierce_terrain = true
		thrower.flame_length_tiles = 0

## The FireThrowers under the node at `path` (for example "BottomWall/LeftSection"), ordered from left
## to right and then from top to bottom.
func get_throwers(path: String) -> Array[FireThrower]:
	var found: Array[FireThrower] = []
	var root := get_node_or_null(path)
	if root != null:
		_collect_throwers(root, found)
	found.sort_custom(_is_before)
	return found

## Global position of a Marker2D in 'AnchorPoints'. Zero when the marker doesn't exist.
func get_anchor(anchor_name: String) -> Vector2:
	var marker := get_node_or_null("AnchorPoints/" + anchor_name) as Node2D
	if marker == null:
		push_error("%s has no AnchorPoints/%s marker." % [name, anchor_name])
		return Vector2.ZERO
	return marker.global_position

func _is_before(a: FireThrower, b: FireThrower) -> bool:
	if not is_equal_approx(a.global_position.x, b.global_position.x):
		return a.global_position.x < b.global_position.x
	return a.global_position.y < b.global_position.y

func _collect_throwers(node: Node, found: Array[FireThrower]) -> void:
	for child in node.get_children():
		if child is FireThrower:
			found.append(child as FireThrower)
		else:
			_collect_throwers(child, found)
