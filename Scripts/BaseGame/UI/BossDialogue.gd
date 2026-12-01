extends CanvasLayer
## Overlay that shows lines of dialogue in Scenes/BaseGame/UI/DialogueBox.tscn: the speaker's icon on the left
## of the text box frame and the text on the right. Edit the layout in that scene.
## Each line stays until the player clicks anywhere or presses Z, X, C or Enter (after a short lockout). Instantiate the
## scene, add it to the tree, then `await play(lines)`. The caller pauses the game around it; this layer keeps running
## while the tree is paused.

signal _advance_requested

const ADVANCE_ACTIONS: Array[StringName] = [&"action", &"special", &"interact", &"ui_accept"]
# Ignores presses right after a line appears so a held button doesn't skip it.
const SKIP_LOCKOUT_MSEC := 250
## Gap between the box and the bottom of the screen when it is bottom aligned.
const BOTTOM_MARGIN := 2.0

@onready var _box: Control = $Box
@onready var _speaker: Sprite2D = $Box/Speaker
@onready var _text: Label = $Box/Text

var _waiting := false
var _shown_at_msec := 0
var _lockout_msec := SKIP_LOCKOUT_MSEC

func _ready() -> void:
	_box.hide()

## Moves the box from the top of the screen to the bottom, for scenes with something to see at the top.
func set_bottom_aligned(bottom: bool) -> void:
	if not bottom:
		return
	var height := _box.offset_bottom - _box.offset_top
	_box.anchor_top = 1.0
	_box.anchor_bottom = 1.0
	_box.offset_top = -height - BOTTOM_MARGIN
	_box.offset_bottom = -BOTTOM_MARGIN
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN

## Plays each line in order and returns after the last one is dismissed.
## A line is a Dictionary: {"text": String, "speaker": StoryText.DialogueIcon}.
func play(lines: Array, lockout_msec := SKIP_LOCKOUT_MSEC) -> void:
	for line: Dictionary in lines:
		await show_line(line, lockout_msec)
	hide_box()

## Shows one line and returns once the player dismisses it. A line that doesn't fit the text area is split into pages
## at word boundaries and each page waits for its own dismissal. The box stays up afterwards, so the next line can
## follow without a flicker. `lockout_msec` is how long clicks are ignored after each page appears.
func show_line(line: Dictionary, lockout_msec := SKIP_LOCKOUT_MSEC) -> void:
	ChapterReveal.dismiss_all(get_tree())
	_speaker.frame = int(line["speaker"])
	_box.show()
	_lockout_msec = lockout_msec
	for page in TextPaginator.split(_text, str(line["text"])):
		_text.text = page
		_shown_at_msec = Time.get_ticks_msec()
		_waiting = true
		await _advance_requested
		_waiting = false

func hide_box() -> void:
	_box.hide()

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if _waiting and Time.get_ticks_msec() - _shown_at_msec >= _lockout_msec:
		var advance := event is InputEventMouseButton
		for action in ADVANCE_ACTIONS:
			if event.is_action_pressed(action):
				advance = true
		if advance:
			_advance_requested.emit()
	# Nothing else (pause menu, respawn, character swaps) reacts while dialogue is up.
	get_viewport().set_input_as_handled()
