extends Node

const BGM: AudioStream = preload("res://Audio/Music/ShiftingBGM.wav")
const BOSS_BGM: AudioStream = preload("res://Audio/Music/Boss battle music.wav")

var player: AudioStreamPlayer
var _volume_tween: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.stream = BGM
	player.finished.connect(player.play)
	add_child(player)
	player.play()

func play_boss_music() -> void:
	_play_track(BOSS_BGM)

func play_regular_music() -> void:
	_play_track(BGM)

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
