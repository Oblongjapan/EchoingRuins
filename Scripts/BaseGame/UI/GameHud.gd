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
## How long the flash from tapping the shift button takes to fade.
const FLASH_FADE := 0.15
const TUCKED_TINT := Color(0.4, 0.4, 0.45)
const LIVES_FONT: FontFile = preload("res://Assets/Fonts/Ithaca-LVB75.ttf")
const LIVES_COLOR := Color(0.9137255, 0.9372549, 0.9254902, 1.0)
## Where the Better Way fight's lives counter sits, in the Overlay's coordinates: next to the health bar.
const LIVES_POSITION := Vector2(44.0, 2.0)

@export var icon_alien: Texture2D
@export var icon_scout: Texture2D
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
var _held_axis_actions: Dictionary = {}
var _positioned := false
var _overlay_rest_position: Vector2
var _card_tween: Tween
var _focus_tween: Tween
var _fill_tween: Tween
var _lives_label: Label


func _ready() -> void:
	for nodes: Array[Node] in [_hearts, _cards, _tucked_slots]:
		nodes.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	_overlay_rest_position = _overlay.position
	# The Dim can be left visible in the editor to lay out the Shift Order screen.
	_dim.visible = false
	for card: Node in _cards:
		card.visible = false
		var fill := card.get_node("Fill") as CanvasItem
		fill.material = fill.material.duplicate()
	_lives_label = Label.new()
	_lives_label.name = "Lives"
	_lives_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_lives_label.position = LIVES_POSITION
	_lives_label.add_theme_font_override("font", LIVES_FONT)
	_lives_label.add_theme_font_size_override("font_size", 8)
	_lives_label.add_theme_color_override("font_color", LIVES_COLOR)
	_lives_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_lives_label.add_theme_constant_override("outline_size", 2)
	_lives_label.visible = false
	_overlay.add_child(_lives_label)


## The Better Way fight counts lives instead of Hearts: a "x[N]" counter replaces the Hearts while `active`.
func set_lives(lives: int, active: bool) -> void:
	_lives_label.text = "x%d" % lives
	_lives_label.visible = active
	for heart in _hearts:
		if active:
			heart.visible = false


## Fills the active card from the top down as the shift button is held. 0 clears it.
func set_hold_progress(progress: float) -> void:
	_stop_fill_tween()
	for card: Control in _cards:
		_set_fill(card, 0.0, 1.0)
	if progress > 0.0 and not _queue.is_empty():
		_set_fill(_card_by_id[_queue[0]], progress, 1.0)


## Flashes the active card, which is what a tap of the shift button shows before the cards switch.
func flash_active_card() -> void:
	if _queue.is_empty():
		return
	var card: Control = _card_by_id[_queue[0]]
	_stop_fill_tween()
	_set_fill(card, 1.0, 1.0)
	_fill_tween = create_tween()
	_fill_tween.tween_method(func(alpha: float) -> void: _set_fill(card, 1.0, alpha), 1.0, 0.0, FLASH_FADE)


func _set_fill(card: Control, progress: float, alpha: float) -> void:
	var material := (card.get_node("Fill") as CanvasItem).material as ShaderMaterial
	material.set_shader_parameter("progress", progress)
	material.set_shader_parameter("alpha", alpha)


func _stop_fill_tween() -> void:
	if _fill_tween != null and _fill_tween.is_valid():
		_fill_tween.kill()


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


## Pulls the health bar and cards to the middle of the screen. Left/right swaps the two tucked cards, up/down
## cycles which card is the active one, and back (or accept) ends it.
func begin_reorder() -> void:
	if _reordering or _queue.is_empty():
		return
	_reordering = true
	_held_axis_actions.clear()
	_dim.visible = true
	_focus_overlay(true)


func is_reordering() -> bool:
	return _reordering


func _unhandled_input(event: InputEvent) -> void:
	if not _reordering or event.is_echo():
		return
	if _just_pressed(event, "ui_left") or _just_pressed(event, "ui_right"):
		_swap_tucked_cards()
	elif _just_pressed(event, "ui_up"):
		_cycle_active(1)
	elif _just_pressed(event, "ui_down"):
		_cycle_active(-1)
	elif _is_exit_event(event):
		_end_reorder()
	else:
		return
	get_viewport().set_input_as_handled()


# A stick sends a motion event every time it moves, and each one beyond the deadzone counts as a press,
# so a single push would act several times. Only the first event past the deadzone counts until it is released.
func _just_pressed(event: InputEvent, action: StringName) -> bool:
	if not event is InputEventJoypadMotion:
		return event.is_action_pressed(action)
	if event.is_action_pressed(action):
		if _held_axis_actions.has(action):
			return false
		_held_axis_actions[action] = true
		return true
	if event.is_action_released(action):
		_held_axis_actions.erase(action)
	return false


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


# Moves the whole queue around: forward makes the next in line the active card, backward the last in line.
func _cycle_active(direction: int) -> void:
	if _queue.size() < 2:
		return
	if direction > 0:
		_queue.append(_queue.pop_front())
	else:
		_queue.push_front(_queue.pop_back())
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
		"alien":
			return icon_alien
		"scout":
			return icon_scout
		"warrior":
			return icon_warrior
		"guardian":
			return icon_guardian
	return null
