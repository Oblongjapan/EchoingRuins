@tool
class_name Checkpoint
extends Area2D
## Touching this saves it as the player's latest checkpoint for the Chapter it sits in: dying or restarting
## there puts the player at the respawn point (the checkpoint's position plus respawn_offset). Reached
## checkpoints can also be used for Quick Travel.

signal activated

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

var reached := false

func _ready() -> void:
	_apply_trigger_size()
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)

func get_respawn_position() -> Vector2:
	return to_global(respawn_offset)

## Marks the checkpoint as reached and applies its linked puzzle state.
func reach() -> void:
	reached = true
	var targets: Array[Node] = []
	for id in _get_link_ids():
		for target in get_tree().get_nodes_in_group(Door.LINK_GROUP_PREFIX + id):
			if not targets.has(target):
				targets.append(target)
	for target in targets:
		if target.has_method("set_checkpoint_completed"):
			target.set_checkpoint_completed()
	activated.emit()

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
