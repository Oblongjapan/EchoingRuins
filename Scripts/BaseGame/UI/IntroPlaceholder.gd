extends Control

const GAME_SCENE := "res://Scenes/BaseGame/Game.tscn"

# Animation times (just before each text/box change) where playback waits for a button press.
const HOLD_TIMES: Array[float] = [21.9, 25.9, 29.9, 33.9, 37.85, 41.95, 45.9]
const ARROW_INSET := Vector2(6, 6)
# How much of the preceding background frame cycle is replayed while waiting, and how long the last frame lasts.
const IDLE_WINDOW := 1.0
const IDLE_TAIL := 0.13

@onready var _anim: AnimationPlayer = $AnimationPlayer
@onready var _box: TextureRect = $TextureRect
@onready var _arrow: Polygon2D = $ContinueArrow
@onready var _background: Sprite2D = $Background
@onready var _label: Label = $Label
@onready var _box_icon: TextureRect = $TextureRect/Icon

var _next_hold := 0
var _waiting := false
var _finished := false
var _frame_times: Array[float] = []
var _frame_values: Array[int] = []
var _idle_start := 0.0
var _idle_length := 0.0
var _idle_elapsed := 0.0

func _ready() -> void:
	# Run after the AnimationPlayer so the label's vertical centering isn't overwritten by its position track.
	process_priority = 100
	_anim.animation_finished.connect(func(_name: StringName) -> void: _finished = true)
	var animation := _anim.get_animation(_anim.autoplay)
	var track := animation.find_track(^"Background:frame", Animation.TYPE_VALUE)
	for key in animation.track_get_key_count(track):
		_frame_times.append(animation.track_get_key_time(track, key))
		_frame_values.append(animation.track_get_key_value(track, key))
	var flash := create_tween().set_loops()
	flash.tween_property(_arrow, "modulate:a", 0.0, 0.4)
	flash.tween_property(_arrow, "modulate:a", 1.0, 0.4)

func _process(delta: float) -> void:
	_center_label_on_box()
	if _waiting:
		_idle_elapsed += delta
		_update_idle_background()
		return
	if _next_hold >= HOLD_TIMES.size() or not _anim.is_playing():
		return
	if _anim.current_animation_position >= HOLD_TIMES[_next_hold]:
		_hold()

# The label shrinks to fit its text, so its vertical alignment can't center it; position it on the box instead.
func _center_label_on_box() -> void:
	# Only the dialogue box (the one showing the icon) is centered; the intro cards keep their authored positions.
	if not _box_icon.visible:
		return
	var box_center_y := _box.position.y + _box.size.y * _box.scale.y / 2.0
	_label.position.y = roundf(box_center_y - _label.size.y * _label.scale.y / 2.0)

func _hold() -> void:
	_anim.pause()
	_arrow.position = _box.position + _box.size * _box.scale - ARROW_INSET
	_arrow.show()
	_waiting = true
	_start_idle_background(_anim.current_animation_position)

# While paused, replay the last second of background frames so the backdrop keeps animating.
func _start_idle_background(hold_position: float) -> void:
	_idle_start = hold_position
	for time in _frame_times:
		if time <= hold_position and time >= hold_position - IDLE_WINDOW:
			_idle_start = minf(_idle_start, time)
	_idle_length = hold_position - _idle_start + IDLE_TAIL
	_idle_elapsed = hold_position - _idle_start

func _update_idle_background() -> void:
	var cursor := _idle_start + fposmod(_idle_elapsed, _idle_length)
	var frame := _background.frame
	for i in _frame_times.size():
		if _frame_times[i] > cursor:
			break
		if _frame_times[i] >= _idle_start:
			frame = _frame_values[i]
	_background.frame = frame

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"action") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if _waiting:
		_waiting = false
		_next_hold += 1
		_arrow.hide()
		_anim.play()
	elif _finished:
		Music.play_ui_sfx()
		get_tree().change_scene_to_file(GAME_SCENE)
