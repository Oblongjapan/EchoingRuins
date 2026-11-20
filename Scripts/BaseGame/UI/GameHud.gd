extends CanvasLayer
class_name GameHud
## Top-left overlay showing Health and one card per Character in the loadout.
## The active Character's card hangs below the health bar; the others are tucked behind it in the order
## they will be shifted to. begin_reorder() brings the bar and cards into focus so that order can be changed.
## Every element is a plain Control under Overlay, so move or resize them freely in the editor.

## Emitted when the player backs out of reordering. `order` starts with the active Character, then the next in line.
signal reorder_finished(order: Array[String])

const MOVE_TIME := 0.15
const FOCUS_TIME := 0.2
const TUCKED_TINT := Color(0.4, 0.4, 0.45)

@export var icon_default: Texture2D
@export var icon_warrior: Texture2D
@export var icon_guardian: Texture2D

@export_group("Reorder Focus")
@export var focus_scale := 3.0
## Where the middle of the bar and cards ends up on screen while reordering.
@export var focus_center := Vector2(80.0, 52.0)

@onready var _overlay: Control = $Overlay
@onready var _dim: Control = $Dim
@onready var _hearts: Array[Node] = $Overlay/Health.find_children("Heart*", "Control", false)
@onready var _cards: Array[Node] = $Overlay/Cards.find_children("Card*", "Control", false)
# Where a card sits by its place in the queue. The Marker2Ds under Overlay/CardSlots are moved in the editor.
# Cards are drawn behind the health bar, so the tucked ones only peek out above it.
@onready var _active_slot: Marker2D = $Overlay/CardSlots/Active
@onready var _tucked_slots: Array[Node] = $Overlay/CardSlots.find_children("Tucked*", "Marker2D", false)

var _card_by_id: Dictionary = {}
var _queue: Array[String] = []
var _recorded_ids: Array[String] = []
var _reordering := false
var _positioned := false
var _overlay_rest_position: Vector2
var _card_tween: Tween
var _focus_tween: Tween


func _ready() -> void:
	for nodes: Array[Node] in [_hearts, _cards, _tucked_slots]:
		nodes.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	_overlay_rest_position = _overlay.position
	for card: Node in _cards:
		card.visible = false


func set_health(current_health: int, maximum_health: int) -> void:
	for index in _hearts.size():
		_hearts[index].visible = index < maximum_health
		_hearts[index].filled = index < current_health


## Gives every Character in the loadout a card and lines them up: the active one first, then the next in line.
func set_characters(loadout: Array[String], active_id: String) -> void:
	_assign_cards(loadout)
	_queue.clear()
	var start := maxi(loadout.find(active_id), 0)
	for offset in loadout.size():
		_queue.append(loadout[(start + offset) % loadout.size()])
	_layout(_positioned)
	_positioned = true
	_update_static()


## Shows the glitch static over the icons of the Characters that have a Time Shift recording saved.
func set_recorded(recorded_ids: Array[String]) -> void:
	_recorded_ids = recorded_ids.duplicate()
	_update_static()


func _update_static() -> void:
	for character_id: String in _card_by_id:
		(_card_by_id[character_id] as Control).get_node("Static").visible = _recorded_ids.has(character_id)


## Pulls the health bar and cards to the middle of the screen. Left/right swaps the two tucked cards, and
## back (or accept) ends it. The active card stays in front.
func begin_reorder() -> void:
	if _reordering or _queue.is_empty():
		return
	_reordering = true
	_dim.visible = true
	_focus_overlay(true)


func is_reordering() -> bool:
	return _reordering


func _unhandled_input(event: InputEvent) -> void:
	if not _reordering or event.is_echo():
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		_swap_tucked_cards()
	elif _is_exit_event(event):
		_end_reorder()
	else:
		return
	get_viewport().set_input_as_handled()


func _is_exit_event(event: InputEvent) -> bool:
	for action in ["special", "pause", "ui_cancel", "action", "ui_accept"]:
		if event.is_action_pressed(action):
			return true
	return false


func _swap_tucked_cards() -> void:
	if _queue.size() < 3:
		return
	var first := _queue[1]
	_queue[1] = _queue[2]
	_queue[2] = first
	_layout(true)


func _end_reorder() -> void:
	_reordering = false
	_dim.visible = false
	_focus_overlay(false)
	reorder_finished.emit(_queue.duplicate())


func _focus_overlay(focused: bool) -> void:
	var target_scale := Vector2.ONE * (focus_scale if focused else 1.0)
	# The bar and the card row are about 38x20 px; center that block on focus_center.
	var target_position := focus_center - target_scale * Vector2(22.0, 11.0) if focused else _overlay_rest_position
	if _focus_tween != null and _focus_tween.is_valid():
		_focus_tween.kill()
	_focus_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_focus_tween.tween_property(_overlay, "scale", target_scale, FOCUS_TIME)
	_focus_tween.tween_property(_overlay, "position", target_position, FOCUS_TIME)


func _assign_cards(loadout: Array[String]) -> void:
	for character_id: String in _card_by_id.keys():
		if not loadout.has(character_id):
			(_card_by_id[character_id] as Control).visible = false
			_card_by_id.erase(character_id)
	for character_id in loadout:
		if not _card_by_id.has(character_id):
			var free_card := _free_card()
			if free_card == null:
				continue
			_card_by_id[character_id] = free_card
		var card: Control = _card_by_id[character_id]
		card.visible = true
		card.get_node("Icon").texture = _icon_for(character_id)


func _free_card() -> Control:
	for card: Control in _cards:
		if not _card_by_id.values().has(card):
			return card
	return null


func _layout(animate: bool) -> void:
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	if animate:
		_card_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for index in _queue.size():
		var card: Control = _card_by_id.get(_queue[index])
		if card == null:
			continue
		var tint := TUCKED_TINT if index >= 1 else Color.WHITE
		var target := _card_position(index)
		if animate:
			_card_tween.tween_property(card, "position", target, MOVE_TIME)
			_card_tween.tween_property(card, "modulate", tint, MOVE_TIME)
		else:
			card.position = target
			card.modulate = tint


func _card_position(index: int) -> Vector2:
	if index == 0 or _tucked_slots.is_empty():
		return _active_slot.position
	return (_tucked_slots[mini(index - 1, _tucked_slots.size() - 1)] as Marker2D).position


func _icon_for(character_id: String) -> Texture2D:
	match character_id:
		"default":
			return icon_default
		"warrior":
			return icon_warrior
		"guardian":
			return icon_guardian
	return null
