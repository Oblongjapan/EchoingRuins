@tool
class_name Checkpoint
extends Area2D
## Touching this saves it as the player's latest checkpoint for the Chapter it sits in: dying or restarting
## there puts the player at the respawn point (the checkpoint's position plus respawn_offset). Reached
## checkpoints can also be used for Quick Travel.

signal activated

const CHECKPOINT_TEXTURE := preload("res://Assets/Tilemaps/Objects/Checkpoint.png")
const SPRITE_FRAME_SIZE := Vector2i(32, 32)
const BOOTUP_FRAME_DURATION := 0.11
const FRAME_26_DURATION := 0.3
const FRAME_27_DURATION := 0.35

## Size of the trigger area. Make it larger to force the checkpoint to trigger across a wider space.
@export var trigger_size := Vector2(8, 24):
	set(value):
		trigger_size = value.max(Vector2.ONE)
		_apply_trigger_size()
## Where the player respawns, relative to this checkpoint. Use it to respawn away from the trigger itself.
@export var respawn_offset := Vector2.ZERO:
	set(value):
		respawn_offset = value
		queue_redraw()
## Doors, FireThrowers and Updrafts with this link ID stay solved once this checkpoint is reached, for example
## a door opened by a switch puzzle stays open when backtracking.
@export var link_id: StringName = &""
## Extra link IDs that stay solved once this checkpoint is reached, in addition to link_id.
@export var extra_link_ids: Array[StringName] = []
## Ruins Map room for checkpoints whose position falls inside overlapping room bounds.
@export var map_room_name: StringName = &""

var reached := false

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

func _ready() -> void:
	_apply_trigger_size()
	_sprite.sprite_frames = _create_sprite_frames()
	_sprite.animation_finished.connect(_on_sprite_animation_finished)
	_sprite.play("default")
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)

func get_respawn_position() -> Vector2:
	return to_global(respawn_offset)

## Marks the checkpoint as reached and applies its linked puzzle state.
func reach() -> void:
	if not reached:
		reached = true
		_sprite.play("bootup")
	var targets: Array[Node] = []
	for id in _get_link_ids():
		for target in get_tree().get_nodes_in_group(Door.LINK_GROUP_PREFIX + id):
			if not targets.has(target):
				targets.append(target)
	for target in targets:
		if target.has_method("set_checkpoint_completed"):
			target.set_checkpoint_completed()
	activated.emit()

func _create_sprite_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.clear("default")
	frames.set_animation_loop("default", true)
	frames.add_frame("default", _get_sprite_frame(0))

	frames.add_animation("bootup")
	frames.set_animation_loop("bootup", false)
	frames.set_animation_speed("bootup", 1.0)
	for frame_index in range(1, 25):
		frames.add_frame("bootup", _get_sprite_frame(frame_index), BOOTUP_FRAME_DURATION)
	frames.add_frame("bootup", _get_sprite_frame(25), FRAME_26_DURATION)
	frames.add_frame("bootup", _get_sprite_frame(26), FRAME_27_DURATION)

	frames.add_animation("reached")
	frames.set_animation_loop("reached", true)
	frames.add_frame("reached", _get_sprite_frame(27))
	return frames

func _get_sprite_frame(frame_index: int) -> AtlasTexture:
	var frame := AtlasTexture.new()
	frame.atlas = CHECKPOINT_TEXTURE
	frame.region = Rect2(
		frame_index * SPRITE_FRAME_SIZE.x,
		0,
		SPRITE_FRAME_SIZE.x,
		SPRITE_FRAME_SIZE.y,
	)
	return frame

func _on_sprite_animation_finished() -> void:
	if _sprite.animation == &"bootup":
		_sprite.play("reached")

# link_id plus extra_link_ids, without blanks or duplicates.
func _get_link_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for id in [link_id] + extra_link_ids:
		if id != &"" and not ids.has(id):
			ids.append(id)
	return ids

func _on_body_entered(body: Node2D) -> void:
	if body is PlayerCharacter and not body.replaying:
		reach()

# The shape is local to the scene, so each checkpoint resizes its own copy.
func _apply_trigger_size() -> void:
	if not is_node_ready():
		return
	var collision := get_node_or_null("CollisionShape2D") as CollisionShape2D
	var rectangle := collision.shape as RectangleShape2D if collision != null else null
	if rectangle != null:
		rectangle.size = trigger_size

# Editor-only marker for the respawn point.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	draw_line(Vector2.ZERO, respawn_offset, Color(0.3, 1.0, 0.5, 0.4), 1.0)
	draw_circle(respawn_offset, 3.0, Color(0.3, 1.0, 0.5, 0.9))
