extends Control

const GAME_SCENE := "res://Scenes/BaseGame/Game.tscn"

@onready var play_button: Button = $CenterContainer/VBox/PlayButton
@onready var exit_button: Button = $CenterContainer/VBox/ExitButton

func _ready() -> void:
	play_button.pressed.connect(func() -> void: get_tree().change_scene_to_file(GAME_SCENE))
	exit_button.pressed.connect(func() -> void: get_tree().quit())
	play_button.grab_focus()
