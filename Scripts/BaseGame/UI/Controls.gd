extends Node
## Autoload "Controls": the player's gameplay controls and which input method (keyboard or gamepad) they used last.
##
## The six gameplay inputs are ids (see GAMEPLAY_INPUTS). Each has one keyboard binding and one gamepad binding:
## a keyboard binding is {"key": physical keycode, "location": KeyLocation}, a gamepad binding is {"button": index}
## or {"axis": index} for the triggers. The bindings drive the InputMap actions in INPUT_ACTIONS, except the keyboard
## keys of Shapeshift and Timeshift, which CharacterManager reads through matches_key() because Left and Right Shift
## are the same key to the InputMap.
##
## Menus edit a copy (make_profile()) and hand it back with apply_profile() when the player saves. Texts use
## `[Action]`, `[Special]`, `[Interact]`, `[Shapeshift]`, `[Timeshift]` and `[Pause]` and get the callout of the input
## method used last through format_text().

## The input method used last changed.
signal input_method_changed
## The bindings were applied or reset.
signal bindings_changed
## Shapeshift now cycles the other way around the shift order (or back).
signal shift_order_changed

const SAVE_PATH := "user://controls.cfg"
const KEYBOARD := "keyboard"
const GAMEPAD := "gamepad"
const GAMEPLAY_INPUTS: Array[String] = ["action", "special", "interact", "shapeshift", "timeshift", "pause"]
const INPUT_ACTIONS := {
	"action": [&"action", &"jump"],
	"special": [&"special"],
	"interact": [&"interact"],
	"shapeshift": [&"shift_right"],
	"timeshift": [&"shift_left"],
	"pause": [&"pause"],
}
## Inputs whose keyboard key is read through matches_key() instead of the InputMap.
const LOCATION_INPUTS: Array[String] = ["shapeshift", "timeshift"]
const MODIFIER_KEYS: Array[int] = [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
## Keys that also pause, whatever the Pause key is set to (unless another input uses the key).
const EXTRA_PAUSE_KEYS: Array[int] = [KEY_ESCAPE, KEY_BACKSPACE]
const TRIGGER_THRESHOLD := 0.6
const STICK_THRESHOLD := 0.5
const DEFAULT_KEYBOARD := {
	"action": {"key": KEY_Z, "location": KEY_LOCATION_UNSPECIFIED},
	"special": {"key": KEY_X, "location": KEY_LOCATION_UNSPECIFIED},
	"interact": {"key": KEY_C, "location": KEY_LOCATION_UNSPECIFIED},
	"shapeshift": {"key": KEY_SHIFT, "location": KEY_LOCATION_RIGHT},
	"timeshift": {"key": KEY_SHIFT, "location": KEY_LOCATION_LEFT},
	"pause": {"key": KEY_ENTER, "location": KEY_LOCATION_UNSPECIFIED},
}
const DEFAULT_GAMEPAD := {
	"action": {"button": JOY_BUTTON_A},
	"special": {"button": JOY_BUTTON_X},
	"interact": {"button": JOY_BUTTON_B},
	"shapeshift": {"button": JOY_BUTTON_RIGHT_SHOULDER},
	"timeshift": {"button": JOY_BUTTON_LEFT_SHOULDER},
	"pause": {"button": JOY_BUTTON_Y},
}
const KEY_NAMES := {
	KEY_ESCAPE: "Esc",
	KEY_BACKSPACE: "Bksp",
	KEY_ENTER: "Enter",
	KEY_KP_ENTER: "Enter",
	KEY_SPACE: "Space",
	KEY_TAB: "Tab",
	KEY_UP: "Up",
	KEY_DOWN: "Down",
	KEY_LEFT: "Left",
	KEY_RIGHT: "Right",
	KEY_SHIFT: "Shift",
	KEY_CTRL: "Ctrl",
	KEY_ALT: "Alt",
	KEY_META: "Meta",
}
const PAD_BUTTON_NAMES := {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "L3",
	JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_LEFT_SHOULDER: "L",
	JOY_BUTTON_RIGHT_SHOULDER: "R",
	JOY_BUTTON_DPAD_UP: "D-Up",
	JOY_BUTTON_DPAD_DOWN: "D-Down",
	JOY_BUTTON_DPAD_LEFT: "D-Left",
	JOY_BUTTON_DPAD_RIGHT: "D-Right",
}
const PAD_AXIS_NAMES := {
	JOY_AXIS_TRIGGER_LEFT: "LT",
	JOY_AXIS_TRIGGER_RIGHT: "RT",
}

## True while the gamepad was the last input method used, false for the keyboard and mouse.
var using_gamepad := false:
	set(value):
		if using_gamepad == value:
			return
		using_gamepad = value
		input_method_changed.emit()
## Shapeshift cycles the shift order backwards (Scout > Guardian > Warrior > Scout) instead of forwards.
var shift_order_inverted := false

var _profile := {}
var _token_regex := RegEx.create_from_string("\\[([A-Za-z]+)\\]")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_profile = default_profile()
	_load()
	_apply_to_input_map()
	get_tree().root.window_input.connect(_on_window_input)


## The window sees every event before the game (and a menu that consumes input) does.
func _on_window_input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		if event.pressed:
			using_gamepad = false
	elif event is InputEventJoypadButton:
		if event.pressed:
			using_gamepad = true
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) >= STICK_THRESHOLD:
			using_gamepad = true


func default_profile() -> Dictionary:
	return {KEYBOARD: DEFAULT_KEYBOARD.duplicate(true), GAMEPAD: DEFAULT_GAMEPAD.duplicate(true)}


## A copy of the saved bindings for a menu to edit.
func make_profile() -> Dictionary:
	return _profile.duplicate(true)


## Uses and saves a profile made by make_profile().
func apply_profile(profile: Dictionary) -> void:
	_profile = profile.duplicate(true)
	_apply_to_input_map()
	_save()
	bindings_changed.emit()


## Puts every binding and the shift order back to the defaults.
func reset_to_defaults() -> void:
	var order_changed := shift_order_inverted
	shift_order_inverted = false
	apply_profile(default_profile())
	if order_changed:
		shift_order_changed.emit()


func set_shift_order_inverted(inverted: bool) -> void:
	if shift_order_inverted == inverted:
		return
	shift_order_inverted = inverted
	_save()
	shift_order_changed.emit()


## Sets `binding` (from binding_from_event()) on an input of `profile`, in the scheme the binding belongs to. An input
## that already used the same key or button takes over the binding that `id` had.
func assign(profile: Dictionary, id: String, binding: Dictionary) -> void:
	var table: Dictionary = profile[GAMEPAD if binding.get("gamepad", false) else KEYBOARD]
	var stored := binding.duplicate()
	stored.erase("gamepad")
	for other in GAMEPLAY_INPUTS:
		if other != id and _same_binding(table[other], stored):
			table[other] = table[id]
	table[id] = stored


## The binding an event would make, or an empty Dictionary for one that can't be bound. "gamepad" says which scheme it is
## for: a gamepad press can be bound while setting a keyboard key and the other way around.
func binding_from_event(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		if not event.pressed or event.echo:
			return {}
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if code == KEY_NONE:
			return {}
		var location: int = event.location if MODIFIER_KEYS.has(code) else KEY_LOCATION_UNSPECIFIED
		return {"gamepad": false, "key": code, "location": location}
	if event is InputEventJoypadButton:
		if not event.pressed:
			return {}
		return {"gamepad": true, "button": event.button_index}
	if event is InputEventJoypadMotion:
		if PAD_AXIS_NAMES.has(event.axis) and event.axis_value >= TRIGGER_THRESHOLD:
			return {"gamepad": true, "axis": event.axis}
	return {}


## The text of an input's key or button in a profile, for the callouts.
func callout_in(profile: Dictionary, id: String, gamepad: bool) -> String:
	var binding: Dictionary = profile[GAMEPAD if gamepad else KEYBOARD][id]
	if gamepad:
		if binding.has("axis"):
			return PAD_AXIS_NAMES.get(binding["axis"], "Axis %d" % binding["axis"])
		return PAD_BUTTON_NAMES.get(binding.get("button", -1), "Btn %d" % binding.get("button", -1))
	return _key_name(int(binding["key"]), int(binding["location"]))


func get_callout(id: String, gamepad: bool) -> String:
	return callout_in(_profile, id, gamepad)


## The callout of the input method used last.
func get_current_callout(id: String) -> String:
	return callout_in(_profile, id, using_gamepad)


## Replaces `[Action]`, `[Special]`, `[Interact]`, `[Shapeshift]`, `[Timeshift]` and `[Pause]` (any capitalization) with
## the key or button of the input method used last, still in square brackets. Other brackets stay as they are.
func format_text(text: String) -> String:
	var result := ""
	var cursor := 0
	for token in _token_regex.search_all(text):
		var id := token.get_string(1).to_lower()
		if not GAMEPLAY_INPUTS.has(id):
			continue
		result += text.substr(cursor, token.get_start() - cursor) + "[%s]" % get_current_callout(id)
		cursor = token.get_end()
	return result + text.substr(cursor)


## Whether a keyboard event is the key (and left or right side) bound to a gameplay input. Used for inputs that the
## InputMap can't tell apart, like Left and Right Shift. A Right binding also accepts a key that reports no side.
func matches_key(event: InputEvent, id: String) -> bool:
	var key := event as InputEventKey
	if key == null:
		return false
	var binding: Dictionary = _profile[KEYBOARD][id]
	var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if code != int(binding["key"]):
		return false
	match int(binding["location"]):
		KEY_LOCATION_LEFT:
			return key.location == KEY_LOCATION_LEFT
		KEY_LOCATION_RIGHT:
			return key.location != KEY_LOCATION_LEFT
	return true


## A stick sends a motion event every time it moves, so only the first one past the deadzone counts as a press until
## it is released. `held` remembers the actions that are being held; keep one Dictionary per menu.
func is_new_direction_press(event: InputEvent, action: StringName, held: Dictionary) -> bool:
	if not event is InputEventJoypadMotion:
		return event.is_action_pressed(action)
	if event.is_action_released(action):
		held.erase(action)
	if not event.is_action_pressed(action) or held.has(action):
		return false
	held[action] = true
	return true


func _key_name(code: int, location: int) -> String:
	var key_name: String = KEY_NAMES.get(code, "")
	if key_name == "":
		var label := DisplayServer.keyboard_get_keycode_from_physical(code as Key)
		key_name = OS.get_keycode_string(label if label != KEY_NONE else code as Key)
	match location:
		KEY_LOCATION_LEFT:
			return "L. " + key_name
		KEY_LOCATION_RIGHT:
			return "R. " + key_name
	return key_name


func _same_binding(a: Dictionary, b: Dictionary) -> bool:
	return (
		int(a.get("key", -1)) == int(b.get("key", -1))
		and int(a.get("location", 0)) == int(b.get("location", 0))
		and int(a.get("button", -1)) == int(b.get("button", -1))
		and int(a.get("axis", -1)) == int(b.get("axis", -1))
	)


func _apply_to_input_map() -> void:
	var taken_keys: Array[int] = []
	for id in GAMEPLAY_INPUTS:
		taken_keys.append(int(_profile[KEYBOARD][id]["key"]))
	for id in GAMEPLAY_INPUTS:
		for action: StringName in INPUT_ACTIONS[id]:
			if not InputMap.has_action(action):
				continue
			for event in InputMap.action_get_events(action):
				var is_key := event is InputEventKey
				if event is InputEventJoypadButton or event is InputEventJoypadMotion or (is_key and not LOCATION_INPUTS.has(id)):
					InputMap.action_erase_event(action, event)
			if not LOCATION_INPUTS.has(id):
				var key_binding: Dictionary = _profile[KEYBOARD][id]
				InputMap.action_add_event(action, _make_key_event(int(key_binding["key"]), int(key_binding["location"])))
				if id == "pause":
					for extra_key in EXTRA_PAUSE_KEYS:
						if not taken_keys.has(extra_key):
							InputMap.action_add_event(action, _make_key_event(extra_key, KEY_LOCATION_UNSPECIFIED))
			InputMap.action_add_event(action, _make_pad_event(_profile[GAMEPAD][id]))


func _make_key_event(code: int, location: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.location = location as KeyLocation
	return event


func _make_pad_event(binding: Dictionary) -> InputEvent:
	if binding.has("axis"):
		var motion := InputEventJoypadMotion.new()
		motion.device = -1
		motion.axis = int(binding["axis"]) as JoyAxis
		motion.axis_value = 1.0
		return motion
	var button := InputEventJoypadButton.new()
	button.device = -1
	button.button_index = int(binding.get("button", JOY_BUTTON_INVALID)) as JoyButton
	return button


func _save() -> void:
	var config := ConfigFile.new()
	for scheme: String in [KEYBOARD, GAMEPAD]:
		for id in GAMEPLAY_INPUTS:
			config.set_value(scheme, id, _profile[scheme][id])
	config.set_value("settings", "shift_order_inverted", shift_order_inverted)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("Controls: could not save %s (error %d)." % [SAVE_PATH, error])


func _load() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	for scheme: String in [KEYBOARD, GAMEPAD]:
		for id in GAMEPLAY_INPUTS:
			var binding = config.get_value(scheme, id, null)
			if binding is Dictionary and _is_valid_binding(scheme, binding):
				_profile[scheme][id] = binding
	shift_order_inverted = bool(config.get_value("settings", "shift_order_inverted", false))


func _is_valid_binding(scheme: String, binding: Dictionary) -> bool:
	if scheme == KEYBOARD:
		return binding.has("key") and binding.has("location")
	return binding.has("button") or binding.has("axis")
