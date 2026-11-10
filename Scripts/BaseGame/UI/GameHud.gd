extends CanvasLayer
## Left-side overlay (30x145 px) showing Health, the active Character and the shared currencies.
## Every element is a plain Control under Overlay, so move or resize them freely in the editor.

const CURRENCY_VALUES := {
	"frames": "Overlay/Currencies/RobotFrames/Value",
	"parts": "Overlay/Currencies/FrameParts/Value",
	"circuits": "Overlay/Currencies/Circuits/Value",
	"ichor": "Overlay/Currencies/Ichor/Value",
}

@export var icon_default: Texture2D
@export var icon_warrior: Texture2D
@export var icon_guardian: Texture2D

@onready var _hearts: Array[Node] = $Overlay/Health.find_children("Heart*", "Control", false)
@onready var _active_icon: TextureRect = $Overlay/Characters/ActiveIcon
@onready var _slots: Array[Node] = $Overlay/Characters.find_children("Slot*", "Control", false)


func _ready() -> void:
	_hearts.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	_slots.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	Economy.changed.connect(_on_economy_changed)
	for key: String in CURRENCY_VALUES:
		_on_economy_changed(key, Economy.get_amount(key))


func set_health(current_health: int, maximum_health: int) -> void:
	for index in _hearts.size():
		_hearts[index].visible = index < maximum_health
		_hearts[index].filled = index < current_health


## Shows the active Character's icon large, and the whole loadout in the small slots with the active one framed.
func set_characters(loadout: Array[String], active_id: String) -> void:
	_active_icon.texture = _icon_for(active_id)
	for index in _slots.size():
		var slot: Control = _slots[index]
		slot.visible = index < loadout.size()
		if slot.visible:
			slot.get_node("Icon").texture = _icon_for(loadout[index])
			slot.get_node("Frame").visible = loadout[index] == active_id


func _icon_for(character_id: String) -> Texture2D:
	match character_id:
		"default":
			return icon_default
		"warrior":
			return icon_warrior
		"guardian":
			return icon_guardian
	return null


func _on_economy_changed(key: String, amount: int) -> void:
	var label := get_node_or_null(CURRENCY_VALUES[key]) as Label
	if label != null:
		label.text = str(amount)
