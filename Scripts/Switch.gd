@tool
class_name Switch
extends Area2D

const TILE_SIZE := 8
const TILESET_TEXTURE := preload("res://Assets/Tilemaps/Terrain/Dev Terrain 64x64.png")
const SWITCH_ATLAS_COORDS := Vector2i(5, 7)
const DOOR_LINK_GROUP_PREFIX := "door_link_"
const TRIGGER_SOUND := "res://Audio/SFX/Switch trigger.wav"

# Opens every linked Door while this switch is pressed.
@export var link_id: StringName = &""
@export var hit_to_activate := false

var _bodies := 0
var _pressed := false
var _trigger_audio: AudioStreamPlayer2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if ResourceLoader.exists(TRIGGER_SOUND):
		_trigger_audio = AudioStreamPlayer2D.new()
		_trigger_audio.stream = load(TRIGGER_SOUND)
		add_child(_trigger_audio)
	if hit_to_activate:
		add_to_group("switch")
		area_entered.connect(_on_area_entered)
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _draw() -> void:
	var src := Rect2(SWITCH_ATLAS_COORDS * TILE_SIZE, Vector2(TILE_SIZE, TILE_SIZE))
	draw_texture_rect_region(TILESET_TEXTURE, Rect2(0, 0, TILE_SIZE, TILE_SIZE), src)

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

func _on_area_entered(area: Area2D) -> void:
	if hit_to_activate and area.is_in_group("weapon_hitbox"):
		activate()

func activate() -> void:
	if hit_to_activate:
		_set_pressed(true)

func _set_pressed(pressed: bool) -> void:
	if _pressed == pressed:
		return
	_pressed = pressed
	if pressed and _trigger_audio:
		_trigger_audio.play()
	if link_id == &"":
		return
	for door in get_tree().get_nodes_in_group(DOOR_LINK_GROUP_PREFIX + link_id):
		door.set_switch_pressed(pressed)
