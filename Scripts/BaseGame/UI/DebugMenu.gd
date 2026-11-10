extends CanvasLayer
class_name DebugMenu

signal loadout_changed(characters: Array[String])

const MAX_LOADOUT_SIZE := 3
const CHARACTER_NAMES := {
	"default": "Default",
	"warrior": "Warrior",
	"guardian": "Guardian",
}

@onready var panel: PanelContainer = $Root/CenterContainer/Panel
@onready var default_button: Button = $Root/CenterContainer/Panel/Margin/VBox/DefaultButton
@onready var warrior_button: Button = $Root/CenterContainer/Panel/Margin/VBox/WarriorButton
@onready var guardian_button: Button = $Root/CenterContainer/Panel/Margin/VBox/GuardianButton
@onready var status_label: Label = $Root/CenterContainer/Panel/Margin/VBox/StatusLabel

var selected_characters: Array[String] = ["default"]
var active_character := "default"

func _ready() -> void:
	default_button.pressed.connect(_on_character_toggled.bind("default"))
	warrior_button.pressed.connect(_on_character_toggled.bind("warrior"))
	guardian_button.pressed.connect(_on_character_toggled.bind("guardian"))
	_update_menu()

func set_loadout(characters: Array[String]) -> void:
	selected_characters = characters.duplicate()
	_update_menu()

func set_active_character(character_id: String) -> void:
	active_character = character_id
	_update_menu()

func _on_character_toggled(character_id: String) -> void:
	if selected_characters.has(character_id):
		if selected_characters.size() == 1:
			status_label.text = "Keep at least one character."
			return
		selected_characters.erase(character_id)
	else:
		if selected_characters.size() >= MAX_LOADOUT_SIZE:
			status_label.text = "Loadout is full."
			return
		selected_characters.append(character_id)

	_update_menu()
	loadout_changed.emit(selected_characters.duplicate())

func _update_menu() -> void:
	if not is_node_ready():
		return

	_update_button(default_button, "default")
	_update_button(warrior_button, "warrior")
	_update_button(guardian_button, "guardian")
	status_label.text = "%d/3 | %s active" % [
		selected_characters.size(),
		CHARACTER_NAMES.get(active_character, active_character),
	]

func _update_button(button: Button, character_id: String) -> void:
	var selected := selected_characters.has(character_id)
	button.text = "%s %s" % [
		"[x]" if selected else "[ ]",
		CHARACTER_NAMES[character_id],
	]
	button.disabled = not selected and selected_characters.size() >= MAX_LOADOUT_SIZE
