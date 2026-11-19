extends Node
## Turns off all input events while it is in the tree, so nothing (pause menu, respawn, form changes, Time Shift)
## reacts to the player during a scripted moment. Free it to give the controls back.
## Polling (Input.is_action_pressed) still works, so scripted characters drive themselves with PlayerCharacter.scripted_axis.

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_viewport().set_disable_input(true)

func _exit_tree() -> void:
	var viewport := get_viewport()
	if viewport != null:
		viewport.set_disable_input(false)
