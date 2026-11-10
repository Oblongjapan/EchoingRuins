extends Label
## A small "[C]" hint shown above an interactable while the player can use it. Parents show/hide it.
## The text follows the first key bound to `action` in the Input Map.

@export var action: StringName = &"interact":
	set(value):
		action = value
		if is_node_ready():
			_refresh_text()


func _ready() -> void:
	visible = false
	_refresh_text()


func _refresh_text() -> void:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key_name: String = event.as_text_physical_keycode().trim_suffix(" (Physical)")
			text = "[%s]" % key_name
			return
	text = "[?]"
