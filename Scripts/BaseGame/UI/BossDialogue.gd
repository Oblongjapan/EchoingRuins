extends CanvasLayer
## Overlay that shows lines of dialogue in Scenes/BaseGame/UI/DialogueBox.tscn: the speaker's icon on the left
## of the text box frame and the text on the right. Edit the layout in that scene.
## Each line stays until the player clicks anywhere or presses Z, X, C or Enter. Instantiate the scene, add it to
## the tree, then `await play(lines)`. The caller pauses the game around it; this layer keeps running while the tree is paused.

signal _advance_requested

const ADVANCE_ACTIONS: Array[StringName] = [&"action", &"special", &"interact", &"ui_accept"]
# Ignores presses right after a line appears so a held button doesn't skip it.
const SKIP_LOCKOUT_MSEC := 250

@onready var _box: Control = $Box
@onready var _speaker: Sprite2D = $Box/Speaker
@onready var _text: Label = $Box/Text

var _waiting := false
var _shown_at_msec := 0

func _ready() -> void:
	_box.hide()

## Plays each line in order and returns after the last one is dismissed.
## A line is a Dictionary: {"text": String, "speaker": ManagementFrames.SPEAKER_*}.
func play(lines: Array) -> void:
	for line: Dictionary in lines:
		_text.text = str(line["text"])
		_speaker.frame = int(line["speaker"])
		_box.show()
		_shown_at_msec = Time.get_ticks_msec()
		_waiting = true
		await _advance_requested
		_waiting = false
	_box.hide()

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if _waiting and Time.get_ticks_msec() - _shown_at_msec >= SKIP_LOCKOUT_MSEC:
		var advance := event is InputEventMouseButton
		for action in ADVANCE_ACTIONS:
			if event.is_action_pressed(action):
				advance = true
		if advance:
			_advance_requested.emit()
	# Nothing else (pause menu, respawn, character swaps) reacts while dialogue is up.
	get_viewport().set_input_as_handled()
