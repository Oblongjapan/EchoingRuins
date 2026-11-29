extends Control

const GAME_SCENE := "res://Scenes/BaseGame/Game.tscn"

# Animation times (just before each text/box change) where playback waits for a button press.
const HOLD_TIMES: Array[float] = [21.9, 25.9, 29.9, 33.9, 37.85, 41.95, 45.9]
const ARROW_INSET := Vector2(6, 6)
const IDLE_MIN_LOOP_LENGTH := 0.4
const IDLE_MAX_LOOP_LENGTH := 1.5
const IDLE_LOOP_MATCH_KEYS := 5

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

# While paused, loop a repeated sequence of background frames around the hold point.
func _start_idle_background(hold_position: float) -> void:
	var held_frame := _frame_at(hold_position)
	var best_start_index := -1
	var best_end_index := -1
	var best_match_count := IDLE_LOOP_MATCH_KEYS - 1
	var best_distance := INF
	for start_index in _frame_times.size():
		var start_time := _frame_times[start_index]
		if start_time > hold_position:
			break
		if start_time < hold_position - IDLE_MAX_LOOP_LENGTH:
			continue
		for end_index in range(start_index + 1, _frame_times.size()):
			var loop_length := _frame_times[end_index] - start_time
			if loop_length > IDLE_MAX_LOOP_LENGTH:
				break
			if loop_length < IDLE_MIN_LOOP_LENGTH or _frame_values[start_index] != _frame_values[end_index]:
				continue
			var match_count := 0
			while (
				start_index + match_count < _frame_values.size()
				and end_index + match_count < _frame_values.size()
				and _frame_values[start_index + match_count] == _frame_values[end_index + match_count]
			):
				match_count += 1
			if match_count < IDLE_LOOP_MATCH_KEYS:
				continue
			var phase := start_time + fposmod(hold_position - start_time, loop_length)
			if _frame_at(phase) != held_frame:
				continue
			var distance := hold_position - start_time
			if match_count > best_match_count or (match_count == best_match_count and distance < best_distance):
				best_start_index = start_index
				best_end_index = end_index
				best_match_count = match_count
				best_distance = distance
	if best_start_index < 0:
		_idle_length = 0.0
		push_error("Intro background has no repeatable frame cycle at %.3f seconds." % hold_position)
		return
	_idle_start = _frame_times[best_start_index]
	_idle_length = _frame_times[best_end_index] - _idle_start
	_idle_elapsed = hold_position - _idle_start

func _update_idle_background() -> void:
	if _idle_length <= 0.0:
		return
	var cursor := _idle_start + fposmod(_idle_elapsed, _idle_length)
	_background.frame = _frame_at(cursor)

func _frame_at(position: float) -> int:
	var frame := _frame_values[0]
	for i in _frame_times.size():
		if _frame_times[i] > position:
			break
		frame = _frame_values[i]
	return frame

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"action") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	if _waiting:
		_next_hold += 1
		_arrow.hide()
		if _next_hold < HOLD_TIMES.size():
			_anim.seek(HOLD_TIMES[_next_hold], true)
			_hold()
		else:
			_waiting = false
			_anim.play()
	elif _finished:
		Music.play_ui_sfx()
		get_tree().change_scene_to_file(GAME_SCENE)
