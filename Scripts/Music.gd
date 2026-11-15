extends Node

const BGM: AudioStream = preload("res://Audio/Music/ShiftingBGM.wav")

var player: AudioStreamPlayer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	player = AudioStreamPlayer.new()
	player.stream = BGM
	player.finished.connect(player.play)
	add_child(player)
	player.play()
