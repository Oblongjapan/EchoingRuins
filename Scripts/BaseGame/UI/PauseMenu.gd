extends CanvasLayer
class_name PauseMenu
## Overlay that pauses the whole scene tree (physics, processing, timers, input)
## while it is open. It keeps running itself via PROCESS_MODE_ALWAYS.

signal restart_checkpoint_requested

const MAIN_MENU_SCENE := "res://Scenes/BaseGame/UI/MainMenu.tscn"

@onready var root: Control = $Root
@onready var resume_button: Button = $Root/CenterContainer/Panel/Margin/VBox/ResumeButton
@onready var checkpoint_button: Button = $Root/CenterContainer/Panel/Margin/VBox/CheckpointButton
@onready var restart_button: Button = $Root/CenterContainer/Panel/Margin/VBox/RestartButton
@onready var main_menu_button: Button = $Root/CenterContainer/Panel/Margin/VBox/MainMenuButton
@onready var exit_button: Button = $Root/CenterContainer/Panel/Margin/VBox/ExitButton

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.hide()
	resume_button.pressed.connect(close)
	checkpoint_button.pressed.connect(_on_restart_checkpoint_pressed)
	restart_button.pressed.connect(_on_restart_game_pressed)
	main_menu_button.pressed.connect(_on_main_menu_pressed)
	exit_button.pressed.connect(_on_exit_pressed)

func _unhandled_input(event: InputEvent) -> void:
	var toggle := event.is_action_pressed("pause") and not event.is_echo()
	var back := is_open() and event.is_action_pressed("ui_cancel") and not event.is_echo()
	if toggle or back:
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()

func is_open() -> bool:
	return root.visible

func open() -> void:
	get_tree().paused = true
	root.show()
	resume_button.grab_focus()

func close() -> void:
	root.hide()
	get_tree().paused = false

func _on_restart_checkpoint_pressed() -> void:
	close()
	restart_checkpoint_requested.emit()

func _on_restart_game_pressed() -> void:
	close()
	get_tree().reload_current_scene()

func _on_main_menu_pressed() -> void:
	close()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)

func _on_exit_pressed() -> void:
	get_tree().quit()
