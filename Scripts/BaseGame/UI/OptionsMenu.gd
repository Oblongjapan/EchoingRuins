extends Control

const MAIN_MENU_SCENE := "res://Scenes/BaseGame/UI/MainMenu.tscn"

@onready var bgm_slider: HSlider = $CenterContainer/VBox/BgmSlider
@onready var sfx_slider: HSlider = $CenterContainer/VBox/SfxSlider
@onready var back_button: Button = $CenterContainer/VBox/BackButton

func _ready() -> void:
	bgm_slider.value = Music.get_bgm_volume()
	sfx_slider.value = Music.get_sfx_volume()
	bgm_slider.value_changed.connect(Music.set_bgm_volume)
	sfx_slider.value_changed.connect(Music.set_sfx_volume)
	back_button.pressed.connect(_on_back_pressed)
	back_button.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("special") and not event.is_echo():
		_on_back_pressed()
		get_viewport().set_input_as_handled()

func _on_back_pressed() -> void:
	Music.play_ui_sfx()
	get_tree().change_scene_to_file(MAIN_MENU_SCENE)
