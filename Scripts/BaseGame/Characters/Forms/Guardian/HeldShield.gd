class_name HeldShield
extends AnimatableBody2D
## The Guardian's raised shield: a solid body others can stand on or be held back by, plus a contact area that
## repels enemies and destroys projectiles. The shield you see is drawn by the Guardian's sprite sheet.

signal contacted(target: Node2D)

@onready var forward_shape: CollisionShape2D = $ForwardShape
# The overhead shield is a one-way platform so the Scout can jump up through it, like a tossed shield.
@onready var overhead_shape: CollisionShape2D = $OverheadShape
@onready var contact_area: Area2D = $ContactArea

var _active := false

func _ready() -> void:
	contact_area.body_entered.connect(contacted.emit)
	contact_area.area_entered.connect(contacted.emit)
	set_active(false)

## Raises or lowers the shield. A raised shield still needs place() to pick the forward or overhead stance.
func set_active(active: bool) -> void:
	_active = active
	contact_area.monitoring = active
	forward_shape.disabled = true
	overhead_shape.disabled = true
	rotation = 0.0
	contact_area.rotation = 0.0

## Moves the shield (relative to the Guardian) and switches between the forward and overhead stance.
func place(local_position: Vector2, overhead: bool) -> void:
	position = local_position
	contact_area.rotation_degrees = 90.0 if overhead else 0.0
	forward_shape.disabled = not _active or overhead
	overhead_shape.disabled = not _active or not overhead
