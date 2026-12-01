extends Node

const BGM: AudioStream = preload("res://Audio/Music/ShiftingBGM.wav")
const BOSS_BGM: AudioStream = preload("res://Audio/Music/Boss battle music.wav")
const MENU_BGM: AudioStreamMP3 = preload("res://Audio/Music/Intro Loop + 8 bars intro.mp3")
const FURNACE_BGM: AudioStreamMP3 = preload("res://Audio/Music/Furnace Room.mp3")
const MINING_BGM: AudioStreamMP3 = preload("res://Audio/Music/Mining Sector.mp3")
const MAJ_STRONGHOLD_BGM: AudioStreamMP3 = preload("res://Audio/Music/MAJ STRONGHOLD.mp3")
const CINEMATIC_BGM_DUCK_DB := 10.0
const UI_SFX: AudioStream = preload("res://Audio/SFX/Switch trigger.wav")
const MENU_BPM := 110.0
const BEATS_PER_BAR := 4
const MENU_INTRO_BARS := 8
const MENU_LOOP_OFFSET := MENU_INTRO_BARS * BEATS_PER_BAR * 60.0 / MENU_BPM
## Camera bounds polygons (named like the Game's chapters) that have their own music.
const AREA_NAMES: Array[StringName] = [&"Chapter2", &"Chapter3", &"Chapter4", &"Chapter5", &"Chapter6"]

var player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer
var _menu_track: AudioStreamMP3
var _area_tracks := {}
## The SoundLevels key of every music track, by stream.
var _track_levels := {}
## The track play_regular_music() plays: the default BGM, or the music of the area the player is in.
var _regular_track: AudioStream = BGM
## True while the regular track is the one that should be playing, so area changes don't interrupt boss or menu music.
var _regular_active := false
var _volume_tween: Tween
var _bgm_volume_before_duck_db := 0.0
var _bgm_ducked := false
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
	_area_tracks[&"Chapter2"] = _looping(MINING_BGM)
	_area_tracks[&"Chapter3"] = _looping(FURNACE_BGM)
	_area_tracks[&"Chapter4"] = _area_tracks[&"Chapter2"]
	_area_tracks[&"Chapter5"] = _area_tracks[&"Chapter3"]
	_area_tracks[&"Chapter6"] = _looping(MAJ_STRONGHOLD_BGM)
	_track_levels = {
		BGM: &"shifting_bgm",
		BOSS_BGM: &"boss_bgm",
		_menu_track: &"menu_bgm",
		_area_tracks[&"Chapter2"]: &"mining_bgm",
		_area_tracks[&"Chapter3"]: &"furnace_bgm",
		_area_tracks[&"Chapter6"]: &"maj_stronghold_bgm",
	}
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
	sfx_player.volume_db = SoundLevels.db(&"ui_click")
	sfx_player.play()

func play_menu_music() -> void:
	_regular_active = false
	_play_track(_menu_track)

func play_boss_music() -> void:
	_regular_active = false
	_play_track(BOSS_BGM)

func play_regular_music() -> void:
	_regular_active = true
	_play_track(_regular_track)

## Sets the music of the area the player is in; an empty name or one without its own music means the default BGM.
func set_area(area_name: StringName) -> void:
	var track: AudioStream = _area_tracks.get(area_name, BGM)
	if track == _regular_track:
		return
	_regular_track = track
	if _regular_active:
		_play_track(_regular_track)

func fade_out(duration: float) -> void:
	_regular_active = false
	_cancel_volume_fade()
	_volume_tween = create_tween()
	_volume_tween.tween_property(player, "volume_db", -80.0, duration)

func duck_bgm(duration: float) -> void:
	if not _bgm_ducked:
		_bgm_volume_before_duck_db = player.volume_db
		_bgm_ducked = true
	_cancel_volume_fade()
	_volume_tween = create_tween()
	_volume_tween.tween_property(
		player,
		"volume_db",
		_bgm_volume_before_duck_db - CINEMATIC_BGM_DUCK_DB,
		duration
	)

func restore_bgm(duration: float) -> void:
	if not _bgm_ducked:
		return
	_cancel_volume_fade()
	_volume_tween = create_tween()
	_volume_tween.tween_property(player, "volume_db", _bgm_volume_before_duck_db, duration)
	_volume_tween.finished.connect(_on_bgm_restored)

func _on_bgm_restored() -> void:
	_bgm_ducked = false

func _play_track(stream: AudioStream) -> void:
	_cancel_volume_fade()
	player.volume_db = SoundLevels.db(_track_levels.get(stream, &"shifting_bgm"))
	if player.stream == stream and player.playing:
		return
	player.stream = stream
	player.play()

func _looping(track: AudioStreamMP3) -> AudioStreamMP3:
	var copy := track.duplicate() as AudioStreamMP3
	copy.loop = true
	return copy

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
