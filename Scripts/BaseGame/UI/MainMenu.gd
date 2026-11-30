extends Control

const INTRO_SCENE := "res://Scenes/BaseGame/UI/IntroPlaceholder.tscn"
const GAME_SCENE := "res://Scenes/BaseGame/Game.tscn"
const OPTIONS_SCENE := "res://Scenes/BaseGame/UI/OptionsMenu.tscn"

@onready var new_game_button: Button = $CenterContainer/VBox/NewGameButton
@onready var continue_button: Button = $CenterContainer/VBox/ContinueButton
@onready var options_button: Button = $CenterContainer/VBox/OptionsButton
@onready var exit_button: Button = $CenterContainer/VBox/ExitButton

func _ready() -> void:
	Music.play_menu_music()
	new_game_button.pressed.connect(_on_new_game_pressed)
	continue_button.pressed.connect(_on_continue_pressed)
	options_button.pressed.connect(_on_options_pressed)
	exit_button.pressed.connect(_on_exit_pressed)
	new_game_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("action") and not event.is_echo():
		var viewport := get_viewport()
		var focused_control := viewport.gui_get_focus_owner()
		if focused_control is Button:
			viewport.set_input_as_handled()
			focused_control.pressed.emit()

func _on_new_game_pressed() -> void:
	Music.play_ui_sfx()
	ProgressSave.clear_game_data()
	Story.reset()
	get_tree().change_scene_to_file(INTRO_SCENE)

# Resume the latest save when available; otherwise keep the intro-skip behavior.
func _on_continue_pressed() -> void:
	Music.play_ui_sfx()
	if ProgressSave.has_save():
		ProgressSave.request_continue()
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_options_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().change_scene_to_file(OPTIONS_SCENE)

func _on_exit_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().quit()
