extends CanvasLayer
## Shows lines of dialogue on top of the game by reusing Management.tscn as a text screen.
## The screen only displays text on the 'CDhorizontal' label; each line stays until the player clicks
## anywhere or presses Z, X, C or Enter. Add this node to the tree, then `await play(lines)`.
## The caller pauses the game around it; this layer keeps running while the tree is paused.

signal _advance_requested

const MANAGEMENT_SCENE := preload("res://Scenes/Management/Management.tscn")
const TEXT_LABEL := "CDhorizontal"
const ADVANCE_ACTIONS: Array[StringName] = [&"action", &"special", &"interact", &"ui_accept"]
# Ignores presses right after a line appears so a held button doesn't skip it.
const SKIP_LOCKOUT_MSEC := 250

var _management
var _waiting := false
var _shown_at_msec := 0

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

## Plays each String in `lines` in order and returns after the last one is dismissed.
func play(lines: Array) -> void:
	_management = MANAGEMENT_SCENE.instantiate()
	_management.dialogue_mode = true
	add_child(_management)
	for i in lines.size():
		var page := _build_page(lines[i])
		if i == 0:
			_management.set_page_instant(page)
		else:
			await _management.go_to(page)
		_shown_at_msec = Time.get_ticks_msec()
		_waiting = true
		await _advance_requested
		_waiting = false
	_management.queue_free()

func _build_page(text: String) -> Dictionary:
	var frames := []
	frames.resize(10)
	frames.fill(-1)
	return {"frames": frames, "labels": {TEXT_LABEL: text}, "actions": {}, "diagonals": true}

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if _waiting and not _management.busy and Time.get_ticks_msec() - _shown_at_msec >= SKIP_LOCKOUT_MSEC:
		var advance := event is InputEventMouseButton
		for action in ADVANCE_ACTIONS:
			if event.is_action_pressed(action):
				advance = true
		if advance:
			_advance_requested.emit()
	# Nothing else (pause menu, respawn, character swaps) reacts while dialogue is up.
	get_viewport().set_input_as_handled()
