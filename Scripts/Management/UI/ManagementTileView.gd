extends RefCounted
## Wraps one ManagementTile instance and drives its Flip animation at runtime.
##
## The scene's Flip animation is shared between all tile instances, so each wrapper builds a private
## copy and rewrites its Sprite2D 'frame' keys (start frame at 0s, end frame at 1.5s) before playing.
## The key between them (the face shown after the first half turn) is the Tile Back, frame 0.

const Frames = preload("res://Scripts/Management/UI/ManagementFrames.gd")

enum FlipSpeed { FASTEST, FAST, MID, SLOW, SLOWEST }

const SPEED_MODIFIERS := [4.0, 2.0, 1.0, 0.5, 0.25]
const FLIP_ANIMATION := &"Flip"
const RESET_ANIMATION := &"RESET"
const FLIP_LENGTH := 2.0
const START_KEY := 0
const MID_KEY := 1
const END_KEY := 2

var sprite: Sprite2D
var player: AnimationPlayer
var target_frame := 0

var _flip: Animation
var _frame_track := -1


func _init(tile: Sprite2D) -> void:
	sprite = tile
	target_frame = tile.frame
	player = tile.get_node("AnimationPlayer") as AnimationPlayer
	_flip = player.get_animation(FLIP_ANIMATION).duplicate() as Animation
	for i in _flip.get_track_count():
		if _flip.track_get_path(i) == NodePath(".:frame"):
			_frame_track = i
	var library := AnimationLibrary.new()
	library.add_animation(FLIP_ANIMATION, _flip)
	library.add_animation(RESET_ANIMATION, player.get_animation(RESET_ANIMATION).duplicate() as Animation)
	player.remove_animation_library(&"")
	player.add_animation_library(&"", library)


static func duration(speed: int) -> float:
	return FLIP_LENGTH / SPEED_MODIFIERS[speed]


## Starts the Flip after `delay` seconds. Callers wait for duration(speed) + delay, then call finish().
func flip(end_frame: int, speed: int, delay: float = 0.0) -> void:
	target_frame = end_frame
	_flip.track_set_key_value(_frame_track, START_KEY, sprite.frame)
	_flip.track_set_key_value(_frame_track, MID_KEY, Frames.BACK)
	_flip.track_set_key_value(_frame_track, END_KEY, end_frame)
	if delay > 0.0:
		await sprite.get_tree().create_timer(delay).timeout
	player.speed_scale = SPEED_MODIFIERS[speed]
	player.play(FLIP_ANIMATION)


## Snaps the tile to its final state once its Flip has run.
func finish() -> void:
	player.stop()
	sprite.scale = Vector2.ONE
	sprite.frame = target_frame


func set_frame(frame: int) -> void:
	target_frame = frame
	sprite.frame = frame
