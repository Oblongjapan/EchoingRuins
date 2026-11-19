@tool
class_name CarryableItem
extends Resource
## Describes one kind of Carryable (key, weight, ...). Assign it to a Carryable's `item` to change what it is.

@export var display_name := "Item"
@export var texture: Texture2D
## Size of the physics box used when the object is dropped, resting or falling.
@export var hitbox_size := Vector2(8, 10)
## Size of the area in which a character can interact with the object.
@export var interact_size := Vector2(20, 20)
