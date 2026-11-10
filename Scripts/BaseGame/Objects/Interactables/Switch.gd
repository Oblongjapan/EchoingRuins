@tool
class_name Switch
extends Area2D

const FORCE_SWITCH_ACTIVE_DURATION := 2.0
const DOOR_LINK_GROUP_PREFIX := "door_link_"
const TRIGGER_SOUND := "res://Audio/SFX/Switch trigger.wav"

# Opens every linked Door while this switch is pressed.
@export var link_id: StringName = &""
@export var hit_to_activate := false:
	set(value):
		hit_to_activate = value
		if is_node_ready():
			_update_variant()

var _bodies := 0
var _pressed := false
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
		add_child(_trigger_audio)
	if hit_to_activate:
		_active_timer = Timer.new()
		_active_timer.one_shot = true
		_active_timer.timeout.connect(_on_force_switch_timeout)
		add_child(_active_timer)
		add_to_group("switch")
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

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
	return body.is_in_group("player") or body.is_in_group("shield_toss")

func _on_body_entered(body: Node2D) -> void:
	if not _is_trigger(body):
		return
	_bodies += 1
	_set_pressed(true)

func _on_body_exited(body: Node2D) -> void:
	if not _is_trigger(body):
		return
	_bodies = maxi(_bodies - 1, 0)
	_set_pressed(_bodies > 0)

# Called by a player's active attack hitbox, whatever the character.
func take_hit(_attacker: Node) -> void:
	activate()

func activate() -> void:
	if hit_to_activate:
		_set_pressed(true)
		_active_timer.start(FORCE_SWITCH_ACTIVE_DURATION)

func _on_force_switch_timeout() -> void:
	_set_pressed(false)

func _set_pressed(pressed: bool) -> void:
	if _pressed == pressed:
		return
	_pressed = pressed
	_force_sprite.flip_h = hit_to_activate and _pressed
	if pressed and _trigger_audio:
		_trigger_audio.play()
	if link_id == &"":
		return
	for door in get_tree().get_nodes_in_group(DOOR_LINK_GROUP_PREFIX + link_id):
		door.set_switch_pressed(pressed)
