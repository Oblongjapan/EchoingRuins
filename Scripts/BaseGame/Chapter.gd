class_name Chapter
extends Node2D
## A section of the game (Start, Tutorial, Chapter1...). Put everything belonging to the
## section under it: doors, switches, hazards, Checkpoints, and a SpawnPoint (Marker2D)
## that marks where the player's body appears before any Checkpoint is reached.

signal checkpoint_reached(chapter: Chapter, checkpoint: Checkpoint)

@export_group("Chapter Reveal")
@export var chapter_title := ""
@export var show_chapter_reveal := false
@export_group("")

func _ready() -> void:
	for area in find_children("*", "Area2D", true, false):
		if area is Checkpoint:
			area.activated.connect(_on_checkpoint_activated.bind(area))

func get_checkpoints() -> Array[Checkpoint]:
	var result: Array[Checkpoint] = []
	for area in find_children("*", "Area2D", true, false):
		if area is Checkpoint:
			result.append(area)
	return result

func get_spawn_position() -> Vector2:
	var spawn := get_node_or_null("SpawnPoint") as Node2D
	return spawn.global_position if spawn else global_position

## Distance from a global point to the closest Room of this chapter, 0 when the point is inside one.
## INF if the chapter has no Rooms.
func get_distance_to_rooms(point: Vector2) -> float:
	var nearest := INF
	for child in get_children():
		if not child is Node2D:
			continue
		var bounds := RoomUtil.get_room_bounds(child)
		if bounds.size == Vector2.ZERO:
			continue
		var closest := point.clamp(bounds.position, bounds.end)
		nearest = minf(nearest, closest.distance_to(point))
	return nearest

func _on_checkpoint_activated(checkpoint: Checkpoint) -> void:
	checkpoint_reached.emit(self, checkpoint)
