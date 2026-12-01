extends CanvasLayer
class_name DebugMenu

signal loadout_changed(characters: Array[String])
signal all_checkpoints_toggled(enabled: bool)
## The All Unlocks button was pressed.
signal all_unlocks_requested

const MAX_LOADOUT_SIZE := 3
const CHARACTER_NAMES := {
	"alien": "Alien",
	"scout": "Scout",
	"warrior": "Warrior",
	"guardian": "Guardian",
}

@onready var panel: PanelContainer = $Root/CenterContainer/Panel
@onready var alien_button: Button = $Root/CenterContainer/Panel/Margin/VBox/AlienButton
@onready var scout_button: Button = $Root/CenterContainer/Panel/Margin/VBox/ScoutButton
@onready var warrior_button: Button = $Root/CenterContainer/Panel/Margin/VBox/WarriorButton
@onready var guardian_button: Button = $Root/CenterContainer/Panel/Margin/VBox/GuardianButton
@onready var checkpoints_button: Button = $Root/CenterContainer/Panel/Margin/VBox/CheckpointsButton
@onready var status_label: Label = $Root/CenterContainer/Panel/Margin/VBox/StatusLabel

var selected_characters: Array[String] = ["alien"]
var active_character := "alien"
var all_checkpoints_enabled := false

func _ready() -> void:
	alien_button.pressed.connect(_on_character_toggled.bind("alien"))
	scout_button.pressed.connect(_on_character_toggled.bind("scout"))
	warrior_button.pressed.connect(_on_character_toggled.bind("warrior"))
	guardian_button.pressed.connect(_on_character_toggled.bind("guardian"))
	checkpoints_button.pressed.connect(_on_checkpoints_toggled)
	_update_menu()

func _on_checkpoints_toggled() -> void:
	all_unlocks_requested.emit()

func set_all_checkpoints_enabled(enabled: bool) -> void:
	if all_checkpoints_enabled == enabled:
		return
	all_checkpoints_enabled = enabled
	_update_menu()
	all_checkpoints_toggled.emit(enabled)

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
		# The Alien and the Scout are the same Character at different stages, so only one of them exists.
		var replaced := {"alien": "scout", "scout": "alien"}.get(character_id, "") as String
		if selected_characters.has(replaced):
			selected_characters[selected_characters.find(replaced)] = character_id
		elif selected_characters.size() >= MAX_LOADOUT_SIZE:
			status_label.text = "Loadout is full."
			return
		else:
			selected_characters.append(character_id)

	_update_menu()
	loadout_changed.emit(selected_characters.duplicate())

func _update_menu() -> void:
	if not is_node_ready():
		return

	_update_button(alien_button, "alien")
	_update_button(scout_button, "scout")
	_update_button(warrior_button, "warrior")
	_update_button(guardian_button, "guardian")
	checkpoints_button.text = "%s All Unlocks" % ("[x]" if all_checkpoints_enabled else "[ ]")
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
	var swappable := (
		(character_id == "alien" and selected_characters.has("scout"))
		or (character_id == "scout" and selected_characters.has("alien"))
	)
	button.disabled = not selected and not swappable and selected_characters.size() >= MAX_LOADOUT_SIZE
