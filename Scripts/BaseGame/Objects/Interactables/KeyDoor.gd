class_name KeyDoor
extends StaticBody2D
## A solid door that is opened by a Carryable (like the Key) with the same `link_id`. When such a Carryable is
## dropped next to the door or brought close while carried, it floats to the door's center and both disappear.
## The origin is the top-left corner so the door lines up with the tile grid.

const SIZE := Vector2(16, 32)
const FLOAT_TIME := 0.7
const FADE_TIME := 0.3

# Carryables with the same link_id unlock this door.
@export var link_id: StringName = &""
## How far beyond the door's edges a dropped Carryable still counts as beside it.
@export_range(0.0, 64.0, 1.0) var unlock_margin := 14.0

var _unlocked := false

@onready var _sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	if Story.has_key_object_used(str(get_path())):
		queue_free()
		return
	add_to_group("key_door")


func get_center() -> Vector2:
	return to_global(SIZE / 2.0)


## Called when `carryable` is dropped. Returns true if it matches and is close enough, in which case the
## unlock sequence starts. `touch_point` (global) is an extra position, such as the carrier, that also counts.
func try_unlock(carryable: Carryable, touch_point := Vector2.INF) -> bool:
	if not can_unlock(carryable, touch_point):
		return false
	_unlocked = true
	Story.mark_key_object_used(str(get_path()))
	Story.mark_key_object_used(str(carryable.get_path()))
	_play_unlock(carryable)
	return true


## True if `carryable` matches this door and it, or `touch_point` (global), is beside the door.
func can_unlock(carryable: Carryable, touch_point := Vector2.INF) -> bool:
	if _unlocked or link_id == &"" or carryable.link_id != link_id:
		return false
	var area := Rect2(Vector2.ZERO, SIZE).grow(unlock_margin)
	if area.has_point(to_local(carryable.global_position)):
		return true
	return touch_point != Vector2.INF and area.has_point(to_local(touch_point))


func _play_unlock(carryable: Carryable) -> void:
	carryable.z_as_relative = true
	carryable.z_index = z_index + 1
	await carryable.float_to(get_center(), FLOAT_TIME)
	var fade := create_tween().set_parallel(true)
	fade.tween_property(_sprite, "modulate:a", 0.0, FADE_TIME)
	if is_instance_valid(carryable):
		fade.tween_property(carryable, "modulate:a", 0.0, FADE_TIME)
	await fade.finished
	if is_instance_valid(carryable):
		carryable.consume()
	queue_free()
