extends CanvasLayer
class_name UnlockTrack

signal closed

const MAX_COLLECTIBLES := 30
const REWARDS := {
	1: " Scout\n Upgrade\n Drop Through",
	2: " Scout\n Upgrade\n Angled Shot",
	4: "Discovery",
	6: "Discovery",
	8: "Discovery",
	10: " Shapeshift\n Upgrade\n Shift Jump",
	12: "Discovery",
	15: "Discovery",
	18: "Discovery",
	20: "Warrior\n Upgrade\n RocketJump",
	23: "Discovery",
	25: "Guardian \n Upgrade\n Angled Toss",
	27: "Discovery",
	28: "Discovery",
	30: "Discovery",
}

@onready var _amount_label: Label = $Box/Text/VBoxContainer/Collection/Amount
@onready var _details_label: Label = $Box/Text/VBoxContainer/RewardDetails/Details
@onready var _track: TileMapLayer = $"Box/Text/VBoxContainer/Track Visuals/TileMapLayer"
@onready var _current_label: Label = $Box/Text/VBoxContainer/TrackPosition/Current
@onready var _next_label: Label = $Box/Text/VBoxContainer/TrackPosition/Next
@onready var _cursor: MenuCursorSizer = $CursorSizer
@onready var _callouts: ButtonCallouts = $ButtonCallouts

var _track_location := 0
var _held_axis_actions: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_track_location = clampi(Economy.collectibles_gathered, 0, MAX_COLLECTIBLES)
	_refresh_track()
	# The reward at the current position is what the cursor wraps.
	_cursor.follow(_details_label)
	_callouts.set_texts("", "Back")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if _is_new_direction_press(event, &"ui_left"):
		_set_track_location(_track_location - 1)
	elif _is_new_direction_press(event, &"ui_right"):
		_set_track_location(_track_location + 1)
	elif event.is_action_pressed("special") or event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()


func _is_new_direction_press(event: InputEvent, action: StringName) -> bool:
	if not event is InputEventJoypadMotion:
		return event.is_action_pressed(action)
	if event.is_action_released(action):
		_held_axis_actions.erase(action)
	if not event.is_action_pressed(action) or _held_axis_actions.has(action):
		return false
	_held_axis_actions[action] = true
	return true


func _set_track_location(location: int) -> void:
	var clamped_location := clampi(location, 0, MAX_COLLECTIBLES)
	if clamped_location == _track_location:
		get_viewport().set_input_as_handled()
		return
	_track_location = clamped_location
	_refresh_track()
	get_viewport().set_input_as_handled()


func _refresh_track() -> void:
	_amount_label.text = "%d/%d" % [mini(Economy.collectibles_gathered, MAX_COLLECTIBLES), MAX_COLLECTIBLES]
	_current_label.text = str(_track_location)
	_next_label.text = str(_track_location + 1)
	var reward_details: String = REWARDS.get(_track_location, "")
	if _track_location == 20 and not Economy.is_story_form_unlocked("WARRIOR"):
		reward_details = "???"
	elif _track_location == 25 and not Economy.is_story_form_unlocked("GUARDIAN"):
		reward_details = "???"
	_details_label.text = reward_details
	_track.position.x = 14.0 if _track_location == 0 else -8.0 - 64.0 * (_track_location - 1)
