extends Control
class_name OptionsMenu

signal closed

const MAIN_MENU_SCENE := "res://Scenes/BaseGame/UI/MainMenu.tscn"

@onready var bgm_slider: HSlider = $CenterContainer/VBox/BgmSlider
@onready var sfx_slider: HSlider = $CenterContainer/VBox/SfxSlider
@onready var back_button: Button = $CenterContainer/VBox/BackButton

var _embedded_in_pause_menu := false


func _ready() -> void:
	bgm_slider.value = Music.get_bgm_volume()
	sfx_slider.value = Music.get_sfx_volume()
	bgm_slider.value_changed.connect(Music.set_bgm_volume)
	sfx_slider.value_changed.connect(Music.set_sfx_volume)
	back_button.pressed.connect(_on_back_pressed)
	back_button.grab_focus()


func setup_embedded() -> void:
	_embedded_in_pause_menu = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("action"):
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner is Button and is_ancestor_of(focus_owner):
			get_viewport().set_input_as_handled()
			(focus_owner as Button).pressed.emit()
	elif event.is_action_pressed("special"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()

func _on_back_pressed() -> void:
	Music.play_ui_sfx()
	if _embedded_in_pause_menu:
		closed.emit()
	else:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)
