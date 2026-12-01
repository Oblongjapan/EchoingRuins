@tool
class_name Door
extends AnimatableBody2D

const TILE_SIZE := 4
# Everything a Switch can control (Doors, FireThrowers, Updrafts) joins this group and implements set_switch_pressed().
const LINK_GROUP_PREFIX := "switch_link_"
const OPEN_SOUND := "res://Audio/SFX/Door opening.wav"

# Origin is the top-left corner so the door lines up with the tile grid.
@export_range(1, 32) var height_tiles: int = 3:
	set(value):
		height_tiles = value
		_refresh()
@export var door_sprite: Texture2D:
	set(value):
		door_sprite = value
		queue_redraw()
@export var opening_speed := 60.0
@export var closing_speed := 30.0
@export_range(0.0, 2.0, 0.05) var opening_delay := 0.25
# Switches with the same link_id open this door.
@export var link_id: StringName = &""
# The door starts open and closes while its link_id is activated, and reopens when it is released.
@export var start_open := false

var _closed_pos: Vector2
var _offset := 0.0  # how far the door has slid up, in pixels
var _pressed_switches := 0
var _checkpoint_completed := false
var _opening_delay_remaining := 0.0
var _last_motion_direction := 0.0
var _shape := RectangleShape2D.new()
var _open_audio: AudioStreamPlayer2D

@onready var _collision: CollisionShape2D = $CollisionShape2D

func _ready() -> void:
	_collision.shape = _shape
	_refresh()
	if Engine.is_editor_hint():
		return
	_closed_pos = position
	if start_open:
		_offset = height_tiles * TILE_SIZE
		position = _closed_pos + Vector2.UP.rotated(rotation) * _offset
		_refresh()
	if link_id != &"":
		add_to_group(LINK_GROUP_PREFIX + link_id)
	if ResourceLoader.exists(OPEN_SOUND):
		_open_audio = AudioStreamPlayer2D.new()
		_open_audio.stream = load(OPEN_SOUND)
		_open_audio.bus = &"SFX"
		_open_audio.volume_db = SoundLevels.db(&"door_open")
		add_child(_open_audio)

# Local y above which the door is hidden: the door's closed top edge, i.e. the
# bottom of the tile it retracts into.
func _clip_y() -> float:
	if Engine.is_editor_hint():
		return 0.0
	return clampf(roundf(_offset), 0.0, height_tiles * TILE_SIZE)

func _draw() -> void:
	if door_sprite == null:
		return
	var sprite_size := door_sprite.get_size()
	var clip := _clip_y()
	for i in height_tiles:
		var tile_top := i * TILE_SIZE
		var top := maxf(tile_top, clip)
		var h := tile_top + TILE_SIZE - top
		if h <= 0.0:
			continue
		var src_y := (top - tile_top) / TILE_SIZE * sprite_size.y
		var src_height := h / TILE_SIZE * sprite_size.y
		var src := Rect2(0, src_y, sprite_size.x, src_height)
		draw_texture_rect_region(door_sprite, Rect2(0, top, TILE_SIZE, h), src)

func _refresh() -> void:
	if _collision == null:
		return
	var clip := _clip_y()
	var visible_height := height_tiles * TILE_SIZE - clip
	_shape.size = Vector2(TILE_SIZE, maxf(visible_height, 0.01))
	_collision.position = Vector2(TILE_SIZE / 2.0, clip + visible_height / 2.0)
	_collision.set_deferred("disabled", visible_height <= 0.0)
	queue_redraw()

# Called by switches; the door stays open while any linked switch is pressed.
func set_switch_pressed(pressed: bool) -> void:
	var was_open := _wants_open()
	_pressed_switches = maxi(_pressed_switches + (1 if pressed else -1), 0)
	if not was_open and _wants_open():
		_opening_delay_remaining = opening_delay
	elif not _wants_open():
		_opening_delay_remaining = 0.0

func _wants_open() -> bool:
	return (_pressed_switches > 0) != start_open

# Called by a Checkpoint with the same link ID once it is reached: the door then behaves as if a switch stays pressed.
func set_checkpoint_completed() -> void:
	if _checkpoint_completed:
		return
	_checkpoint_completed = true
	set_switch_pressed(true)

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var target := 0.0
	if _wants_open():
		target = height_tiles * TILE_SIZE
		if _opening_delay_remaining > 0.0:
			_opening_delay_remaining = maxf(_opening_delay_remaining - delta, 0.0)
			if _opening_delay_remaining > 0.0:
				return
	var speed := opening_speed if target > _offset else closing_speed
	var new_offset := move_toward(_offset, target, speed * delta)
	if new_offset == _offset:
		_last_motion_direction = 0.0
		return
	var motion_direction := signf(new_offset - _offset)
	if motion_direction != _last_motion_direction and _open_audio:
		_open_audio.play()
	_last_motion_direction = motion_direction
	_offset = new_offset
	position = _closed_pos + Vector2.UP.rotated(rotation) * _offset
	_refresh()
