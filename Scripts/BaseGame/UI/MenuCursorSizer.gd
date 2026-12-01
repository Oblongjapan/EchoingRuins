class_name MenuCursorSizer
extends NinePatchRect
## The menu selection cursor: the Small scanner icon stretched around whatever the menu highlights. Instance
## Scenes/BaseGame/UI/MenuCursorSizer.tscn as "CursorSizer" in a menu and either let it follow the focused Control
## (Buttons, sliders...) or have the menu's script point it at a Control, a Sprite2D or a Rect2 with follow(),
## follow_sprite() and fit_to_rect().
##
## The scanner icon is 16x16 with corner brackets around an 8x4 area in the middle. It is drawn as a nine-patch so the
## brackets keep their size and only the gap between them is stretched. Adjust the shape below when a menu looks wrong:
## the padding says how many pixels the brackets sit outside the highlighted object.

## Transparent pixels between the texture's edge and its brackets (left/right, top/bottom).
const FRAME_INSET := Vector2(3.0, 5.0)
const CURSOR_Z_INDEX := 100

@export_group("Shape")
@export_range(-8, 16, 1, "suffix:px") var padding_left := 1
@export_range(-8, 16, 1, "suffix:px") var padding_top := 1
@export_range(-8, 16, 1, "suffix:px") var padding_right := 1
@export_range(-8, 16, 1, "suffix:px") var padding_bottom := 1
## Moves the whole cursor, for an object that isn't centered in its rectangle.
@export var nudge := Vector2.ZERO
## The smallest area the brackets wrap, so a tiny object doesn't squeeze them together.
@export var min_area := Vector2.ZERO
@export_group("Following")
## Moves to the Control that takes the keyboard or gamepad focus inside `focus_root`.
@export var follow_focus := true
## The menu whose Controls this follows. The cursor's parent when empty.
@export var focus_root: Node

var _target_control: Control
var _target_sprite: Sprite2D
var _has_fixed_rect := false


func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = CURSOR_Z_INDEX
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	self_modulate.a = 0.0
	if follow_focus:
		get_viewport().gui_focus_changed.connect(_on_gui_focus_changed)
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null:
			_on_gui_focus_changed(focused)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if is_instance_valid(_target_control) and _target_control.is_visible_in_tree():
		_apply_rect(_target_control.get_global_transform() * Rect2(Vector2.ZERO, _target_control.size))
	elif is_instance_valid(_target_sprite) and _target_sprite.is_visible_in_tree():
		_apply_rect(_target_sprite.get_global_transform() * _target_sprite.get_rect())
	elif not _has_fixed_rect:
		self_modulate.a = 0.0


## Wraps a Control and keeps following it.
func follow(control: Control) -> void:
	_target_control = control
	_target_sprite = null
	_has_fixed_rect = false
	_process(0.0)


## Wraps the visible frame of a Sprite2D and keeps following it.
func follow_sprite(sprite: Sprite2D) -> void:
	_target_sprite = sprite
	_target_control = null
	_has_fixed_rect = false
	_process(0.0)


## Wraps an area given in the same coordinates as the cursor's canvas and stays there.
func fit_to_rect(rect: Rect2) -> void:
	_target_control = null
	_target_sprite = null
	_has_fixed_rect = true
	_apply_rect(rect)


func clear_target() -> void:
	_target_control = null
	_target_sprite = null
	_has_fixed_rect = false
	self_modulate.a = 0.0


func _on_gui_focus_changed(control: Control) -> void:
	var root := focus_root if focus_root != null else get_parent()
	if root != null and (control == root or root.is_ancestor_of(control)):
		follow(control)


func _apply_rect(rect: Rect2) -> void:
	var missing := (min_area - rect.size).max(Vector2.ZERO)
	var area := rect.grow_individual(missing.x / 2.0, missing.y / 2.0, missing.x / 2.0, missing.y / 2.0)
	var top_left := area.position - Vector2(padding_left, padding_top) - FRAME_INSET + nudge
	var bottom_right := area.end + Vector2(padding_right, padding_bottom) + FRAME_INSET + nudge
	position = top_left.round()
	size = (bottom_right - top_left).round()
	self_modulate.a = 1.0
