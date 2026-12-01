extends CanvasLayer
## Pause menu > Extra > Controls (Scenes/BaseGame/UI/ControlsMenu.tscn): shows the gameplay inputs of the keyboard and
## the gamepad, and lets the player invert the shift order, rebind the inputs or reset everything to the defaults.
##
## The cursor moves over the three Options. Customize starts Keybind Edit mode: a 2 x 6 grid (keyboard callouts on the
## left, gamepad callouts on the right) with the Save button below it. Confirm picks an input and the next press is
## the new binding, in the scheme of the device that made it. Cancel leaves edit mode and drops what wasn't saved.

signal closed

enum Mode { OPTIONS, EDIT, CAPTURE }

const SAVE_ROW := 6
const CAPTURING_TEXT := "..."
const INVERTED_COLOR := Color(1.0, 1.0, 0.65, 1.0)
const CALLOUT_NODES: Array[String] = [
	"ActionCallout",
	"SpecialCallout",
	"InteractCallout",
	"ShapeshiftCallout",
	"TimeshiftCallout",
	"PauseCallout",
]

@onready var _option_labels: Control = $Box/VBoxContainer/Options
@onready var _keyboard_callouts: Control = $Box/VBoxContainer/GameplayCallouts/KeyboardCallouts
@onready var _gamepad_callouts: Control = $Box/VBoxContainer/GameplayCallouts/GamepadCallouts
@onready var _save_label: Label = $Box/VBoxContainer/SaveChanges/Save
@onready var _gamepad_visual: CanvasItem = $GamepadVisual
@onready var _cursor: MenuCursorSizer = $CursorSizer
@onready var _callouts: ButtonCallouts = $ButtonCallouts

var _options: Array[Label] = []
var _keyboard_labels: Array[Label] = []
var _gamepad_labels: Array[Label] = []
var _profile := {}
var _mode := Mode.OPTIONS
var _option_index := 0
var _edit_row := 0
var _edit_column := 0
var _capture_label: Label
var _capture_input := ""
var _held_axis_actions: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for option in _option_labels.get_children():
		_options.append(option as Label)
	for node_name in CALLOUT_NODES:
		_keyboard_labels.append(_keyboard_callouts.get_node(node_name) as Label)
		_gamepad_labels.append(_gamepad_callouts.get_node(node_name) as Label)
	_profile = Controls.make_profile()
	Controls.input_method_changed.connect(_update_gamepad_visual)
	_refresh_callouts()
	_refresh_shift_order()
	_set_mode(Mode.OPTIONS)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	var handled := _handle_options_input(event) if _mode == Mode.OPTIONS else _handle_edit_input(event)
	if handled:
		get_viewport().set_input_as_handled()


# The next press while an input is being rebound is the new binding, so it is read before anything else sees it.
func _input(event: InputEvent) -> void:
	if _mode != Mode.CAPTURE or event is InputEventMouse:
		return
	get_viewport().set_input_as_handled()
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		_end_capture()
		return
	var binding := Controls.binding_from_event(event)
	if binding.is_empty():
		return
	Controls.assign(_profile, _capture_input, binding)
	_end_capture()


func _handle_options_input(event: InputEvent) -> bool:
	if Controls.is_new_direction_press(event, &"ui_left", _held_axis_actions):
		_select_option(_option_index - 1)
	elif Controls.is_new_direction_press(event, &"ui_right", _held_axis_actions):
		_select_option(_option_index + 1)
	elif event.is_action_pressed("action") or event.is_action_pressed("ui_accept"):
		_activate_option()
	elif event.is_action_pressed("special") or event.is_action_pressed("ui_cancel"):
		closed.emit()
	else:
		return false
	return true


func _handle_edit_input(event: InputEvent) -> bool:
	if Controls.is_new_direction_press(event, &"ui_left", _held_axis_actions):
		_select_edit(_edit_row, _edit_column - 1)
	elif Controls.is_new_direction_press(event, &"ui_right", _held_axis_actions):
		_select_edit(_edit_row, _edit_column + 1)
	elif Controls.is_new_direction_press(event, &"ui_up", _held_axis_actions):
		_select_edit(_edit_row - 1, _edit_column)
	elif Controls.is_new_direction_press(event, &"ui_down", _held_axis_actions):
		_select_edit(_edit_row + 1, _edit_column)
	elif event.is_action_pressed("action") or event.is_action_pressed("ui_accept"):
		if _edit_row == SAVE_ROW:
			_save_changes()
		else:
			_begin_capture()
	elif event.is_action_pressed("special") or event.is_action_pressed("ui_cancel"):
		_cancel_edit()
	else:
		return false
	return true


func _set_mode(mode: Mode) -> void:
	_mode = mode
	match mode:
		Mode.OPTIONS:
			_select_option(_option_index)
		Mode.EDIT:
			_select_edit(_edit_row, _edit_column)
		Mode.CAPTURE:
			_cursor.follow(_capture_label)
			_callouts.set_texts("", "")
	_update_gamepad_visual()


func _select_option(index: int) -> void:
	_option_index = clampi(index, 0, _options.size() - 1)
	_cursor.follow(_options[_option_index])
	_callouts.set_texts("Select", "Back")


func _activate_option() -> void:
	match _options[_option_index].name:
		&"ShiftOrder":
			Controls.set_shift_order_inverted(not Controls.shift_order_inverted)
			_refresh_shift_order()
		&"Customize":
			_edit_row = 0
			_edit_column = 0
			_set_mode(Mode.EDIT)
		&"ResetControls":
			Controls.reset_to_defaults()
			_profile = Controls.make_profile()
			_refresh_callouts()
			_refresh_shift_order()


# The grid is 2 columns x 6 rows with the Save button below it, reachable from either column of the bottom row.
func _select_edit(row: int, column: int) -> void:
	_edit_row = clampi(row, 0, SAVE_ROW)
	if _edit_row != SAVE_ROW:
		_edit_column = clampi(column, 0, 1)
	if _edit_row == SAVE_ROW:
		_cursor.follow(_save_label)
		_callouts.set_texts("Save", "Cancel")
	else:
		_cursor.follow(_callout_label(_edit_row, _edit_column))
		_callouts.set_texts("Rebind", "Cancel")


func _callout_label(row: int, column: int) -> Label:
	return _gamepad_labels[row] if column == 1 else _keyboard_labels[row]


func _begin_capture() -> void:
	_capture_input = Controls.GAMEPLAY_INPUTS[_edit_row]
	_capture_label = _callout_label(_edit_row, _edit_column)
	_capture_label.text = CAPTURING_TEXT
	_set_mode(Mode.CAPTURE)


func _end_capture() -> void:
	_refresh_callouts()
	_set_mode(Mode.EDIT)


func _save_changes() -> void:
	Controls.apply_profile(_profile)
	_option_index = _find_option(&"Customize")
	_set_mode(Mode.OPTIONS)


func _cancel_edit() -> void:
	_profile = Controls.make_profile()
	_refresh_callouts()
	_option_index = _find_option(&"Customize")
	_set_mode(Mode.OPTIONS)


func _find_option(option_name: StringName) -> int:
	for index in _options.size():
		if _options[index].name == option_name:
			return index
	return 0


func _refresh_callouts() -> void:
	for index in Controls.GAMEPLAY_INPUTS.size():
		var input_id := Controls.GAMEPLAY_INPUTS[index]
		_keyboard_labels[index].text = Controls.callout_in(_profile, input_id, false)
		_gamepad_labels[index].text = Controls.callout_in(_profile, input_id, true)


func _refresh_shift_order() -> void:
	var label := _options[_find_option(&"ShiftOrder")]
	if Controls.shift_order_inverted:
		label.add_theme_color_override("font_color", INVERTED_COLOR)
	else:
		label.remove_theme_color_override("font_color")


# The picture of the gamepad shows while keybinds are being edited with the gamepad, and goes away when the player
# is back to the keyboard or leaves edit mode.
func _update_gamepad_visual() -> void:
	_gamepad_visual.visible = _mode != Mode.OPTIONS and Controls.using_gamepad
