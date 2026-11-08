extends Node2D
## V Slider Platform: always solid. Gear Shift (hold [X] + Up/Down) moves it while the Wisp's color matches the Sprite2D frame
## (Green = 0, Red = 1, Blue = 2), limited by the UpClamp and DownClamp markers.

const FIRST_COLOR_FRAME := 0
const SLIDE_SPEED := 24.0

@onready var _sprite: Sprite2D = $Sprite2D
@onready var _up_clamp: Marker2D = $UpClamp
@onready var _down_clamp: Marker2D = $DownClamp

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
	if direction.y == 0.0 or _wisp.color_mode != get_color_mode():
		return
	var lowest := minf(_up_clamp.position.y, _down_clamp.position.y)
	var highest := maxf(_up_clamp.position.y, _down_clamp.position.y)
	var old_y := _sprite.position.y
	var new_y := clampf(old_y + direction.y * SLIDE_SPEED * delta, lowest, highest)
	if new_y == old_y:
		return
	_sprite.position.y = new_y
	_frame_motion = Vector2(0.0, new_y - old_y)
	_motion_frame = Engine.get_physics_frames()


## Undoes this frame's movement when it would have crushed the Wisp.
func revert_platform_motion() -> void:
	_sprite.position.y -= _frame_motion.y
	_frame_motion = Vector2.ZERO
