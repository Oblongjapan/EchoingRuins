class_name Checkpoint
extends Area2D
## Reaching this advances the game to the Chapter it sits in and makes that
## chapter's SpawnPoint the respawn location.

signal activated

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body is PlayerCharacter and not body.replaying:
		activated.emit()
