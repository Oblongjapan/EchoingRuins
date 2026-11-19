extends CanvasLayer
## Shows lines of dialogue on top of the game by reusing Management.tscn as a text screen.
## Every tile shows a frame: Background for most of the grid, a Horizontal Edge for the text row and the
## speaker's Speaker tile (Tile 7 for the Alien, Tile 9 for anyone else), with the text on 'CDhorizontal'.
## Each line stays until the player clicks anywhere or presses Z, X, C or Enter. Add this node to the tree,
## then `await play(lines)`. The caller pauses the game around it; this layer keeps running while the tree is paused.

signal _advance_requested

const MANAGEMENT_SCENE := preload("res://Scenes/Management/Management.tscn")
const Frames = preload("res://Scripts/Management/UI/ManagementFrames.gd")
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

## Plays each line in order and returns after the last one is dismissed.
## A line is a Dictionary: {"text": String, "speaker": ManagementFrames.SPEAKER_*}.
func play(lines: Array) -> void:
	_management = MANAGEMENT_SCENE.instantiate()
	_management.dialogue_mode = true
	add_child(_management)
	for i in lines.size():
		var line: Dictionary = lines[i]
		var page := _build_page(str(line["text"]), int(line["speaker"]))
		if i == 0:
			_management.set_page_instant(page)
		else:
			await _management.go_to(page)
		_shown_at_msec = Time.get_ticks_msec()
		_waiting = true
		await _advance_requested
		_waiting = false
	_management.queue_free()

func _build_page(text: String, speaker: int) -> Dictionary:
	var frames := []
	frames.resize(10)
	frames.fill(Frames.BACKGROUND)
	frames[7] = Frames.H_EDGE
	frames[8] = Frames.H_EDGE
	frames[9] = Frames.H_EDGE
	frames[7 if speaker == Frames.SPEAKER_ALIEN else 9] = speaker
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
