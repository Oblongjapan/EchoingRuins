class_name ButtonCallouts
extends Control
## The "[Z] Confirm   [X] Back" hints along the bottom of the menus. Instance Scenes/BaseGame/UI/ButtonCallouts.tscn.
## The key or button shown follows the input method the player used last, and the player's own bindings.

@export var confirm_text := "Confirm"
@export var back_text := "Back"
## Gameplay inputs from Controls.GAMEPLAY_INPUTS.
@export var confirm_input := "action"
@export var back_input := "special"
@export var show_confirm := true
@export var show_back := true

@onready var _confirm_label: Label = $Row/Confirm
@onready var _back_label: Label = $Row/Back


func _ready() -> void:
	Controls.input_method_changed.connect(refresh)
	Controls.bindings_changed.connect(refresh)
	refresh()


## Changes what the hints say. An empty text hides that hint.
func set_texts(confirm: String, back: String) -> void:
	confirm_text = confirm
	back_text = back
	show_confirm = confirm != ""
	show_back = back != ""
	refresh()


func refresh() -> void:
	_confirm_label.visible = show_confirm
	_back_label.visible = show_back
	_confirm_label.text = "[%s] %s" % [Controls.get_current_callout(confirm_input), confirm_text]
	_back_label.text = "[%s] %s" % [Controls.get_current_callout(back_input), back_text]
