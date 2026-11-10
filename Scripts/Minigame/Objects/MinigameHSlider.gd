extends Node2D
## H Slider Platform: always solid. Gear Shift (hold [X] + Left/Right) moves it while the Wisp's color matches the Sprite2D frame
## (Green = 3, Red = 4, Blue = 5), limited by the LeftClamp and RightClamp markers.

const FIRST_COLOR_FRAME := 3
const SLIDE_SPEED := 24.0

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _left_clamp: Marker2D = $LeftClamp
@onready var _right_clamp: Marker2D = $RightClamp

var _wisp: Node
var _frame_motion := Vector2.ZERO
var _motion_frame := -1


func _ready() -> void:
	add_to_group("minigame_objects")
	for wisp in get_tree().get_nodes_in_group("minigame_wisp"):
		bind_wisp(wisp)


func bind_wisp(wisp: Node) -> void:
	if wisp == _wisp:
		return
	_wisp = wisp
	_wisp.gear_held.connect(_on_gear_held)


func get_color_mode() -> int:
	return clampi(_sprite.frame - FIRST_COLOR_FRAME, 0, 2)


## Movement applied this physics frame, used by the Wisp to ride along.
func get_platform_motion() -> Vector2:
	return _frame_motion if _motion_frame == Engine.get_physics_frames() else Vector2.ZERO


func _on_gear_held(direction: Vector2, delta: float) -> void:
	if direction.x == 0.0 or _wisp.color_mode != get_color_mode():
		return
	var lowest := minf(_left_clamp.position.x, _right_clamp.position.x)
	var highest := maxf(_left_clamp.position.x, _right_clamp.position.x)
	var old_x := _sprite.position.x
	var new_x := clampf(old_x + direction.x * SLIDE_SPEED * delta, lowest, highest)
	if new_x == old_x:
		return
	_sprite.position.x = new_x
	_frame_motion = Vector2(new_x - old_x, 0.0)
	_motion_frame = Engine.get_physics_frames()


## Undoes this frame's movement when it would have crushed the Wisp.
func revert_platform_motion() -> void:
	_sprite.position.x -= _frame_motion.x
	_frame_motion = Vector2.ZERO
