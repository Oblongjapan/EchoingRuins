extends Node

const BGM: AudioStream = preload("res://Audio/Music/ShiftingBGM.wav")
const BOSS_BGM: AudioStream = preload("res://Audio/Music/Boss battle music.wav")
const MENU_BGM: AudioStreamMP3 = preload("res://Audio/Music/Intro Loop + 8 bars intro.mp3")
const MINING_BGM: AudioStreamMP3 = preload("res://Audio/Music/Mining Sector.mp3")
const FURNACE_BGM: AudioStreamMP3 = preload("res://Audio/Music/Furnace Room.mp3")
const UI_SFX: AudioStream = preload("res://Audio/SFX/Switch trigger.wav")
const MENU_BPM := 110.0
const BEATS_PER_BAR := 4
const MENU_INTRO_BARS := 8
const MENU_LOOP_OFFSET := MENU_INTRO_BARS * BEATS_PER_BAR * 60.0 / MENU_BPM

var player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer
var _menu_track: AudioStreamMP3
var _mining_track: AudioStreamMP3
var _furnace_track: AudioStreamMP3
var _area_track: AudioStream = BGM
var _volume_tween: Tween
var _bgm_bus_index: int
var _sfx_bus_index: int

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bgm_bus_index = _ensure_audio_bus(&"BGM")
	_sfx_bus_index = _ensure_audio_bus(&"SFX")
	_menu_track = MENU_BGM.duplicate() as AudioStreamMP3
	_menu_track.loop = true
	_menu_track.loop_offset = MENU_LOOP_OFFSET
	_menu_track.bpm = MENU_BPM
	_menu_track.bar_beats = BEATS_PER_BAR
	_mining_track = MINING_BGM.duplicate() as AudioStreamMP3
	_mining_track.loop = true
	_furnace_track = FURNACE_BGM.duplicate() as AudioStreamMP3
	_furnace_track.loop = true
	player = AudioStreamPlayer.new()
	player.stream = _menu_track
	player.bus = &"BGM"
	player.finished.connect(player.play)
	add_child(player)
	player.play()
	sfx_player = AudioStreamPlayer.new()
	sfx_player.bus = &"SFX"
	add_child(sfx_player)

func set_bgm_volume(volume: float) -> void:
	AudioServer.set_bus_volume_linear(_bgm_bus_index, clampf(volume, 0.0, 1.0))

func get_bgm_volume() -> float:
	return AudioServer.get_bus_volume_linear(_bgm_bus_index)

func set_sfx_volume(volume: float) -> void:
	AudioServer.set_bus_volume_linear(_sfx_bus_index, clampf(volume, 0.0, 1.0))

func get_sfx_volume() -> float:
	return AudioServer.get_bus_volume_linear(_sfx_bus_index)

func play_ui_sfx() -> void:
	sfx_player.stream = UI_SFX
	sfx_player.play()

func play_menu_music() -> void:
	_play_track(_menu_track)

func play_boss_music() -> void:
	_play_track(BOSS_BGM)

func play_regular_music() -> void:
	_area_track = BGM
	_play_track(_area_track)

func play_mining_music() -> void:
	_area_track = _mining_track
	_play_track(_area_track)

func play_furnace_music() -> void:
	_area_track = _furnace_track
	_play_track(_area_track)

func play_area_music() -> void:
	_play_track(_area_track)

func fade_out(duration: float) -> void:
	_cancel_volume_fade()
	_volume_tween = create_tween()
	_volume_tween.tween_property(player, "volume_db", -80.0, duration)

func _play_track(stream: AudioStream) -> void:
	_cancel_volume_fade()
	player.volume_db = 0.0
	if player.stream == stream and player.playing:
		return
	player.stream = stream
	player.play()

func _cancel_volume_fade() -> void:
	if _volume_tween != null and _volume_tween.is_valid():
		_volume_tween.kill()
	_volume_tween = null

func _ensure_audio_bus(bus_name: StringName) -> int:
	var bus_index := AudioServer.get_bus_index(bus_name)
	if bus_index >= 0:
		return bus_index
	AudioServer.add_bus()
	bus_index = AudioServer.get_bus_count() - 1
	AudioServer.set_bus_name(bus_index, bus_name)
	AudioServer.set_bus_send(bus_index, &"Master")
	return bus_index
