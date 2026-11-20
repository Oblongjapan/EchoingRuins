class_name Chapter
extends Node2D
## A section of the game (Start, Tutorial, Chapter1...). Put everything belonging to the
## section under it: doors, switches, hazards, a Checkpoint, and a SpawnPoint (Marker2D)
## that marks where the player's body appears.

signal checkpoint_reached(chapter: Chapter)

@export_group("Chapter Reveal")
@export var chapter_title := ""
@export var show_chapter_reveal := false
@export_group("")

func _ready() -> void:
	for area in find_children("*", "Area2D", true, false):
		if area is Checkpoint:
			area.activated.connect(_on_checkpoint_activated)

func get_spawn_position() -> Vector2:
	var spawn := get_node_or_null("SpawnPoint") as Node2D
	return spawn.global_position if spawn else global_position

func _on_checkpoint_activated() -> void:
	checkpoint_reached.emit(self)
