@tool
extends VBoxContainer
## Lists every sound of SoundLevels with a play button and a level slider. Only one sound plays at a time, so pressing
## another play button switches straight to it to compare. Levels are saved to SoundLevels.PATH as they change.

const SFX_REPEAT_GAP := 0.6
const SAVE_DELAY := 0.4

var _levels: SoundLevels
var _player := AudioStreamPlayer.new()
var _repeat_timer := Timer.new()
var _save_timer := Timer.new()
var _loop := CheckBox.new()
var _status := Label.new()
var _rows := {}
var _streams := {}
var _playing_key := &""

func _ready() -> void:
	custom_minimum_size.y = 320.0
	_levels = load(SoundLevels.PATH) as SoundLevels
	if _levels == null:
		_levels = SoundLevels.new()
		ResourceSaver.save(_levels, SoundLevels.PATH)
	_levels.changed.connect(_refresh)
	add_child(_player)
	_player.finished.connect(_on_finished)
	_repeat_timer.one_shot = true
	_repeat_timer.timeout.connect(_play_current)
	add_child(_repeat_timer)
	_save_timer.one_shot = true
	_save_timer.timeout.connect(_save)
	add_child(_save_timer)
	_build_toolbar()
	_build_rows()

func _exit_tree() -> void:
	if _save_timer.time_left > 0.0:
		_save()
	_stop()

func _build_toolbar() -> void:
	var toolbar := HBoxContainer.new()
	var stop := Button.new()
	stop.text = "Stop"
	stop.pressed.connect(_stop)
	toolbar.add_child(stop)
	_loop.text = "Loop"
	_loop.tooltip_text = "Keeps replaying the sound, so its level can be adjusted while it plays."
	_loop.button_pressed = true
	toolbar.add_child(_loop)
	_status.text = "Changes are saved to %s" % SoundLevels.PATH
	_status.modulate = Color(1.0, 1.0, 1.0, 0.6)
	toolbar.add_child(_status)
	add_child(toolbar)

func _build_rows() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	add_child(scroll)
	var group := ""
	for sound: Dictionary in SoundLevels.SOUNDS:
		if sound["group"] != group:
			group = sound["group"]
			var header := Label.new()
			header.text = group
			header.add_theme_font_size_override("font_size", 16)
			list.add_child(header)
		list.add_child(_build_row(sound))

func _build_row(sound: Dictionary) -> Control:
	var key: StringName = sound["key"]
	var row := HBoxContainer.new()
	var play := Button.new()
	play.custom_minimum_size.x = 36.0
	play.pressed.connect(_toggle_play.bind(key))
	row.add_child(play)
	var label := Label.new()
	label.text = sound["label"]
	label.custom_minimum_size.x = 260.0
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = SoundLevels.MIN_DB
	slider.max_value = SoundLevels.MAX_DB
	slider.step = 0.1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_set_level.bind(key))
	row.add_child(slider)
	var spin := SpinBox.new()
	spin.min_value = SoundLevels.MIN_DB
	spin.max_value = SoundLevels.MAX_DB
	spin.step = 0.1
	spin.suffix = "dB"
	spin.value_changed.connect(_set_level.bind(key))
	row.add_child(spin)
	var reset := Button.new()
	reset.text = "Reset"
	reset.tooltip_text = "Back to the default level in SoundLevels.gd."
	reset.pressed.connect(_reset_level.bind(key))
	row.add_child(reset)
	_rows[key] = {"play": play, "slider": slider, "spin": spin}
	_refresh_row(key)
	return row

func _refresh() -> void:
	for key: StringName in _rows:
		_refresh_row(key)

func _refresh_row(key: StringName) -> void:
	var row: Dictionary = _rows[key]
	var level := _level(key)
	(row["slider"] as HSlider).set_value_no_signal(level)
	(row["spin"] as SpinBox).set_value_no_signal(level)
	(row["play"] as Button).text = "■" if key == _playing_key else "▶"

func _level(key: StringName) -> float:
	return float(_levels.get(String(key) + "_db"))

func _set_level(value: float, key: StringName) -> void:
	_levels.set(String(key) + "_db", value)
	_refresh_row(key)
	if key == _playing_key:
		_player.volume_db = value
	_status.text = "Unsaved changes..."
	_save_timer.start(SAVE_DELAY)

func _reset_level(key: StringName) -> void:
	_set_level(float(SoundLevels.new().get(String(key) + "_db")), key)

func _save() -> void:
	var error := ResourceSaver.save(_levels, SoundLevels.PATH)
	_status.text = "Saved to %s" % SoundLevels.PATH if error == OK else "Could not save (error %d)" % error

func _toggle_play(key: StringName) -> void:
	var previous := _playing_key
	_stop()
	if previous != key:
		_playing_key = key
		_play_current()
		_refresh_row(key)

func _stop() -> void:
	var previous := _playing_key
	_playing_key = &""
	_repeat_timer.stop()
	_player.stop()
	if _rows.has(previous):
		_refresh_row(previous)

func _play_current() -> void:
	var stream := _stream(_playing_key)
	if stream == null:
		_stop()
		return
	_player.stream = stream
	_player.volume_db = _level(_playing_key)
	_player.play()

func _on_finished() -> void:
	if _playing_key == &"" or not _loop.button_pressed:
		_stop()
		return
	if _sound(_playing_key)["group"] == "Music":
		_play_current()
	else:
		_repeat_timer.start(SFX_REPEAT_GAP)

func _sound(key: StringName) -> Dictionary:
	for sound: Dictionary in SoundLevels.SOUNDS:
		if sound["key"] == key:
			return sound
	return {}

func _stream(key: StringName) -> AudioStream:
	if not _streams.has(key):
		var sound := _sound(key)
		if sound.has("path"):
			_streams[key] = load(sound["path"])
		elif sound.get("generator") == &"recording_tick":
			_streams[key] = RecordingTick.make(1800.0)
	return _streams.get(key)
