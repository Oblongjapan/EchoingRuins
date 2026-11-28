class_name GlobalTrigger
extends Node
## Turns Link IDs on as the player progresses, based on the Economy: Collectibles gathered, Robot Forms unlocked
## and Workers freed. Add one to the Game scene and list the Unlock Conditions; each one turns its Link ID on (for good)
## once the player reaches it. Link IDs 1-69 are reserved for Level Design triggers and 70-99 for the story (see Story.gd),
## and StoryTriggers with the Link ID play when it turns on.

@export var conditions: Array[UnlockCondition] = []


func _ready() -> void:
	Economy.story_changed.connect(_check_conditions)
	_check_conditions()


func _check_conditions() -> void:
	for condition in conditions:
		if condition != null and not Story.is_link_active(condition.link_id) and condition.is_met():
			Story.set_link(condition.link_id)
