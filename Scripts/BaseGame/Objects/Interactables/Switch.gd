@tool
class_name Switch
extends Area2D

const FORCE_SWITCH_ACTIVE_DURATION := 2.0
const SYNC_GROUP_PREFIX := "switch_sync_"
const TRIGGER_SOUND := "res://Audio/SFX/Switch trigger.wav"
const LATCHED_TINT := Color(0.6, 1.0, 0.6)
# A hit switch in toggle mode ignores hits for this long after flipping, so one attack can't flip it twice.
const TOGGLE_HIT_COOLDOWN_MSEC := 250

## Operates every Door, FireThrower and Updraft with the same link ID (this one or any extra) while this switch is active.
@export var link_id: StringName = &""
## Extra link IDs this switch operates in addition to link_id. Give each effect its own ID so a Checkpoint can keep one solved (like a door) without the other (like hazards).
@export var extra_link_ids: Array[StringName] = []
## Off: the switch is pressed by a player, Shield Toss or enemy standing on it. On: it is pressed by hitting it instead.
@export var hit_to_activate := false:
	set(value):
		hit_to_activate = value
		if is_node_ready():
			_update_variant()
## How long a hit switch stays active after being hit (or a stepped switch after being left, with Timed Step). A hit switch ignores further hits until this runs out. Ignored in toggle mode.
@export_range(0.1, 60.0, 0.1, "suffix:s") var active_duration := FORCE_SWITCH_ACTIVE_DURATION
## A stepped-on switch stays active for active_duration after the last body leaves it, instead of releasing immediately. Stepping on it again restarts the timer. Ignored for hit and toggle switches.
@export var timed_step := false
@export_group("Toggle Mode")
## Always On: the switch stays active until it is interacted with again (stepped on again, or hit again) instead of releasing itself.
@export var toggle_mode := false
## Toggle mode only: the switch starts out active.
@export var start_active := false
## Toggle mode only: every toggle switch with the same link ID, in any Room, shares one on/off status. Interacting with any of them flips all of them.
@export var sync_across_rooms := false
@export_group("")

var _triggers: Array[Node2D] = []
var _pressed := false
var _next_toggle_msec := 0
var _trigger_audio: AudioStreamPlayer2D
var _active_timer: Timer

@onready var _basic_sprite: Sprite2D = $BasicSprite
@onready var _force_sprite: Sprite2D = $ForceSprite
@onready var _basic_shape: CollisionShape2D = $BasicCollisionShape
@onready var _force_shape: CollisionShape2D = $ForceCollisionShape

func _ready() -> void:
	_update_variant()
	if Engine.is_editor_hint():
		return
	if ResourceLoader.exists(TRIGGER_SOUND):
		_trigger_audio = AudioStreamPlayer2D.new()
		_trigger_audio.stream = load(TRIGGER_SOUND)
		_trigger_audio.bus = &"SFX"
		_trigger_audio.volume_db = SoundLevels.db(&"switch_trigger")
		add_child(_trigger_audio)
	if toggle_mode and sync_across_rooms:
		for id in _get_link_ids():
			add_to_group(SYNC_GROUP_PREFIX + id)
	if toggle_mode:
		var initial_state := start_active
		for id in _get_link_ids():
			if Story.has_switch_link_state(id):
				initial_state = Story.is_switch_link_active(id)
				break
		# Waits a frame so every linked object has joined its group.
		_set_pressed.call_deferred(initial_state)
	if hit_to_activate:
		if not toggle_mode:
			_active_timer = Timer.new()
			_active_timer.one_shot = true
			_active_timer.timeout.connect(_on_force_switch_timeout)
			add_child(_active_timer)
		add_to_group("switch")
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	if timed_step and not toggle_mode:
		_active_timer = Timer.new()
		_active_timer.one_shot = true
		_active_timer.timeout.connect(_on_force_switch_timeout)
		add_child(_active_timer)
# Shows only the active switch type, except when editing Switch.tscn itself so both can be aligned.
func _update_variant() -> void:
	var show_both := Engine.is_editor_hint() and owner == null
	var show_force := hit_to_activate or show_both
	var show_basic := not hit_to_activate or show_both
	_force_sprite.visible = show_force
	_force_shape.visible = show_force
	_basic_sprite.visible = show_basic
	_basic_shape.visible = show_basic
	if not Engine.is_editor_hint():
		_force_shape.set_deferred("disabled", not show_force)
		_basic_shape.set_deferred("disabled", not show_basic)

func _is_trigger(body: Node) -> bool:
	return body.is_in_group("player") or body.is_in_group("shield_toss") or body.is_in_group("enemy")

func _on_body_entered(body: Node2D) -> void:
	if not _is_trigger(body) or _triggers.has(body):
		return
	_triggers.append(body)
	if not toggle_mode:
		if _active_timer != null:
			_active_timer.stop()
		_set_pressed(true)
	elif _triggers.size() == 1:
		_set_pressed(not _pressed)

func _on_body_exited(body: Node2D) -> void:
	# Not re-checked with _is_trigger(): a defeated enemy has already left its group by the time it leaves the switch.
	if not _triggers.has(body):
		return
	_triggers.erase(body)
	if toggle_mode:
		return
	if _active_timer != null:
		if _triggers.is_empty():
			_active_timer.start(active_duration)
	else:
		_set_pressed(not _triggers.is_empty())

# Called by a player's active attack hitbox, whatever the character.
func take_hit(_attacker: Node) -> void:
	activate()

func activate() -> void:
	if not hit_to_activate:
		return
	if toggle_mode:
		var now := Time.get_ticks_msec()
		if now >= _next_toggle_msec:
			_next_toggle_msec = now + TOGGLE_HIT_COOLDOWN_MSEC
			_set_pressed(not _pressed)
		return
	if _pressed:
		return
	_set_pressed(true)
	_active_timer.start(active_duration)

func _on_force_switch_timeout() -> void:
	_set_pressed(false)

## Called by the other toggle switches that share this one's status.
func sync_pressed(pressed: bool) -> void:
	_set_pressed(pressed, true)

func _set_pressed(pressed: bool, from_sync := false) -> void:
	if _pressed == pressed:
		return
	_pressed = pressed
	_force_sprite.flip_h = hit_to_activate and _pressed
	_basic_sprite.modulate = LATCHED_TINT if toggle_mode and _pressed else Color.WHITE
	if _trigger_audio and not from_sync and (pressed or toggle_mode):
		_trigger_audio.play()
	var ids := _get_link_ids()
	var targets: Array[Node] = []
	for id in ids:
		for target in get_tree().get_nodes_in_group(Door.LINK_GROUP_PREFIX + id):
			if not targets.has(target):
				targets.append(target)
	for target in targets:
		target.set_switch_pressed(pressed)
	if toggle_mode and not from_sync:
		for id in ids:
			Story.set_switch_link_state(id, pressed)
	if from_sync or not toggle_mode or not sync_across_rooms:
		return
	var others: Array[Node] = []
	for id in ids:
		for other in get_tree().get_nodes_in_group(SYNC_GROUP_PREFIX + id):
			if other != self and not others.has(other):
				others.append(other)
	for other in others:
		other.sync_pressed(pressed)

# link_id plus extra_link_ids, without blanks or duplicates.
func _get_link_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in [link_id] + extra_link_ids:
		if id != &"" and not ids.has(id):
			ids.append(id)
	return ids
