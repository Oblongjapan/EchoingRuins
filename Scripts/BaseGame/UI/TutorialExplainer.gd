extends CanvasLayer
## Overlay for tutorial text in Scenes/BaseGame/UI/TutorialExplainer.tscn, a large frame filled with text.
## Each text stays until the player clicks anywhere or presses Z, X, C or Enter (after a short lockout). Instantiate the
## scene, add it to the tree, then `await play(lines)`. The caller pauses the game around it; this layer keeps running
## while the tree is paused.
##
## `ask_choice()` fills the same frame with a header (top 25%), a question (middle 50%) and YES / NO buttons (bottom 25%).

signal _advance_requested
signal _choice_made(confirmed: bool)
signal closed

@export var close_on_back_action := false
@export var show_box_on_ready := false

const ADVANCE_ACTIONS: Array[StringName] = [&"action", &"special", &"interact", &"ui_accept"]
const CONFIRM_ACTIONS: Array[StringName] = [&"action", &"ui_accept"]
const CANCEL_ACTIONS: Array[StringName] = [&"special", &"ui_cancel"]
const SWITCH_ACTIONS: Array[StringName] = [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]
# Ignores presses right after a text appears so a held button doesn't skip it.
const SKIP_LOCKOUT_MSEC := 250
# The choice text area, relative to the Box: 96 x 96. A choice splits it into a 24, 48 and 24 pixel band.
const TEXT_LEFT := 8.0
const TEXT_TOP := -24.0
const TEXT_WIDTH := 96.0
const BAND_HEIGHT := 24.0
const CHOICE_FONT_SIZE := 9
const BUTTON_FONT_SIZE := 10
const BUTTON_SIZE := Vector2(32.0, 18.0)
const CURSOR_SCENE: PackedScene = preload("res://Scenes/BaseGame/UI/MenuCursorSizer.tscn")

@onready var _box: Control = $Box
@onready var _text: Label = $Box/Text

var _waiting := false
var _choosing := false
var _shown_at_msec := 0
var _lockout_msec := SKIP_LOCKOUT_MSEC
var _yes_button: Button
var _no_button: Button
var _choice_cursor: MenuCursorSizer
var _yes_selected := false

func _ready() -> void:
	_box.visible = show_box_on_ready

## Plays each text in order and returns after the last one is dismissed.
## A line is a Dictionary: {"text": String}.
func play(lines: Array, lockout_msec := SKIP_LOCKOUT_MSEC) -> void:
	for line: Dictionary in lines:
		await show_line(line, lockout_msec)
	hide_box()

## Shows one text and returns once the player dismisses it. A text that doesn't fit the text area is split into pages
## at word boundaries and each page waits for its own dismissal. The frame stays up afterwards.
func show_line(line: Dictionary, lockout_msec := SKIP_LOCKOUT_MSEC) -> void:
	ChapterReveal.dismiss_all(get_tree())
	_box.show()
	_lockout_msec = lockout_msec
	for page in TextPaginator.split(_text, Controls.format_text(str(line["text"]))):
		_text.text = page
		_shown_at_msec = Time.get_ticks_msec()
		_waiting = true
		await _advance_requested
		_waiting = false

func hide_box() -> void:
	_box.hide()

## Shows a header, a question and YES / NO buttons, and returns true if the player confirmed YES.
## Left / right (or the mouse) pick a button, Z or Enter confirms it, and X cancels, which counts as NO.
func ask_choice(header: String, question: String, default_yes: bool, lockout_msec := SKIP_LOCKOUT_MSEC) -> bool:
	ChapterReveal.dismiss_all(get_tree())
	_build_choice_layout(Controls.format_text(header), Controls.format_text(question))
	_yes_selected = default_yes
	_update_choice_focus()
	_box.show()
	_update_choice_focus()
	_shown_at_msec = Time.get_ticks_msec()
	_lockout_msec = lockout_msec
	_choosing = true
	var confirmed: bool = await _choice_made
	_choosing = false
	_box.hide()
	_choice_cursor.queue_free()
	return confirmed

func _build_choice_layout(header: String, question: String) -> void:
	var font_color := _text.get_theme_color("font_color")

	var header_label := Label.new()
	header_label.position = Vector2(TEXT_LEFT, TEXT_TOP)
	header_label.custom_minimum_size = Vector2(TEXT_WIDTH, BAND_HEIGHT)
	header_label.size = Vector2(TEXT_WIDTH, BAND_HEIGHT)
	header_label.text = header
	header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_label.add_theme_color_override("font_color", font_color)
	header_label.add_theme_font_override("font", _text.get_theme_font("font"))
	header_label.add_theme_font_size_override("font_size", CHOICE_FONT_SIZE)
	_box.add_child(header_label)

	_text.offset_left = TEXT_LEFT
	_text.offset_top = TEXT_TOP + BAND_HEIGHT
	_text.offset_right = TEXT_LEFT + TEXT_WIDTH
	_text.offset_bottom = TEXT_TOP + BAND_HEIGHT * 3.0
	_text.custom_maximum_size = Vector2(TEXT_WIDTH, BAND_HEIGHT * 2.0)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", CHOICE_FONT_SIZE)
	_text.text = question

	var buttons := HBoxContainer.new()
	buttons.position = Vector2(TEXT_LEFT, TEXT_TOP + BAND_HEIGHT * 3.0)
	buttons.size = Vector2(TEXT_WIDTH, BAND_HEIGHT)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 4)
	var empty_image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	empty_image.fill(Color.TRANSPARENT)
	var empty_icon := ImageTexture.create_from_image(empty_image)
	_box.add_child(buttons)
	_yes_button = _make_choice_button("YES", true, empty_icon)
	_no_button = _make_choice_button("NO", false, empty_icon)
	buttons.add_child(_yes_button)
	buttons.add_child(_no_button)
	_choice_cursor = CURSOR_SCENE.instantiate() as MenuCursorSizer
	add_child(_choice_cursor)

func _make_choice_button(label: String, confirms: bool, icon: Texture2D) -> Button:
	var button := Button.new()
	button.text = label
	button.icon = icon
	button.custom_minimum_size = BUTTON_SIZE
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(_on_choice_button_pressed.bind(confirms))
	button.mouse_entered.connect(_on_choice_button_hovered.bind(confirms))
	return button

func _on_choice_button_pressed(confirms: bool) -> void:
	if _choosing and Time.get_ticks_msec() - _shown_at_msec >= _lockout_msec:
		_choice_made.emit(confirms)

func _on_choice_button_hovered(confirms: bool) -> void:
	_yes_selected = confirms
	_update_choice_focus()

func _update_choice_focus() -> void:
	(_yes_button if _yes_selected else _no_button).grab_focus()

func _input(event: InputEvent) -> void:
	if _choosing:
		_handle_choice_input(event)
		return
	if not event.is_pressed() or event.is_echo():
		return
	if close_on_back_action and (event.is_action_pressed("special") or event.is_action_pressed("ui_cancel")):
		closed.emit()
		get_viewport().set_input_as_handled()
		return
	if _waiting and Time.get_ticks_msec() - _shown_at_msec >= _lockout_msec:
		var advance := event is InputEventMouseButton
		for action in ADVANCE_ACTIONS:
			if event.is_action_pressed(action):
				advance = true
		if advance:
			_advance_requested.emit()
	# Nothing else (pause menu, respawn, character swaps) reacts while the text is up.
	get_viewport().set_input_as_handled()

func _handle_choice_input(event: InputEvent) -> void:
	# The buttons take the mouse themselves.
	if event is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	if Time.get_ticks_msec() - _shown_at_msec < _lockout_msec:
		return
	for action in SWITCH_ACTIONS:
		if event.is_action_pressed(action):
			_yes_selected = not _yes_selected
			_update_choice_focus()
			return
	for action in CONFIRM_ACTIONS:
		if event.is_action_pressed(action):
			_choice_made.emit(_yes_selected)
			return
	for action in CANCEL_ACTIONS:
		if event.is_action_pressed(action):
			_choice_made.emit(false)
			return
