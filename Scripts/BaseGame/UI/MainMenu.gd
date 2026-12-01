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
	# Without a saved game there is nothing to continue, so the button is greyed out and can't be selected.
	continue_button.disabled = not ProgressSave.has_save()
	new_game_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("action") and not event.is_echo():
		var viewport := get_viewport()
		var focused_control := viewport.gui_get_focus_owner()
		if focused_control is Button:
			viewport.set_input_as_handled()
			focused_control.pressed.emit()

var _confirming_new_game := false

func _on_new_game_pressed() -> void:
	if _confirming_new_game:
		return
	Music.play_ui_sfx()
	# Starting over deletes the saved file, so the player has to confirm it. First time players aren't asked.
	if ProgressSave.has_save() and not await _confirm_erase_save():
		return
	ProgressSave.clear_game_data()
	Story.reset()
	get_tree().change_scene_to_file(INTRO_SCENE)

func _confirm_erase_save() -> bool:
	_confirming_new_game = true
	var explainer := StoryPlayer.TUTORIAL_SCENE.instantiate()
	add_child(explainer)
	var confirmed: bool = await explainer.ask_choice(
		"Erase Saved Game?",
		"A New Game deletes your saved progress. Start over?",
		false,
	)
	explainer.queue_free()
	await get_tree().process_frame
	_confirming_new_game = false
	if not confirmed:
		new_game_button.grab_focus()
	return confirmed

# Resume the latest save when available; otherwise keep the intro-skip behavior.
func _on_continue_pressed() -> void:
	if not ProgressSave.has_save():
		return
	Music.play_ui_sfx()
	if ProgressSave.are_writes_suspended():
		# The run in memory went past what was saved (the Final Choice), so Continue loads the saved file instead.
		ProgressSave.resume_writes()
		Story.reload_from_save()
		Economy.reload_story_progress()
	ProgressSave.request_continue()
	get_tree().change_scene_to_file(GAME_SCENE)

func _on_options_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().change_scene_to_file(OPTIONS_SCENE)

func _on_exit_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().quit()
