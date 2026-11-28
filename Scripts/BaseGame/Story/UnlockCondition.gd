@tool
class_name UnlockCondition
extends Resource
## One condition of a GlobalTrigger: once the player reaches it, the Link ID turns on.

enum Kind { COLLECTIBLES, ROBOT_FORMS, WORKERS }
## The keys match Economy.STORY_FORMS. The + forms are the ones unlocked with their directional Action and Special.
enum RobotForm { SCOUT, WARRIOR, GUARDIAN, WARRIOR_PLUS, GUARDIAN_PLUS }

@export var kind := Kind.COLLECTIBLES:
	set(value):
		kind = value
		notify_property_list_changed()
## Collectibles gathered or Workers unlocked that it takes.
@export_range(1, 999, 1) var amount := 1
## The Robot Form that has to be unlocked.
@export var robot_form := RobotForm.SCOUT
## The Link ID that turns on. 1-69 are for Level Design, 70-99 for the story.
@export_range(1, 99, 1) var link_id := 70


func is_met() -> bool:
	match kind:
		Kind.COLLECTIBLES:
			return Economy.collectibles_gathered >= amount
		Kind.WORKERS:
			return Economy.workers_unlocked >= amount
		Kind.ROBOT_FORMS:
			return Economy.is_story_form_unlocked(RobotForm.keys()[robot_form])
	return false


func _validate_property(property: Dictionary) -> void:
	var is_form := kind == Kind.ROBOT_FORMS
	if property.name == "amount" and is_form:
		property.usage = PROPERTY_USAGE_NO_EDITOR
	elif property.name == "robot_form" and not is_form:
		property.usage = PROPERTY_USAGE_NO_EDITOR
