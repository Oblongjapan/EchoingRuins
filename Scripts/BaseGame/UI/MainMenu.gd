extends Control

const INTRO_SCENE := "res://Scenes/BaseGame/UI/IntroPlaceholder.tscn"
const OPTIONS_SCENE := "res://Scenes/BaseGame/UI/OptionsMenu.tscn"

@onready var new_game_button: Button = $CenterContainer/VBox/NewGameButton
@onready var options_button: Button = $CenterContainer/VBox/OptionsButton
@onready var exit_button: Button = $CenterContainer/VBox/ExitButton

func _ready() -> void:
	Music.play_menu_music()
	new_game_button.pressed.connect(_on_new_game_pressed)
	options_button.pressed.connect(_on_options_pressed)
	exit_button.pressed.connect(_on_exit_pressed)
	new_game_button.grab_focus()

func _on_new_game_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().change_scene_to_file(INTRO_SCENE)

func _on_options_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().change_scene_to_file(OPTIONS_SCENE)

func _on_exit_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().quit()
