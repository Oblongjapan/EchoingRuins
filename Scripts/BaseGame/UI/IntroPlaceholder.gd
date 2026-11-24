extends Control

const GAME_SCENE := "res://Scenes/BaseGame/Game.tscn"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"action") and not event.is_echo():
		get_viewport().set_input_as_handled()
		Music.play_ui_sfx()
		get_tree().change_scene_to_file(GAME_SCENE)
